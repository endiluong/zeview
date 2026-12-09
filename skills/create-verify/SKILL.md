---
name: create-verify
description: "Generate this project's Zeview verify file and feature map: how to launch, health-check, drive and clean up the real app, plus one file per user-facing feature linked to the repo's existing e2e scripts. Proves the result once end to end. Use from /zeview:setup, for /zeview:create-verify, or when a project has a Zeview profile but no verify.md."
---

<!--
Adapted from pstack's create-verification-skill (https://github.com/cursor/plugins/tree/main/pstack).
Copyright (c) 2026 Lauren Tan. MIT License, see LICENSES/pstack-MIT.txt in the Zeview repo.
Changes: writes Zeview's verify.md (fixed sections, feature map, notes) into the profile's
storage location instead of a project skill, and links features to existing e2e scripts.
-->

# Create the verify file

Every change Zeview ships is proven by driving the real app. This skill writes the scripted way to do that: `verify.md` plus `features/`, in the folder `zeview-locate.sh` prints. You write it for the next agent, not for a human: it will be read cold, mid-task, by an agent that has never seen the app.

Read `${CLAUDE_PLUGIN_ROOT}/references/safety.md` first. Run `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-locate.sh"`; if `storage=none`, stop and point to `/zeview:setup`. Read the profile: it already holds the stack, platform, test data and environments.

## 1. Interview the repo, not the user

Answer these from the codebase and the profile; only ask the user what you cannot observe:

- **Surface:** what does a user actually touch? A web UI, a CLI/TUI, a desktop app, an API, a mobile app, a library? A repo can have several; pick the primary one and note the rest.
- **Run:** how does the app start locally? Prefer the repo's own documented dev command. Note ports, env vars, seed data, auth.
- **Drive:** how can an agent interact with it programmatically? Existing harnesses first: Playwright/Cypress specs, expect scripts, curl-able endpoints, a debug port. Only then pick a generic recipe: Playwright for web and Electron, a tmux/PTY harness for CLI/TUI, plain HTTP for services.
- **Observe:** what evidence can be captured? Screenshots, terminal transcripts, response bodies, logs, exit codes, DB state.
- **Isolate:** can two instances run side by side (ports, data dirs, compose project names)? The fresh reviewer runs its own instance from a separate worktree while the writer's may still be up, so they must. See "Refuse shared test servers" below.

### Refuse shared test servers

Read every launcher and test-server script the repo has before you reuse one. Don't reuse a launcher that does any of these:

- kills whatever holds a fixed port (`fuser -k 3200/tcp`, `kill $(lsof -t -i:3200)`, `npx kill-port`, `pkill node`);
- starts on a fixed port it doesn't let you override;
- wipes or seeds a fixed data folder, database or schema that another instance could be using (`rm -rf /tmp/app-data`, `DROP DATABASE app_test`);
- runs a fixed path such as `~/<repo>` instead of the current checkout, so it tests main instead of the change.

