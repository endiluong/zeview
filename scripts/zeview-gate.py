#!/usr/bin/env python3
"""Fail unless a PR's latest commit has a posted review with no criticals.

Run it in CI as the step after `/zeview:review`, so a green check means the
review was posted and came back clean, not only that the review ran.

Usage:
  zeview-gate.py PR [--repo OWNER/REPO]
      Reads the PR with `gh api`. --repo defaults to $GITHUB_REPOSITORY.
  zeview-gate.py --pr-json FILE
      Reads the PR from a saved `gh api repos/O/R/pulls/N` response ("-" for
      stdin) instead of calling GitHub.

With --status it also posts the result as a commit status named "Zeview
review" on the PR's latest commit. A run started by hand doesn't show on the PR
by itself, so this is what makes its result visible there. It needs `gh` and
`statuses: write`; if posting fails it prints a warning and keeps the exit code.

Exit codes:
  0  the evidence pack is for the latest commit and lists no criticals
  1  no pack, a pack for an older commit, an unreadable pack, or criticals
  2  the PR could not be read

The verify outcome does not change the exit code: anything but `pass` prints a
warning. Only the standard library is used.
"""

import argparse
import json
import os
import re
import subprocess
import sys

START = "<!-- zeview:evidence:start -->"
END = "<!-- zeview:evidence:end -->"
DATA = re.compile(r"<!--\s*zeview:data\s*")


class NotClean(Exception):
    """The PR has no clean review for its latest commit."""


def read_pr(args):
    if args.pr_json:
        if args.pr_json == "-":
            return json.load(sys.stdin)
        with open(args.pr_json, encoding="utf-8") as fh:
            return json.load(fh)
    out = subprocess.run(["gh", "api", f"repos/{args.repo}/pulls/{args.pr}"],
                         check=True, stdout=subprocess.PIPE).stdout
    return json.loads(out)


def pack_data(body):
    # The pack quotes the review verbatim, and a review can quote these markers,
    # so the real data block is the last one before the last end marker.
    start, end = body.find(START), body.rfind(END)
    if start < 0 or end < start:
        raise NotClean("no evidence pack is posted on this PR; the review did not finish or never ran")
    blocks = list(DATA.finditer(body, start, end))
    if not blocks:
        raise NotClean("the evidence pack has no zeview:data block")
    try:
        data, _ = json.JSONDecoder().raw_decode(body, blocks[-1].end())
    except ValueError as e:
        raise NotClean(f"the evidence pack's zeview:data block is not valid JSON: {e}")
    if not isinstance(data, dict):
        raise NotClean("the evidence pack's zeview:data block is not a JSON object")
    return data


def judge(pr):
    """Return (head, verify outcome) for a clean review; raise NotClean otherwise."""
    head = pr["head"]["sha"].lower()
    data = pack_data((pr.get("body") or "").replace("\r\n", "\n"))
    reviewed = str(data.get("head") or "").lower()
    # Packs sometimes hold a short SHA; accept one git itself would print.
    if not re.fullmatch(r"[0-9a-f]{7,40}", reviewed):
        raise NotClean("the evidence pack does not say which commit it reviewed")
    if not head.startswith(reviewed):
        raise NotClean(f"the posted review is for {reviewed[:7]}, but the latest commit is {head[:7]}")
    findings = data.get("review_findings")
    critical = findings.get("critical") if isinstance(findings, dict) else None
    if type(critical) is not int or critical < 0:
        raise NotClean("the evidence pack does not give a count of critical findings")
    if critical:
        raise NotClean(f"the review of {head[:7]} found {critical} critical finding{'s' if critical > 1 else ''}")
    return head, data.get("verify_outcome")


def say(level, message):
    if os.environ.get("GITHUB_ACTIONS") == "true":
        # Pack text is not trusted: escape it so it can't start a workflow command.
        message = message.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
        print(f"::{level} title=Zeview gate::{message}")
    else:
        print(f"{level}: {message}")


def post_status(repo, sha, state, description):
    cmd = ["gh", "api", "-X", "POST", f"repos/{repo}/statuses/{sha}", "--silent",
           "-f", f"state={state}", "-f", "context=Zeview review",
           "-f", f"description={description[:140]}"]
    env = os.environ
    if env.get("GITHUB_SERVER_URL") and env.get("GITHUB_RUN_ID"):
        run_repo = env.get("GITHUB_REPOSITORY") or repo
        cmd += ["-f", f"target_url={env['GITHUB_SERVER_URL']}/{run_repo}/actions/runs/{env['GITHUB_RUN_ID']}"]
    try:
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    except (OSError, subprocess.CalledProcessError) as e:
        detail = (getattr(e, "stderr", None) or b"").decode(errors="replace").strip() or str(e)
        say("warning", f"could not post the result on the PR (the job needs `statuses: write`): {detail[:200]}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("pr", nargs="?", type=int, help="pull request number")
    p.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY"), help="owner/repo")
    p.add_argument("--pr-json", help="read the PR from this file instead of GitHub")
    p.add_argument("--status", action="store_true", help="also post the result as a commit status")
    args = p.parse_args()
    if not args.pr_json and not (args.pr and args.repo):
        p.error("give a PR number and --repo (or set GITHUB_REPOSITORY), or --pr-json")
    if args.status and not args.repo:
        p.error("--status needs --repo (or GITHUB_REPOSITORY)")

    try:
        pr = read_pr(args)
        if not isinstance(pr, dict) or not (pr.get("head") or {}).get("sha"):
            raise ValueError("the response is not a pull request")
    except (OSError, ValueError, subprocess.CalledProcessError) as e:
        say("error", f"could not read the PR: {e}")
        return 2
    try:
        head, outcome = judge(pr)
    except NotClean as e:
        say("error", f"{e}. Fix what it names, then run /zeview:review again.")
        if args.status:
            post_status(args.repo, pr["head"]["sha"], "failure", str(e))
        return 1
    if outcome != "pass":
        say("warning", f"the review has no criticals, but its verify outcome is {outcome!r}. Read the evidence pack before merging.")
    print(f"clean: the review of {head[:7]} has no criticals")
    if args.status:
        post_status(args.repo, head, "success", f"the review of {head[:7]} has no criticals")
    return 0


if __name__ == "__main__":
    sys.exit(main())
