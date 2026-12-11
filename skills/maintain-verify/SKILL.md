---
name: maintain-verify
description: "Periodic pass that keeps this project's Zeview verify file and feature map honest: parallel source readers per feature, one live session driving every feature, at most one PR (or one local update) of proven corrections. Use for /zeview:maintain-verify or \"audit the verify file\"."
disable-model-invocation: true
---

<!--
Adapted from pstack's maintain-verification-skill (https://github.com/cursor/plugins/tree/main/pstack).
Copyright (c) 2026 Lauren Tan. MIT License, see LICENSES/pstack-MIT.txt in the Zeview repo.
Changes: targets Zeview's verify.md and features/ wherever the profile stores them, checks
the Checks links to e2e scripts, and ships a local update instead of a PR when storage is not committed.
-->

# Maintain the verify file

A feature map rots the moment the app changes. This is the upkeep loop for the verify file `/zeview:create-verify` generated. The unit of rigor is the feature, not every sentence: cover every feature file from source and exercise every feature live, without checking every bullet.

Read `${CLAUDE_PLUGIN_ROOT}/references/safety.md` first. Run `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-locate.sh"`. No verify file → stop and point to `/zeview:create-verify` instead of inventing one.

## Outcomes

Pick one, and say which:

- **clean**: every feature got source and live coverage; nothing worth changing.
- **changed**: proven doc, harness, map or Checks-link corrections. With `storage=committed`, one PR; otherwise one in-place update of the files, listed for the user.
- **blocked**: coverage could not finish or a proven fix could not ship safely. Say exactly what blocked it.

## Edit scope

Only edit the Zeview folder (verify.md, features/, helpers/). Never edit product code during a run: behaviour the map describes that the app no longer does is either doc drift (fix the map) or a product regression (report it, don't paper over it in docs).

## Pass

1. **Index hygiene.** Read verify.md's Feature map and glob `features/`. Fix missing, extra, duplicate or dead entries. Check every `Checks` link still points at an existing script and that its command still selects it, and that every feature with interactive controls has `**Unhappy.**` steps (keyboard and focus, failing retry, empty and long input, phone width). Check that verify.md still launches through the per-run launcher and never a fixed port or path.
2. **Source wave.** One read-only subagent per feature file, launched concurrently. Each explains "how does this user-facing feature work?" from source, flags likely doc drift with citations, names e2e scripts that cover it but aren't linked, and returns one concise live-verification recipe. Subagents never drive the app and never edit files. Return shape: feature summary / source entry points / likely drift or none / unlinked checks / one recipe.
3. **Reconcile.** Every feature file has a returned summary. Merge overlapping recipes into as few app states as practical. Spot-check cited drift; don't re-prove clean claims. Sweep recent churn (`git log --since=<last pass> --stat`) for user-facing surfaces missing from the map; require a concrete source path before calling one missing.
4. **Live pass.** Required even when source looks clean. You own all driving; follow verify.md's launch model. Exercise every feature at least once, and hold three rules the whole pass: (1) never drive an instance you haven't health-checked since it last did something surprising (doctor before the first drive and after any failed drive; where doctor can't see the failure, reset or relaunch); (2) evidence captured so far survives every cleanup, checked at its location, not assumed; (3) nothing a drive started outlives its usefulness. A doctor failure caused by drift in the verify file is drift: fix it and retry once before calling the pass blocked. A feature that can't be reached is `verified-unreachable` only with the concrete prerequisite (auth, entitlement, OS, external state) and the route attempted. Any harness fix gets re-driven live before it ships. Final teardown happens after the last drive.
5. **Triage.** Wrong or missing user-POV description → doc drift, fix it. Working behaviour the harness can't drive → harness gap, fix it (helpers executable, invocation documented). App behaviour that's actually broken → product gap; record it for the user and keep it out of this change.
6. **Ship or stop.** For changed: re-read every changed file, then ship per the outcome rules above. For clean or blocked: report the outcome and the coverage honestly.

Keep run notes (features covered, unreachable prerequisites, confirmed drift, outcome) in the decision log under `runs_dir` with `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-log.sh"`; never commit them.
