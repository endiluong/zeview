# Zeview

Ship changes with proof. Zeview is a Claude Code plugin that makes every change prove itself in the running app before a human looks at it, then has an agent that didn't write the change re-check it and put the evidence on the PR. You review evidence instead of diffs, and merge with trust.

It works the same in any repo, at home or at work: a guided setup tailors it to each project, and the plugin itself holds nothing project-specific.

## Install

```
/plugin install zeview --marketplace endiluong/zeview
```

Or in two steps: `/plugin marketplace add endiluong/zeview`, then `/plugin install zeview@zeview`.

To pin a release on a machine (so an update tried at home can't break a work project mid-sprint), add the marketplace at a tag: `/plugin marketplace add endiluong/zeview#v0.1.0`.

Zeview's scripts need `bash`, `git` and `python3`, and `gh` for PR work. On Windows, Claude Code must run inside WSL (install the plugin there too): from Windows it can't reach the WSL side's transcripts, agents or session id.

## Use

| Command | What it does |
| --- | --- |
| `/zeview:setup` | Once per project. Reads the repo, asks only what the code can't show, drafts your product, design and security docs, has two or more separate agents propose a workflow for you to pick from, sets up the local environment and generates the verify file. Re-run a single phase with `/zeview:setup <phase>`. |
| `/zeview:verify` | After a change. Runs the fast checks, the e2e scripts linked to the features the change touches, and drives those features in the real app. Fixes and retries up to 3 times, then stops and hands you what it tried. `--no-fix` only checks. |
| `/zeview:review <PR>` | After opening a PR. A fresh agent that sees only the diff, the issue and the evidence re-runs verify in a clean worktree and reviews the change. The evidence pack from its run goes into the PR body. Run it again after fixes for a short re-check; `--full` forces a full review. |
| `/zeview:evidence` | Rebuilds or re-posts an evidence pack. Normally run by review. |
| `/zeview:create-verify` | Generates the verify file and feature map. Normally run by setup. |
| `/zeview:maintain-verify` | Periodic audit that keeps the feature map true as the app changes. |

The daily loop: make a change → `/zeview:verify` → open the PR → `/zeview:review <PR>` → read the evidence pack → merge.

### Re-check after fixes

When the PR already has an evidence pack, `/zeview:review` tests the earlier findings again and reviews only the commits since. It updates the pack: each earlier finding shows as fixed, open or withdrawn, and an open critical still keeps the CI gate red.

It does a full review instead when more than 400 lines changed since the last full review, when the changes are over half of the PR (and more than 150 lines), or when another branch was merged in, the history was rewritten, the base branch changed, there are no new commits, or the last verify run was blocked. The reviewer can also ask for one. A pack written before 0.1.5 gets one more full review first.

## Tell the reviewer how your product should work

A change can run perfectly and still be the wrong change. Three short docs give the reviewer your rules to check against:

| Doc | Holds |
| --- | --- |
| `docs/PRODUCT.md` | Who it's for, what must always hold, what you're not building |
| `docs/DESIGN.md` | How the interface, API or command line should look and respond |
| `docs/SECURITY.md` | What you protect, from whom, and which risks you accept |

Each project has its own. Setup drafts them from the repo and you correct them. For a project that is already set up, run `/zeview:setup principles`. With storage `local` or `home` they are saved next to the profile instead of in the repo.

Breaking a rule under **Must** is a critical finding, which turns the CI gate below red. Going against one under **Prefer** is a warning. Reviews read the docs from the PR's base branch, so new or changed rules apply once they are merged. If a doc is missing, the review shows a warning, skips that check and carries on.

## Make CI go red without a clean review

If a workflow runs `/zeview:review`, a green job only means the review ran. Add the gate as the next step, so the job passes only when a review of the PR's latest commit is posted with no critical findings:

```yaml
- name: Require a clean review
  if: ${{ !cancelled() }}
  env:
    GH_TOKEN: ${{ github.token }}
  run: python3 <path to the zeview checkout>/scripts/zeview-gate.py <PR number> --status
```

The job needs `pull-requests: read` and, for `--status`, `statuses: write`. `--status` also posts the result on the PR's latest commit as "Zeview review". Without it, a run started by hand (`workflow_dispatch`) turns red only in the Actions tab and the PR shows nothing. The gate fails when no evidence pack is posted, when the pack is for an older commit, when it can't be read, and when it lists a critical. A verify outcome other than `pass` with no criticals shows a warning and stays green.

One GitHub behaviour to know: a job skipped by an `if:` counts as passed even when it's a required check.

## What Zeview stores, and where

Setup asks, per project, where the profile and verify file live: **committed** (`.zeview/` in git, for the team), **local** (`.zeview/` hidden through `.git/info/exclude`), or **home** (`~/.zeview/projects/`, nothing in the repo). Run records, screenshots, flaky-check state and token counts always stay in `~/.zeview/`, never in the repo. Review worktrees and per-run app data go in `${TMPDIR:-/tmp}/zeview-work/` (`ZEVIEW_WORK` moves it), because many servers refuse to serve files from a path with a dot folder in it.

Screenshots reach the PR one of three ways, chosen in setup: pushed to an orphan `zeview-evidence` branch in the same repo (only people who can see the repo can see them; refused on public repos unless you say the screens are fine to publish), an upload command of your own, or kept local. Details: [references/storage.md](references/storage.md).

## Rules it always follows

Prod is read-only. You merge, Zeview never does. Nothing is committed to a repo you didn't choose. Deploys, deletes and installs wait for your yes. Prod data never lands in a PR, commit or screenshot. Checks are never weakened to get green. The full list: [references/safety.md](references/safety.md).

## Flaky checks

A failing check gets one retry. A check that fails then passes on two different runs is quarantined: it keeps running but no longer blocks, and the evidence pack lists it. It's restored after 10 clean runs in a row.

## Roadmap

- **v1 (this release):** setup phases 1 to 3 plus the local environment, verify with a feature map, fresh-agent review against the project's principle docs, PR evidence pack with tokens and time.
- **v2:** setup phases 4 (deploy targets) and 5, the learn step, regression attribution, `/zeview:stats`, blast radius from the dependency graph, feature-to-test map and co-change history.
- **v3:** setup phase 6, CI integration beyond the review gate, post-release fuzzing, earned autonomy.

## Credits

Zeview stands on [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan ([@poteto](https://github.com/poteto)), and its [Claude Code port](https://github.com/ahmedbenaw/pstack). The verify file format and the `create-verify` and `maintain-verify` skills adapt pstack's `create-verification-skill` and `maintain-verification-skill`; the fresh-agent review adapts `interrogate`; the evidence pack and decision log adapt `show-me-your-work`. pstack is MIT licensed, Copyright (c) 2026 Lauren Tan; its license is in [LICENSES/pstack-MIT.txt](LICENSES/pstack-MIT.txt) and each adapted file says what it came from.

## License

MIT, see [LICENSE](LICENSE).
