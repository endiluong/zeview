---
name: setup
description: "Guided first-time setup that tailors Zeview to one repo: discover the stack, confirm what the code can't show, draft the product, design and security docs, compare 2+ workflow proposals from separate agents, set up the local environment and generate the project verify file. Use for /zeview:setup, \"set up zeview\", or when another Zeview skill finds no profile. Re-runnable per phase: /zeview:setup <phase>."
argument-hint: "[discover | confirm | principles | propose | local-env]"
disable-model-invocation: true
---

# Zeview setup

Tailor Zeview to the repo you are in. Research first, ask second: everything the code can show, you find yourself; the user answers only what the code can't show. The output is a project profile, a verify file with a feature map, and a working local environment, so `/zeview:verify` can prove changes from the next session on.

Before anything else, read `${CLAUDE_PLUGIN_ROOT}/references/safety.md` and `${CLAUDE_PLUGIN_ROOT}/references/storage.md`. The safety rules bind every phase.

Check where you run: `uname -s`. If it prints `MINGW*`, `MSYS*` or `CYGWIN*`, or your shell is PowerShell, and the repo lives in WSL, stop and follow `references/local-env.md` section 1: Claude Code has to run inside WSL for Zeview to work there.

## Where you are

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-locate.sh"`.

- `storage=none`: first run. Do all phases in order.
- A profile exists: read it, check its `schema` (see storage.md), and show the user its Setup phases table. If `$ARGUMENTS` names a phase, redo only that phase. Otherwise ask which phase to redo; a re-run keeps every answer that is still true.

Keep a decision log for the whole setup: `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-log.sh" <runs_dir>/setup-<date>.tsv <phase> <decision> <why> <evidence> <result>`. One row per decision the user makes or you make on their behalf.

## Phase 1: Discover

Read the repo and fill a draft profile from `${CLAUDE_PLUGIN_ROOT}/templates/profile.md`. Work through `references/discover.md`; it lists what to look for and where. Run independent searches in parallel. Cite the file behind every value you fill (`package.json:12`), so the user can check you in phase 2.

Write the draft to a scratch path (`<runs_dir>/setup-draft-profile.md`), not the repo; nothing is stored in the project until phase 2 picks the storage. Every value you couldn't establish goes under Open gaps as a question.

## Phase 2: Confirm

Show the draft as a short summary (stack, surfaces, how it runs, environments, checks), with the evidence for each line. Then ask only the open gaps, plus the questions the code never answers. Use `AskUserQuestion` with concrete options drawn from what you found; batch related questions, at most four per round.

Always ask, unless already answered:

1. **Storage.** Where this project's Zeview files live: committed (`.zeview/` in git, shared with the team), local (`.zeview/` hidden through `.git/info/exclude`), or home (`~/.zeview/projects/...`, nothing in the repo). Recommend home for a work repo whose team hasn't adopted Zeview, committed for a personal repo.
2. **Review timing.** When verify and fresh review run, and in what order with other tools already in the loop (CI, CodeRabbit, human reviewers).
3. **Environments.** Prod and nonprod differences, how each deploys, and whether verify may deploy to nonprod (`allowed`, `ask` or `never`).
4. **Data access.** DB access (for example Teleport) and where logs and metrics live (for example Datadog, BigQuery). Confirm prod access is read-only; if the user's only prod credentials can write, record that as a gap and never use them.
5. **Evidence media.** Where screenshots and videos go, since GitHub's API can't attach images to a PR:
   - `branch` (recommended for private repos): Zeview pushes them to an orphan `zeview-evidence` branch in the same repo and the pack embeds them, visible only to people who can see the repo.
   - `command`: an upload command the user gives (a private bucket, for example) that takes `{file}` and prints a URL.
   - `local`: files stay on this machine and the pack lists their paths.
   On a public repo, `branch` makes screenshots public. Offer it only if the user confirms the app's screens and test data are fine to publish, and record that as `Public media OK: yes` in the profile.

If the repo already has CI and deploy infra, also ask whether to run the deeper phases (4 deploy targets, 5, 6) now or later. In this release they are not built yet: record the answer as `later` with the version that brings them (v2 for 4 and 5, v3 for 6).

The phase ends when Open gaps is empty or holds only items the user chose to leave open. Then run `zeview-locate.sh init <storage>`, write the profile to the printed `profile` path, and set the phase table. For `committed`, tell the user the files are new and uncommitted; they go in through a normal PR.

## Principles

Follow `references/principles.md`: draft `PRODUCT.md`, `DESIGN.md` and `SECURITY.md` from the repo, have the user correct them, and save them where the profile's `storage` says. The reviewer checks PRs against them. Optional: if the user skips it, go on, and reviews warn about the missing docs.

A project set up before this step existed runs only this: `/zeview:setup principles`.

## Phase 3: Propose

At least two separate agents each design a workflow from the confirmed profile. Separate agents, not one agent writing two options, so the proposals don't converge.

1. Read `references/proposer-prompt.md`. Fill it with the profile text and one lens per agent: lens A **least friction** and lens B **most assurance**. Add lens C **team fit** when the profile shows other humans or review tools in the loop.
2. Launch all proposers in one message with the Agent tool (`subagent_type: general-purpose`), read-only work, no file edits.
3. Show the proposals side by side in one table: when verify runs, what it covers, when review runs, what the evidence pack holds, what blocks a PR, rough time and token cost per PR, pros, cons. Below the table, one line on where they disagree and your recommendation with its reason.
4. The user picks one or mixes them. Write the result to the profile's Workflow section with the date, and log the choice.

## Phase 4 (local part): Local environment

Verify can't start the app without this, so v1 includes it. Follow `references/local-env.md`. In short:

1. Detect where this machine runs (Windows with WSL, macOS, Linux) and whether the repo targets Windows with WSL.
2. Check whether the main checkout is also the user's live server. If it is, ask for a separate working copy for changes and record it.
3. Make the app start locally with the repo's own documented command and test data (mock data or seed scripts), through Zeview's per-run launcher. If it doesn't start, fix the setup gap or report it precisely; don't generate a verify file against a broken base.
4. Install browser dependencies only where needed, and only after the user says yes (it touches the system outside the repo; the `sudo` step is the user's to type). Then run the frame check and record the Chromium args that pass it.
5. Generate the verify file and feature map with the `create-verify` skill (`/zeview:create-verify`), which also proves it once end to end.

Deploy targets (staging, UAT, prod, home servers over Tailscale) are the rest of phase 4 and arrive in v2. Record them in the profile's Environments table now if the user told you about them in phase 2.

## Finish

1. Update the profile's Setup phases table and `updated` date.
2. Show the user a short summary: where the files are, the chosen workflow in one line, the features in the map, and what the first `/zeview:verify` will do.
3. Point to `/zeview:maintain-verify` for keeping the feature map honest as the app changes.
