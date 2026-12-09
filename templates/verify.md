<!--
Format adapted from pstack's create-verification-skill.
Copyright (c) 2026 Lauren Tan. MIT License, see LICENSES/pstack-MIT.txt.
-->

# Verify <app>

How an agent that has never seen <app> starts it, checks it is healthy, drives it like a user and proves a change works. Read cold, mid-task. Fixed sections first, then the feature map, then free notes.

## Launch

- Install: `<npm ci>` (run once per checkout or worktree)
- Start: `<exact command>` (from the repo root)
- Ready when: `<log line | curl -fsS http://127.0.0.1:PORT/health returns 200>`
- Port: `<PORT>`; override with `<ENV_VAR>` for a second instance
- Health URL: `<http://127.0.0.1:PORT/health>`
- Stop: `kill <PID captured at start>` or `<docker compose -p zeview-$RUN_ID down>`

## Doctor

One read-only check that answers "is this instance worth driving?". Run it before the first drive and after anything surprising.

```bash
<command that checks process up, right build, port owned by this run, auth valid>
```

## Environments

| name | how verify reaches it | notes |
| --- | --- | --- |
| local | the Launch section above | <mock data, seed command> |
| <staging> | <URL; read-only nonprod role from Vault> | <deploy only if the profile allows> |

## Drive

- Harness: <Playwright via `node scripts/...` | curl | tmux PTY | ...>
- Handles: <ARIA roles and names, data-testid, routes, CLI prompts>
- Recipe: <exact commands from this repo, not examples>

## Evidence

- What to capture: the action and the resulting state; screenshots with the app identity visible; response bodies; exit codes; side effects (rows, files, messages).
- Where: `$RUN_DIR/<feature-id>/` (`RUN_DIR` comes from `/zeview:verify`).
- Never capture prod data. Mock or nonprod data only.

## Isolation

- <Can two instances run side by side? How: separate port, data dir, compose project name.>
- <If not, say so: refuse to drive an instance this run did not start.>

## Cleanup

- Stop what this run started (by PID or compose project), remove scratch data, keep `$RUN_DIR`.

## Feature map

One file per user-facing feature in `features/`. Each file has the four pstack sections (`Sub-features`, `How to get to it (user POV)`, `Driving it with <harness>`, `Gotchas`) plus `Checks`, which links the repo's existing e2e or integration scripts that cover the feature.

| feature | file | linked checks |
| --- | --- | --- |
| <Create a note> | [features/create-note.md](features/create-note.md) | <e2e/notes.spec.ts> |

## Notes

Free notes: traps, slow steps, known quirks. Keep implementation details out of the feature files; put them here if an agent needs them.
