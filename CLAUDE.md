# Zeview repo

This repo is the Zeview Claude Code plugin and its one-plugin marketplace. The design doc is the source of truth for scope and settled decisions: https://claude.ai/artifact/2TjhvF4u3PRywnLFb5heCj

## Layout

- `.claude-plugin/plugin.json` and `marketplace.json`: the plugin and its marketplace (one plugin, `source: "./"`).
- `skills/<name>/SKILL.md`: the plugin's skills, invoked as `/zeview:<name>`. Skill-specific files sit in `skills/<name>/references/`.
- `agents/`: plugin subagents, spawned as `zeview:<name>`.
- `references/`: files every skill reads (`safety.md`, `storage.md`). Skills reach them through `${CLAUDE_PLUGIN_ROOT}`.
- `templates/`: the project profile and verify file shapes that setup fills in, and `docs/`, the three principle docs it drafts.
- `scripts/`: helpers the skills run. Bash and Python 3 standard library only, so they work on WSL, macOS and Linux with nothing installed. One exception: `zeview-browser-check.cjs` is Node, because it has to load the project's own Playwright; it only runs in projects that already have Node and Playwright.
- `tests/run.sh`: tests for the scripts.

## Rules

- Keep the plugin universal. No project names, paths, stacks or company tools baked in; anything project-specific belongs in a project's profile, written by `/zeview:setup`. ZBoard is the pilot project, never a default.
- Build only what the design doc's roadmap puts in the current version. Later-version features get a one-line mention where the user would look for them, not a stub.
- Content adapted from pstack keeps an attribution comment naming the source skill and "Copyright (c) 2026 Lauren Tan, MIT License, see LICENSES/pstack-MIT.txt". Don't remove them.
- The safety rules in `references/safety.md` are not configurable. A change that weakens one needs the owner's explicit decision.
- A breaking change to the profile format (a renamed or removed field, a changed meaning) means bumping `schema` in `templates/profile.md` and the check in `references/storage.md`. A new optional field doesn't: skills treat a missing field as its default.
- Skill text is read by agents mid-task: write exact commands and paths, plain words, no filler.

## Before opening a PR

```bash
tests/run.sh
claude plugin validate .
```

Both must pass. Bump `version` in `.claude-plugin/plugin.json` for any change users should receive, and tag releases `vX.Y.Z` so machines can pin them.
