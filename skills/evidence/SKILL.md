---
name: evidence
description: "Build the PR evidence pack from a fresh reviewer's verify run: screenshots or video, verify results, the review verdict, flaky checks, a touched-features note, tokens and time, and a machine-readable data block for stats. Checks for prod data, then writes the pack into the PR body. Used by /zeview:review; run /zeview:evidence <review folder> to rebuild or re-post a pack."
argument-hint: "<review folder under ~/.zeview/runs> [PR number]"
---

<!--
The decision-trail parts are adapted from pstack's show-me-your-work (https://github.com/cursor/plugins/tree/main/pstack).
Copyright (c) 2026 Lauren Tan. MIT License, see LICENSES/pstack-MIT.txt in the Zeview repo.
-->

# Evidence pack

Humans review evidence, not diffs. The pack is what the user reads to decide whether to merge, so it must be true, checkable and short. It comes from the fresh reviewer's run, never only from the writer's.

Read `${CLAUDE_PLUGIN_ROOT}/references/safety.md` first, especially rules 5 and 6. Read the profile's Evidence section.

## 1. Gather

From the review folder (`$ARGUMENTS`, or the one `/zeview:review` just made):

- Each reviewer's `run.json` and its evidence files.
- The verdict from the review.
- The writer's `run.json` for the same head SHA, if one exists: its `fix_attempts` and `problems_caught` are the problems verify caught before review.
- Usage for the review (from `/zeview:review`) and for the writer's verify run (from its `run.json`). Either may be `not measured`.
- Principle docs: `<review folder>/principles.txt` says which docs were checked, which are private (`_from=private`), and holds a `warning:` line for each one missing, or the error if the lookup failed. Copy the warnings into the pack. They don't change the outcome and aren't counted in `review_findings`. With no such file (a review from an older Zeview), leave the Principles line out.
- After a re-check (`<review folder>/recheck/` exists and its verdict was used): `recheck/previous-data.json` and `recheck/previous-pack.md`, the last review's findings and pack.
- Quarantined checks: `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-checks.py" --state <state_dir> list --quarantined`.

## 2. Audit before you write

Following show-me-your-work's rule ("fix the log, not the story"):

- Every claim in the pack points at a file that exists and shows what the claim says. Open each screenshot you cite and look at it.
- A feature the reviewer couldn't drive is listed as not verified, with the reason. Never report a skipped path as verified through another one.
- A check marked pass in the writer's run but fail in the reviewer's is a headline, not a footnote.

## 3. Privacy check

Before any media leaves the machine and before anything is posted:

- Look at every screenshot and text excerpt for prod data: real names, emails, IDs, tokens, customer rows, internal hostnames. Drop, crop or blur what you find, and note that you did.
- Take out any text from a private principle doc (`_from=private` in `principles.txt`). Name the file and heading only.
- On a public repo (profile `Repo visibility`), also leave out internal URLs, nonprod hostnames and log excerpts. Summarise instead.

## 4. Media

GitHub's API can't attach images to a PR, so the profile says where media goes:

- `branch`: publish the files the pack cites to the repo's orphan `zeview-evidence` branch and embed the URLs it prints:

  ```bash
  "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-upload.sh" --dest "pr-<n>/<review id>/<feature id>" <files...>
  ```

  Upload one folder per feature so names don't collide. Embed each URL exactly as printed: long paths come back as short names, because Claude Code's cloud sessions turn image links with long URLs (150 characters or more) into plain text when they edit a PR body. Say what the picture shows in its alt text or caption. The URLs are pinned to the evidence commit and visible only to people who can see the repo. On a public repo the script refuses unless you add `--allow-public`, which you add only when the profile says `Public media OK: yes`. Pushing that branch is the one write this skill makes outside the PR body, and the user chose it in setup.
- `command`: run the profile's upload command for each file (it takes `{file}` and prints a URL), and embed the returned URLs. Warn the user when one is 150 characters or longer: the image may break when a cloud session edits the PR.
- `local`: keep files under the review folder. The pack lists each file's path relative to `~/.zeview/runs/` so the user can open it on this machine, and says the media is local.