Two of those runs side by side kill each other or wipe each other's data, and the reviewer can destroy the writer's state. Instead, launch through Zeview's per-run launcher, which picks a free port and a fresh data folder per run and stops only its own process group:

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-app.py" start --run-dir "$RUN_DIR" \
  --base-port <profile base port> --data-dir "<work_dir>/$RUN_ID/data" \
  --health "http://127.0.0.1:{port}/<health path>" -- <start command using $PORT and $ZEVIEW_DATA_DIR>
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-app.py" stop --run-dir "$RUN_DIR"
```

If the app reads its port or data folder from a different variable or flag, put the mapping in the command (`env APP_PORT={port} DATA_DIR={data_dir} npm start`). If a small wrapper is needed (build once, then serve), write it as an executable helper in the Zeview folder (`helpers/`). When the repo's e2e scripts are hard-wired to a fixed path or port, don't edit them (that's product code); link them under `Checks` with a note that they test the main checkout, not the change, and drive the feature live instead.

If the checkout doesn't build or start as-is, fix that first (or report it precisely) before generating; a file written against a broken base teaches wrong steps. When an irrelevant missing asset blocks startup, the verify file may create it, clearly marked as verification scaffolding, and remove it in cleanup.

## 2. Write verify.md

Start from `${CLAUDE_PLUGIN_ROOT}/templates/verify.md` and keep its section order: the fixed sections (Launch, Doctor, Environments, Drive, Evidence, Isolation, Cleanup), then the Feature map, then Notes. Ground every line in what the interview found; leave no `<placeholder>`.

- **Launch:** the exact install and start commands, how to tell it's ready, the port and health URL, and teardown. For a short-lived CLI there is no server: launch means build once, then start each drive in its own isolated session.
- **Doctor:** one read-only check: process up, right build, port owned by this run, auth valid.
- **Drive:** the harness recipe with real selectors and commands from this repo. Prefer stable handles (ARIA roles and names, data attributes, prompt strings, route paths) over coordinates.
- **Evidence:** proof standards. Exercise the real user path, not internal setters or test-only endpoints; capture the action and the resulting state; verify side effects alongside what's visible; mocks only where a production boundary already isolates the external system. When the safe path is a dry-run or test mode, check what it actually skips by observing it.
- **Cleanup:** stop only what the run started. Cleanup removes instances and scratch state, never the evidence under `$RUN_DIR`.
- **Helpers:** a script the verify file relies on is executable, lives in the Zeview folder (`helpers/`), and its invocation is shown in verify.md. If storage is `committed`, helpers are committed with it.

For changes with no UI (APIs, jobs, libraries, infra), the Drive section says how to prove behaviour another way: real requests to the running service, reading its logs, or a contract test.

## 3. Seed the feature map

Create `features/` with one file per user-facing feature (start with the top 3 to 5, from routes, commands, menus or docs). Follow the shape in [`references/feature-map-example/`](references/feature-map-example/): an H1, one paragraph on the user-visible behaviour, then these H2s in order:

1. `Sub-features`: short IDs, one line each.
2. `How to get to it (user POV)`: every user entry point.
3. `Driving it with <harness>`: starts with `Preconditions:`, then labelled bullets pairing each user action with an exact command and the observable result.
   For any feature with interactive controls, the drive also covers its unhappy paths, as bullets starting `**Unhappy.**`: keyboard only (Tab order, visible focus, Enter and Escape), the error path and a retry that fails again, empty and very long input, and a narrow phone-sized viewport (390x844). Writers tend to check text and colour on the happy path only; these are what the fresh reviewer found on the pilot.
4. `Gotchas`: traps that waste or invalidate a run.
5. `Checks`: the repo's existing e2e or integration scripts that cover this feature, each with the exact command to run only that script (`npx playwright test e2e/notes.spec.ts`) against this run's instance. Note any that only run on another platform (for example only from Windows) or need a preload (for example a different default browser, or the profile's Chromium launch args). Write `none yet` when there are none.

Find linked checks by reading the repo's e2e and integration scripts (the profile lists them) and matching them to features by route, page object, command name or test title. A repo with none gets the starter map from the interview, every `Checks` section reading `none yet`.

Fill the Feature map table in verify.md. The map is the maintained verification source: a proof that drives one convenient entry point is incomplete when the map lists others.

## 4. Prove it before handing it over

Run verify.md's own instructions end to end once: launch, doctor, drive ONE mapped feature, capture evidence to a scratch run folder under `runs_dir`, clean up. After cleanup, confirm the evidence still exists. Fix what fails, and run cleanup after every failed iteration too, so broken attempts don't strand processes and ports. A verify file that was never executed is a draft, not a deliverable.

## 5. Hand over

Tell the user where the files are, which feature you proved, and which features still read `none yet` under Checks. Point to `/zeview:maintain-verify` for keeping the map honest as the app changes.
