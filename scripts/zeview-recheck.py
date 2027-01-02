#!/usr/bin/env python3
"""Decide whether a PR's next review can be a short re-check.

A re-check tests the findings of the last review and the commits since, instead
of reviewing the whole PR again. Run it inside the repo, after fetching the PR
head and the base branch.

Usage:
  zeview-recheck.py PR --head SHA --base BRANCH --out DIR [--repo OWNER/REPO]
                    [--remote origin] [--max-lines 400]
  zeview-recheck.py --pr-json FILE --head SHA --base BRANCH --out DIR
      Reads the PR from a saved `gh api repos/O/R/pulls/N` response ("-" for
      stdin) instead of calling GitHub.

Prints key=value lines:
  mode=full      with reason=...
  mode=recheck   with previous_head, full_review_head, rechecks (this one
                 included) and changed_lines, and writes to DIR:
                   previous-pack.md     the last evidence pack
                   previous-data.json   its data block
                   since.patch          the changes since the last review

It answers `full` whenever it isn't sure: no readable pack, a pack without a
findings list (written before Zeview 0.1.5), a blocked verify run, no new
commits, another base branch, rewritten history, a merge since the last full
review, or too much changed since then. Size is counted from the last full
review, so a chain of small re-checks can't add up to a large unreviewed change.

Exit codes: 0 for either mode, 2 when the PR could not be read.
Only the standard library is used.
"""

import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location(
    "zeview_gate", os.path.join(os.path.dirname(os.path.abspath(__file__)), "zeview-gate.py"))
gate = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gate)

SMALL = 150  # up to this many lines, the share of the PR does not matter
SHA = re.compile(r"[0-9a-f]{40}")
SEVERITIES = ("critical", "warning", "nit")
STATUSES = ("open", "fixed", "withdrawn")


class Full(Exception):
    """A full review is needed; the message says why."""


def git(*args):
    r = subprocess.run(["git", *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if r.returncode:
        raise Full(f"git {args[0]} failed: {r.stderr.decode(errors='replace').strip()[:200]}")
    return r.stdout


def is_ancestor(old, new):
    return subprocess.run(["git", "merge-base", "--is-ancestor", old, new],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


def changed_lines(spec):
    total = 0
    for row in git("diff", "--numstat", "--no-renames", spec).decode(errors="replace").splitlines():
        added, deleted = row.split("\t")[:2]
        if added != "-":  # "-" marks a binary file
            total += int(added) + int(deleted)
    return total


def check_findings(data):
    findings = data.get("findings")
    if not isinstance(findings, list) or not isinstance(data.get("not_passed"), list):
        raise Full("the last pack has no findings list")
    opened = dict.fromkeys(SEVERITIES, 0)
    for f in findings:
        if not isinstance(f, dict) or f.get("severity") not in SEVERITIES or f.get("status") not in STATUSES:
            raise Full("the last pack's findings list is not readable")
        if f["status"] == "open":
            opened[f["severity"]] += 1
    counts = data.get("review_findings")
    if not isinstance(counts, dict) or any(counts.get(s) != opened[s] for s in SEVERITIES):
        raise Full("the last pack's findings list doesn't match its counts")


def decide(body, head, args):
    try:
        data = gate.pack_data(body)
    except gate.NotClean as e:
        raise Full(str(e))
    check_findings(data)
    previous, full = str(data.get("head")), str(data.get("full_review_head"))
    if not SHA.fullmatch(previous) or not SHA.fullmatch(full):
        raise Full("the last pack does not say which commits it reviewed")
    if data.get("verify_outcome") not in ("pass", "fail"):
        raise Full("the last review could not run verify to the end")
    if data.get("base") != args.base:
        raise Full("the PR's base branch changed since the last review")
    if previous == head:
        raise Full("no new commits since the last review")
    if not (is_ancestor(full, previous) and is_ancestor(previous, head)):
        raise Full("the branch's history was rewritten since the last review")
    if git("rev-list", "--merges", f"{full}..{head}").strip():
        raise Full("another branch was merged in since the last full review")
    lines = changed_lines(f"{full}..{head}")
    if lines > args.max_lines:
        raise Full(f"{lines} lines changed since the last full review (limit {args.max_lines})")
    whole = changed_lines(f"{args.remote}/{args.base}...{head}")
    if lines > SMALL and lines * 2 > whole:
        raise Full(f"{lines} lines changed since the last full review, over half of the PR's {whole}")
    rechecks = data.get("rechecks")
    rechecks = rechecks + 1 if type(rechecks) is int and rechecks >= 0 else 1
    return data, {"previous_head": previous, "full_review_head": full,
                  "rechecks": rechecks, "changed_lines": lines}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("pr", nargs="?", type=int, help="pull request number")
    p.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY"), help="owner/repo")
    p.add_argument("--pr-json", help="read the PR from this file instead of GitHub")
    p.add_argument("--head", required=True, help="full SHA to review")
    p.add_argument("--base", required=True, help="the PR's base branch name")
    p.add_argument("--out", required=True, help="folder for the re-check's inputs")
    p.add_argument("--remote", default="origin")
    p.add_argument("--max-lines", type=int, default=400)
    args = p.parse_args()
    if not args.pr_json and not (args.pr and args.repo):
        p.error("give a PR number and --repo (or set GITHUB_REPOSITORY), or --pr-json")

    try:
        pr = gate.read_pr(args)
        body = (pr.get("body") or "").replace("\r\n", "\n")
    except (OSError, ValueError, AttributeError, subprocess.CalledProcessError) as e:
        print(f"zeview-recheck: could not read the PR: {e}", file=sys.stderr)
        return 2
    try:
        data, facts = decide(body, args.head.lower(), args)
        patch = git("diff", f"{facts['previous_head']}..{args.head}")
    except Full as e:
        print("mode=full")
        print("reason=" + " ".join(str(e).split()))
        return 0
    os.makedirs(args.out, exist_ok=True)
    pack = body[body.find(gate.START):body.rfind(gate.END) + len(gate.END)]
    with open(os.path.join(args.out, "previous-pack.md"), "w", encoding="utf-8") as fh:
        fh.write(pack + "\n")
    with open(os.path.join(args.out, "previous-data.json"), "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2)
        fh.write("\n")
    with open(os.path.join(args.out, "since.patch"), "wb") as fh:
        fh.write(patch)
    print("mode=recheck")
    for key, value in facts.items():
        print(f"{key}={value}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