If an upload fails, fall back to the local listing for that file and say so. Upload only after the privacy check in step 3.

## 5. Write the pack

Use `references/pack-template.md`. Keep it scannable: the outcome first, then what was proven, then what needs the user's attention. Write plainly; no filler.

After a re-check, the new pack still replaces the old one, so carry over what the user still needs: the template's "Since the last review" table, and the full text of every finding that is still open. Fixed and withdrawn findings keep only their table row. Say which commit had the last full review. List only what this run proved under "What was proven"; don't present earlier results as new.

The pack ends with a data block that `/zeview:stats` (v2) reads. Fill it exactly; use `null` for anything not measured:

```html
<!-- zeview:data
{"schema":1,"head":"<sha>","base":"main","full_review_head":"<sha>","rechecks":0,"verify_outcome":"pass","writer_fix_attempts":1,"fix_budget":3,
 "problems_caught":[{"what":"...","found_by":"feature:create-note","stage":"writer-verify"}],
 "review_findings":{"critical":0,"warning":1,"nit":0},
 "findings":[{"n":1,"severity":"warning","title":"...","where":"src/a.ts:12","status":"open"}],
 "not_passed":[],
 "flaky":["e2e:search.spec.ts"],"quarantined":[],
 "tokens":{"writer_verify":{"new":12345,"cache_read":400000},"review":{"new":67890,"cache_read":2100000}},
 "minutes":{"writer_verify":6.5,"review":11.2},
 "reviewers":["inherit"]}
-->
```

`scripts/zeview-gate.py` fails CI from two of these fields, so they must be exact:

- `head`: the full 40-character SHA the reviewers checked out, never the PR's newer head.
- `review_findings.critical`: a number, never `null`. With several reviewers, count each distinct critical once, whatever bucket the lead put it in, except Dismissed.

`scripts/zeview-recheck.py` decides from these fields whether the next review can be a short re-check. If they are missing or don't add up, the next review is a full one:

- `base`: the PR's base branch name, without `origin/`.
- `full_review_head`: the full SHA of the last full review. In a full review that is `head`; in a re-check, copy it from `previous-data.json`.
- `rechecks`: `0` in a full review; in a re-check, the `rechecks` number the script printed.
- `findings`: every finding, numbered as in the verdict, with status `open`, `fixed` or `withdrawn`. In a full review all are `open`; leave out what a lead dismissed. In a re-check, take the earlier list with its new statuses and add the new findings. `review_findings` counts only the `open` ones, by severity. Never set a status the reviewer didn't give. For a private principle doc, the title names only the file and heading.
- `not_passed`: ids of the checks and features that failed or couldn't be reached in this run.

`problems_caught` counts both problems the writer's verify loop fixed (`stage: writer-verify`) and failures the fresh reviewer's verify found (`stage: review-verify`). These are how the v1 gate's "verify caught a real bug" is counted. In a re-check, keep the earlier entries and add the new ones.

## 6. Put it on the PR

Save the pack to `<review folder>/pack.md`. Then write it into the PR body between `<!-- zeview:evidence:start -->` and `<!-- zeview:evidence:end -->`, replacing any earlier pack and leaving the rest of the body untouched:

1. `gh api repos/{owner}/{repo}/pulls/<n> --jq .body > <review folder>/body.md`
2. Replace or append the marked section in that file.
3. `gh api -X PATCH repos/{owner}/{repo}/pulls/<n> -F body=@<review folder>/body.md`
4. Read the body back and confirm the pack is there and its images survived: `diff` it with the file you sent. An image link that came back with backticks or `&lt;` is broken; list that picture by its plain path instead and post again.

With no PR yet (a branch review), stop after saving `pack.md` and tell the user where it is.

## 7. Decision trail

Log the pack's key decisions (what was cropped or dropped, which media was uploaded, anything not verified) with `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-log.sh" "<review folder>/decisions.tsv" evidence <decision> <why> <evidence> <result>`. The log stays local; never commit it.
