# Local environment (phase 4, local part)

## 1. Detect the platform

```bash
uname -s
grep -qi microsoft /proc/version 2>/dev/null && echo wsl
```

- `Linux` plus `wsl`: Windows with WSL. Work inside the WSL filesystem (`/home/...`), not `/mnt/c/...`: file watching and installs are far slower across the boundary. If the repo sits under `/mnt/`, tell the user and recommend cloning it into the WSL home.
- `Darwin`: macOS.
- `Linux` without `wsl`: Linux.
- Native Windows shell (Git Bash, PowerShell): Zeview's scripts need bash and python3. Recommend running Claude Code inside WSL.

The repo **targets Windows with WSL** when its README, scripts or setup docs say to run it in WSL, or the profile's Local environment says so. That decides the browser step below; it's a property of the repo, not of this machine.

## 2. Start the app

Use the repo's own documented dev command and test data. Prefer mock data or seed scripts for e2e; never point local verify at prod. Confirm readiness with a port, health URL or log line, then stop what you started. If it doesn't start:

- Missing tool or version: say which and how to install it; installing outside the repo needs the user's yes.
- Missing env var: copy from `.env.example` with safe local values; never invent real secrets.
- A missing asset unrelated to verify (a sample config, a static folder): create it as clearly marked verify scaffolding in the verify file's Launch section, so the next run recreates it.

## 3. Browser dependencies

Needed only when the project has a UI to drive.

- Repo targets Windows with WSL: ask the user, then run inside WSL `npx playwright install-deps chromium` (needs sudo) and `npx playwright install chromium`. Verify then runs headless in WSL.
- macOS, Linux, CI: no extra system step. `npx playwright install chromium` if the repo doesn't already pin a Playwright browser.
- If the repo already uses Playwright, use its pinned version (`npx playwright --version` from the repo) so browsers match.

Record what was installed and when in the profile.

## 4. Real-user e2e

Headless Playwright covers verify. For flows that need a real signed-in browser (OAuth, extensions, third-party widgets), the user's Chrome is driven through the Claude in Chrome extension when it's connected. Record in the profile which features need it; verify then asks before driving the user's own browser.

## 5. Nonprod secrets

If verify needs nonprod services, the profile names the Vault path and a read-only nonprod role. Fetch at run time, keep secrets in the environment of the process that needs them, never in files under the repo or in logs.
