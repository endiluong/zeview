<!--
Format adapted from pstack's create-verification-skill.
Copyright (c) 2026 Lauren Tan. MIT License, see LICENSES/pstack-MIT.txt.
-->

# Verify <app>

How an agent that has never seen <app> starts it, checks it is healthy, drives it like a user and proves a change works. Read cold, mid-task. Fixed sections first, then the feature map, then free notes.

## Launch

- Install: `<npm ci>` (run once per checkout or worktree)
- Start, from the checkout under test (never a fixed path such as `~/<repo>`):

  ```bash
  python3 "$ZEVIEW_PLUGIN/scripts/zeview-app.py" start --run-dir "$RUN_DIR" \
    --base-port <3300> --data-dir "$WORK_DIR/$RUN_ID/data" \
    --health "http://127.0.0.1:{port}/<health path>" -- <start command using $PORT and $ZEVIEW_DATA_DIR>
  ```

  It prints `port=`; use that port everywhere below. `$ZEVIEW_PLUGIN` is the plugin root, `$WORK_DIR` is `work_dir` from `zeview-locate.sh`.
- Ready when: the start command returns (it waits for the health URL)
- Health URL: `<http://127.0.0.1:{port}/health>`
- Stop: `python3 "$ZEVIEW_PLUGIN/scripts/zeview-app.py" stop --run-dir "$RUN_DIR"` (stops only this run's process group)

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
- Browser launch: `chromium.launch({ headless: true, args: [<profile's Browser launch args>] })`
- Handles: <ARIA roles and names, data-testid, routes, CLI prompts>
- Recipe: <exact commands from this repo, not examples>

## Evidence

- What to capture: the action and the resulting state; screenshots with the app identity visible; response bodies; exit codes; side effects (rows, files, messages).
- Where: `$RUN_DIR/<feature-id>/` (`RUN_DIR` comes from `/zeview:verify`).
- Never capture prod data. Mock or nonprod data only.

## Isolation

- Each run gets its own port and data folder from `zeview-app.py`, so the writer's and the reviewer's instances run side by side.
- Never drive, stop or reseed an instance this run didn't start, including the user's own dev server on <port>.

## Cleanup

- Stop what this run started (by PID or compose project), remove scratch data, keep `$RUN_DIR`.

## Feature map

One file per user-facing feature in `features/`. Each file has the four pstack sections (`Sub-features`, `How to get to it (user POV)`, `Driving it with <harness>`, `Gotchas`) plus `Checks`, which links the repo's existing e2e or integration scripts that cover the feature. Drives of interactive features include `**Unhappy.**` steps: keyboard and focus, a retry that fails again, empty and long input, phone width.

| feature | file | linked checks |
| --- | --- | --- |
| <Create a note> | [features/create-note.md](features/create-note.md) | <e2e/notes.spec.ts> |

## Notes

Free notes: traps, slow steps, known quirks. Keep implementation details out of the feature files; put them here if an agent needs them.
