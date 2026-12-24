# Discover checklist

Look for each item in the repo. Record what you found with its file and line, or `unknown`. Don't ask the user anything in this phase.

## Stack and surfaces

- Languages and package managers: `package.json`, `pnpm-lock.yaml`, `go.mod`, `pyproject.toml`, `requirements*.txt`, `Cargo.toml`, `pom.xml`, `build.gradle*`, `Gemfile`, `composer.json`, `*.csproj`.
- Frameworks and kind: Next.js, Vite, React, Vue, Svelte, Django, FastAPI, Rails, Spring, Express, Nest, Go HTTP routers. Frontend, backend, full-stack, CLI, library, infra, mobile.
- Monorepo layout: workspaces, `apps/`, `packages/`, `services/`. Note which package is the primary user-facing surface.
- User-facing surfaces: routes, pages, API routers, CLI entry points (`bin` in package.json, `cmd/`), OpenAPI specs.

## How it runs

- Dev commands: package scripts (`dev`, `start`, `serve`), `Makefile`, `Taskfile.yml`, `justfile`, `Procfile`, README quickstart, `CONTRIBUTING.md`.
- Containers: `Dockerfile*`, `docker-compose*.yml`, `compose*.yaml`, devcontainers.
- Ports, env vars and config: `.env.example`, `.env.sample`, config modules, `PORT` defaults.
- Seed and test data: `seed` scripts, fixtures, factories, mock servers (MSW, WireMock), SQL dumps.
- Platform hints: WSL notes in README, `.wslconfig`, `*.ps1` vs `*.sh` scripts, `.gitattributes` line-ending rules, `engines` fields.

## Checks that already exist

- Lint and format: ESLint, Biome, Prettier, Ruff, golangci-lint, RuboCop configs and their scripts.
- Types: `tsc`, mypy, pyright.
- Unit and integration tests: Jest, Vitest, pytest, go test, RSpec.
- E2E: Playwright (`playwright.config.*`, `e2e/`, `tests/e2e/`), Cypress, Selenium, k6, Postman or Bruno collections, contract tests. List every script; the feature map links them.

## CI, deploy and infra

- CI: `.github/workflows/`, `.gitlab-ci.yml`, `Jenkinsfile`, `.circleci/`, `azure-pipelines.yml`, `bitbucket-pipelines.yml`. What runs on PRs, what blocks merges.
- Deploy: Kubernetes manifests, Helm charts, Kustomize, ArgoCD `Application` resources, Terraform, Pulumi, Fly, Vercel, Netlify, Render configs.
- Environments: names like dev, staging, uat, prod in manifests, workflow files, branch rules, env files.
- Home lab hints: Tailscale, `tsnet`, self-hosted runners.

## Data and observability

- Databases: ORM configs, migrations folders, connection env vars.
- DB access tooling: Teleport (`tsh`), bastion scripts, Cloud SQL proxy.
- Logs and metrics: Datadog (`dd-trace`, `datadog.yaml`), BigQuery clients, OpenTelemetry, Sentry, Grafana, Prometheus.
- Secrets: Vault paths, SOPS files, sealed secrets, `.env` conventions.

## Agent context already here

- `CLAUDE.md`, `AGENTS.md`, `.claude/` (skills, agents, settings, hooks), `.cursor/`, existing verify or control skills.
- PR templates and review tools: `.github/pull_request_template.md`, CodeRabbit, Sonar, Danger.

## Principles

- `docs/PRODUCT.md`, `docs/DESIGN.md`, `docs/SECURITY.md`, and docs that cover the same ground under other names: vision, roadmap, style guide, design system, threat model, root or `.github/SECURITY.md`.

## Repo facts

- Visibility: `gh api repos/{owner}/{repo} --jq .private` when `gh` is available.
- Default branch and merge style: `gh api repos/{owner}/{repo} --jq '.default_branch, .allow_squash_merge, .allow_merge_commit'`.
