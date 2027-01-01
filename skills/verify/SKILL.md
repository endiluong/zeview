---
name: verify
description: "Prove the current change works by running the real app: fast checks, the e2e scripts linked to the touched features, and a live drive of each touched feature. Loops on failures within a fix budget (default 3), handles flaky checks, and writes a run record with evidence, tokens and time. Use after making a change, before opening or updating a PR, for /zeview:verify, or when asked to check that a change works. Pass --no-fix to only check and report."
argument-hint: "[--no-fix] [--base <ref>] [what changed, in a sentence]"
---

# Verify

A change is done only when an agent has run the app and seen it work, never from the diff alone. This skill runs that proof, fixes what it finds within a budget, and records the run so `/zeview:review` and the evidence pack can use it.

## 0. Load the project

1. Read `${CLAUDE_PLUGIN_ROOT}/references/safety.md`. Its rules override everything below.
2. Run `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-locate.sh"`. `storage=none` → stop and tell the user to run `/zeview:setup`. Check the profile's `schema` per `${CLAUDE_PLUGIN_ROOT}/references/storage.md`.
3. Read the profile (Checks, Verify budget, Environments) and `verify.md`. Read only the `features/` files you need in step 1.
4. Mode: `--no-fix` in `$ARGUMENTS` means **check only**: never edit code, report failures and stop. The fresh reviewer always runs this way. Otherwise you are the writer and may fix within the budget.
5. Start the run:
   - `RUN_ID=$(date -u +%Y%m%d-%H%M%S)-$(git rev-parse --short HEAD)`, `RUN_DIR=<runs_dir>/$RUN_ID`, `mkdir -p "$RUN_DIR"`.
   - `ZEVIEW_PLUGIN=${CLAUDE_PLUGIN_ROOT}` and `WORK_DIR=<work_dir>`: verify.md's commands use both.
   - Note the start time: `date -u +%Y-%m-%dT%H:%M:%SZ`. This and the finish time in step 4 are the run's wall-clock time.
   - Log each decision below with `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-log.sh" "$RUN_DIR/decisions.tsv" <phase> <decision> <why> <evidence> <result>`. Plain words, evidence as a pointer (path, SHA, command), one row per decision or checkpoint.

## 1. Scope the change

- Base: `--base <ref>` if given, else the PR's base branch, else the default branch. Diff: `git diff --stat <base>...HEAD` plus uncommitted changes.
- Map the diff to features. Read the Feature map; a feature is touched when the diff changes code on its user path (its routes, components, handlers, commands) or code those depend on. When unsure, include it. Log the mapping and the reason for each feature.
- No UI in the change (API, job, library, infra): plan to prove behaviour with real requests to the running service, its logs, or a contract test, as verify.md's Drive section says.
- Nothing user-facing at all (docs, comments, CI config): run only the fast checks and say so.

## 2. Run the checks

Run in this order, stopping early only on a launch failure:

1. **Fast checks** from the profile's Checks table, in order.
2. **Linked e2e scripts** from the `Checks` section of each touched feature, each with its exact command.
3. **Live drive.** Launch per verify.md (its per-run launcher gives this run its own port and data folder; never drive the user's own server or another run's instance), run Doctor, then drive each touched feature through its recipe, including its `**Unhappy.**` steps: keyboard and focus, a retry that fails again, empty and long input, phone width. If a touched interactive feature has no unhappy steps in the map, drive those four anyway and note the gap for `/zeview:maintain-verify`. Capture evidence to `$RUN_DIR/<feature-id>/` per verify.md's Evidence section: the action and the resulting state, with the app identity visible. In file and folder names, write ids with `-` in place of `:` and `/` (`test:pack` → `test-pack.log`), because GitHub's artifact upload refuses a `:`. Then Cleanup, and confirm the evidence survived it.

Each check and each feature drive is a check with an id (`lint`, `e2e:notes.spec.ts`, `feature:create-note`). For every one:

- **Pass** → record `pass`.
- **Fail** → retry once, unchanged. Fails again → `fail`. Passes on retry → `flaky`.
- Record every result: `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-checks.py" --state <state_dir> record <id> <pass|fail|flaky> --run "$RUN_ID"`. The output says whether the check is blocking. A check flaky on two different runs is quarantined (it still runs, no longer blocks, and the evidence pack lists it); it is restored after 10 clean runs. Never quarantine by hand.
- A `flaky` result on a blocking check doesn't fail the run, but list it. When a check is newly `QUARANTINED`, tell the user and offer to open a separate fix PR for it.

Doctor fails or the app won't start: fix the launch if the cause is the change (writer mode); if the cause is the environment, report it as `blocked` with the exact error.

## 3. Loop within the budget

Writer mode, when any blocking check failed:

1. Read the failure evidence, find the root cause, fix it in the code. Never weaken the check (see safety rule 6).
2. Log the attempt: what failed, the cause, the fix, the commit or diff.
3. Add the failure to `problems_caught` (what broke, which check found it, the attempt that fixed it). These are bugs verify caught before merge.
4. Re-run from step 2 for the checks that failed plus the live drive of touched features.

Stop after the profile's `fix_attempts` (default 3) without green. Don't loop further, don't weaken a check. Set the outcome to `budget-exhausted` and hand the user: what failed, the evidence paths, each attempt and why it didn't work, and your best guess at the real cause.

Check-only mode: no fixes. Record the failures and stop with outcome `fail`.

## 4. Write the run record

1. Note the finish time. `minutes` is finish minus start, by the clock.
2. Tokens: `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-usage.py" --session "${CLAUDE_SESSION_ID}" --since <start time> --until <finish time>`. It reads only this session's transcript and reports `new_tokens` (input, cache writes and output) apart from `cache_read`. If it prints `"available": false`, record `not measured`; never estimate.
3. Write `$RUN_DIR/run.json`:

```json
{
  "schema": 1,
  "run_id": "<RUN_ID>",
  "mode": "writer | reviewer",
  "head": "<full SHA>",
  "base": "<ref>",
  "started_at": "<ISO>",
  "finished_at": "<ISO>",
  "outcome": "pass | fail | budget-exhausted | blocked",
  "fix_attempts": 0,
  "fix_budget": 3,
  "features": [{"id": "create-note", "result": "pass | fail | unreachable", "evidence": ["create-note/list.png"], "note": ""}],
  "checks": [{"id": "lint", "command": "npm run lint", "result": "pass | fail | flaky", "blocking": true, "status": "active | quarantined"}],
  "problems_caught": [{"what": "save button stayed disabled after edit", "found_by": "feature:create-note", "fixed_in_attempt": 1}],
  "usage": {"new_tokens": 0, "cache_read": 0, "minutes": 0.0}
}
```

4. Evidence paths in `run.json` are relative to `$RUN_DIR`. Nothing from prod goes in the record.

## 5. Report

Print a short summary: outcome, features driven with pass or fail, checks with results, flaky or quarantined checks, attempts used of the budget, tokens and minutes, and `RUN_DIR`. On `pass` in writer mode, the next step is opening or updating the PR, then `/zeview:review <PR>`; the writer never reviews its own work.
