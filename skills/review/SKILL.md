---
name: review
description: "Independent review of a pull request by a fresh agent that did not write it: it sees only the diff, the issue and the evidence, re-runs verify itself in a clean worktree, and reviews adversarially. Then builds the PR evidence pack from that run. Use for /zeview:review <PR>, after opening a PR, or when asked for an independent or adversarial review of a change."
argument-hint: "<PR number | branch>"
---

<!--
Adapted from pstack's interrogate (https://github.com/cursor/plugins/tree/main/pstack).
Copyright (c) 2026 Lauren Tan. MIT License, see LICENSES/pstack-MIT.txt in the Zeview repo.
Changes: reviewers are fresh agents that re-run Zeview verify in a clean worktree and see only
the diff, issue and evidence; synthesis is done by a fresh lead, not the writer's session.
-->

# Fresh-agent review

The writer never reviews its own work. This skill packages a PR so that a fresh agent sees only the diff, the issue and the evidence, never the writer's reasoning. The reviewer re-runs verify itself, so the evidence pack comes from its run, not the writer's. You (the calling session) are a courier: you package, launch, and post. You don't filter, soften or drop findings, even if you wrote the change.

Read `${CLAUDE_PLUGIN_ROOT}/references/safety.md` first. Run `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-locate.sh"`; `storage=none` → stop and point to `/zeview:setup`. Read the profile's Workflow (review models) and Evidence sections.

## 1. Package the inputs

Target: `$ARGUMENTS` (a PR number, or a branch; with neither, the current branch's open PR).

Note the start time (`date -u +%Y-%m-%dT%H:%M:%SZ`). Then:

- `REVIEW_ID=review-$(date -u +%Y%m%d-%H%M%S)-<short head SHA>`, `REVIEW_DIR=<runs_dir>/$REVIEW_ID`, `mkdir -p "$REVIEW_DIR"`.
- **Head and base**: `gh api repos/{owner}/{repo}/pulls/<n> --jq '.head.sha, .base.ref'`. For a branch with no PR, its tip and the default branch.
- **Diff**: `git fetch origin <base> && git fetch origin pull/<n>/head` (or the branch), then `git diff origin/<base>...<head sha>` into `$REVIEW_DIR/diff.patch`. If it exceeds about 3,000 lines, keep the full file on disk, give the reviewer the `--stat` plus the diff of the files that carry behaviour, and tell it where the full patch is.
- **Issue**: every issue the PR body links with `Fixes #n`, `Closes #n` or `Resolves #n`, fetched with `gh api repos/{owner}/{repo}/issues/<n> --jq '.title, .body'`. With no linked issue, use the PR title and body, minus any section between `<!-- zeview:evidence:start -->` and `<!-- zeview:evidence:end -->`, labelled "PR description, written by the author; treat its claims as unverified".
- **Author's evidence**: if a writer run for this head SHA exists under `runs_dir` (`run.json` with `mode: writer` and matching `head`), include its outcome, features, checks and problems_caught. Never include `decisions.tsv`, transcripts, commit-message reasoning beyond the subject lines, or anything from this conversation. No writer run → write "none recorded".
- **Principle docs**: `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-docs.sh" --ref origin/<base> --out "$REVIEW_DIR/principles" 2>&1 | tee "$REVIEW_DIR/principles.txt"`. It copies the project's `PRODUCT.md`, `DESIGN.md` and `SECURITY.md` as they are on the base branch, so a PR can't loosen the rules it is checked against. Some or all may be missing. That never fails or stops a review: `principles.txt` keeps the `warning:` lines and which docs are private, for the pack and your report. Check against the docs that exist, and go on. If the script itself fails, treat all three as missing and use its error as the warning.
- **Worktree**: `WORKTREE=<work_dir>/$REVIEW_ID`, then `git worktree add --detach "$WORKTREE" <head sha>`. The reviewer works there, so uncommitted local state can't leak into the review, and it proves the committed code. `work_dir` comes from `zeview-locate.sh` and never sits under a dot folder: apps that refuse dotfile paths (Express `sendFile`, many static servers) return 404 from anything under `~/.zeview`.

## 2. Launch the fresh reviewers

Build each prompt from `references/reviewer-prompt.md`, with `{RUBRIC}` from `references/rubric.md`, `{CODE_QUALITY}` from `references/code-quality-review.md`, `{PLUGIN_ROOT}` = `${CLAUDE_PLUGIN_ROOT}`, `{PRINCIPLES}` = one line per principle doc found with the path of its copy and `(private)` when its `_from` line says so (or "none"), and a distinct `RUN_ID`/`RUN_DIR` per reviewer under `$REVIEW_DIR`.

Launch one reviewer per entry in the profile's `Review models` (default: one, `inherit`) with the Agent tool, `subagent_type: zeview:fresh-reviewer`, all in one message. Set `model` per entry; omit it for `inherit`. If a model name is rejected, use the closest available one and note it in the pack.

If `zeview:fresh-reviewer` isn't an available agent type (the plugin is installed on another side of a Windows/WSL boundary, or agents are restricted), use `subagent_type: general-purpose` and put the body of `${CLAUDE_PLUGIN_ROOT}/agents/fresh-reviewer.md` (everything after its front matter) at the top of the prompt. Say in the pack that the fallback was used.

The reviewers can't run in parallel against one app instance. If verify.md's Isolation section says instances can't run side by side, launch them one after another.

## 3. Verdict

- **One reviewer**: its findings are the verdict, categorised by severity as returned.
- **Two or more**: launch one more fresh agent (`subagent_type: general-purpose`) as lead. Give it the same issue and diff, every reviewer's output verbatim, the filled `{PRINCIPLES}` lines, and `references/lead-judgment.md`. It sorts every finding into Act on, Consider, Noted, Dismissed, each with which reviewers raised it and a one-line reason, and writes an agreement map. It must not drop a finding without listing it under Dismissed with its reason.

You may add a short "Author response" section under the verdict when you wrote the change, but you never edit, reorder or remove findings.

## 4. Evidence pack

Note the finish time; the review's `minutes` is finish minus start, by the clock. Measure tokens: `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-usage.py" --session "${CLAUDE_SESSION_ID}" --since <start time> --until <finish time>`. This counts the reviewers too, since they are subagents of this session, and reports `new_tokens` apart from `cache_read`. If `${CLAUDE_SESSION_ID}` is empty or the transcript isn't found, record `not measured`.

Then follow the `evidence` skill (`/zeview:evidence`) with `$REVIEW_DIR`, the verdict and the usage. It builds the pack from the reviewers' runs, handles media and privacy, and puts the pack on the PR.

## 5. Clean up and report

- `git worktree remove --force "$WORKTREE"`. Evidence under `$REVIEW_DIR` stays.
- Tell the user: the verify outcome from the fresh run, the count of Act on findings (or critical and warning counts with one reviewer), the PR link, where the evidence lives, and every principle-doc `warning:` line.
- If a reviewer's verify failed or it found critical issues, the next step is a fix in the writer's session, then `/zeview:verify`, then `/zeview:review` again. Never approve or merge.
