---
schema: 1
zeview_version: 0.1.4
storage: committed | local | home
updated: YYYY-MM-DD
---

# <Project name> Zeview profile

What Zeview needs to know about this project. `/zeview:setup` writes it; every other Zeview skill reads it. Replace every `<...>` and remove lines that don't apply. Write `unknown` rather than guess; unknowns go under Open gaps.

## Project

- Repo: <owner/repo>
- Kind: <frontend | backend | full-stack | CLI | library | infra | mobile>
- Stack: <languages, frameworks, package manager, versions that matter>
- User-facing surfaces: <web UI at /, REST API under /api, CLI `foo`, ...>
- Existing agent context: <CLAUDE.md, AGENTS.md, .claude/skills/... or none>

## Local environment

- Runs on: <Windows with WSL | macOS | Linux>
- Targets Windows with WSL: <yes | no>
- Working copy for changes: <the main checkout | ../repo-zeview (the main checkout also serves the user's live app)>
- Browser for verify: <headless Chromium via Playwright | none (no UI)>
- Browser deps installed: <yes, on YYYY-MM-DD | no | not needed>
- Browser launch args: <none | --disable-gpu --disable-software-rasterizer> (frames=3/3 on YYYY-MM-DD)
- Base port for verify instances: <3300>
- Real-user e2e: <Claude in Chrome extension | not used>
- Test data: <mock data / seed command / fixtures path>
- Start, stop and health checks: see `verify.md`

## Checks

Fast checks verify runs on every change, in order. Each needs an id, the exact command and whether it blocks.

| id | command | blocks merge |
| --- | --- | --- |
| <lint> | <npm run lint> | yes |
| <typecheck> | <npm run typecheck> | yes |
| <unit> | <npm test> | yes |

E2E scripts are linked per feature in `features/`.

## Environments

| name | how it deploys | deploy control | Claude access |
| --- | --- | --- | --- |
| local | <docker compose up> | n/a | full |
| <staging> | <ArgoCD app staging-foo> | <ArgoCD UI / CLI> | <read-only nonprod role> |
| <prod> | <ArgoCD app prod-foo> | <ArgoCD> | read-only, always |

- nonprod_deploy_for_verify: <allowed | ask | never>
- Secrets for nonprod: <Vault path and read-only role, or none>

## Data and observability

- DB access: <Teleport `tsh db connect ...` read-only | direct | none>
- Logs: <Datadog service:foo | BigQuery dataset.table | kubectl logs | none>
- Metrics: <Datadog dashboard | none>

## Workflow

Chosen in setup phase 3. Says when verify runs, when review runs and in what order.

- Chosen proposal: <A | B | mix> (<YYYY-MM-DD>)
- When verify runs: <after every change | before opening a PR | ...>
- When fresh review runs: <on every PR | on request>
- Review models: <inherit> (add more models for diversity, for example `inherit, sonnet`)
- PR flow: <one PR per change, squash-merged, draft first?>
- Other tools in the loop: <CodeRabbit, Sonar, ...>

## Verify budget

- fix_attempts: 3
- flaky_retry: 1
- quarantine_after_flaky_runs: 2
- restore_after_clean_runs: 10

## Evidence

- Media: <branch | command | local>
- Upload command (media `command` only): <command that takes {file} and prints a URL>
- Repo visibility: <public | private>. On public repos the pack never embeds prod data or private URLs.
- Public media OK: <no | yes, confirmed YYYY-MM-DD> (needed for media `branch` on a public repo)

## Merge policy

The user merges every PR. Earned autonomy arrives in v3; until then this section stays as is.

- Autonomy bar (placeholder): at least 30 Claude PRs of a change type with a change failure rate under 5%; one regression of that type revokes it.

## Setup phases

| phase | status | date |
| --- | --- | --- |
| 1 Discover | <done> | |
| 2 Confirm | <done> | |
| Principles | <done: PRODUCT, DESIGN, SECURITY, or skipped> | |
| 3 Propose | <done> | |
| 4 Environments: local | <done> | |
| 4 Environments: deploy targets | <later (v2)> | |
| 5 Reference skills | <later (v2)> | |
| 6 Automation and CI | <later (v3)> | |

## Open gaps

- <none, or one line per question still unanswered>
