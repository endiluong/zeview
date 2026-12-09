# Local environment (phase 4, local part)

## 1. Detect the platform

```bash
uname -s
grep -qi microsoft /proc/version 2>/dev/null && echo wsl
```

- `Linux` plus `wsl`: Windows with WSL. Work inside the WSL filesystem (`/home/...`), not `/mnt/c/...`: file watching and installs are far slower across the boundary. If the repo sits under `/mnt/`, tell the user and recommend cloning it into the WSL home.
- `Darwin`: macOS.
- `Linux` without `wsl`: Linux.
- Native Windows (`uname -s` prints `MINGW*`, `MSYS*` or `CYGWIN*`, or the shell is PowerShell): stop. Claude Code must run inside WSL for a repo that runs in WSL. From Windows it can't reach the WSL session transcript, the plugin's `zeview:fresh-reviewer` agent, or `${CLAUDE_SESSION_ID}` for the WSL side, so the review and the usage numbers break. Tell the user to open a WSL terminal, `cd` into the repo there, install Zeview inside WSL (`/plugin install zeview --marketplace endiluong/zeview`) and run `claude` from there.

The repo **targets Windows with WSL** when its README, scripts or setup docs say to run it in WSL, or the profile's Local environment says so. That decides the browser step below; it's a property of the repo, not of this machine.

## 2. Keep the user's own server out of reach

Check whether the main checkout is also what the user is running day to day: a dev or preview server whose files come from this folder (`ss -ltnp` or `lsof -iTCP -sTCP:LISTEN -P`, then `readlink /proc/<pid>/cwd` on Linux and WSL, `lsof -a -d cwd -p <pid>` on macOS), or a built folder such as `dist/` that a running server serves. If so, building or switching branches in this checkout changes what the user is using. Tell them, and ask for a separate working copy for changes: a second clone or `git worktree add ../<repo>-zeview`. Record the answer as `Working copy` in the profile. Never stop or restart the user's server.

## 3. Start the app

Use the repo's own documented dev command and test data, started through `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-app.py" start` (see the `create-verify` skill's "Refuse shared test servers") so it gets its own port and data folder and never collides with the user's server. Prefer mock data or seed scripts for e2e; never point local verify at prod. Confirm readiness with a port, health URL or log line, then stop what you started. If it doesn't start:

- Missing tool or version: say which and how to install it; installing outside the repo needs the user's yes.
- Missing env var: copy from `.env.example` with safe local values; never invent real secrets.
- A missing asset unrelated to verify (a sample config, a static folder): create it as clearly marked verify scaffolding in the verify file's Launch section, so the next run recreates it.

## 4. Browser dependencies

Needed only when the project has a UI to drive.

- Repo targets Windows with WSL: `npx playwright install-deps chromium` needs `sudo` and a password, which you can't type. Ask the user to run it themselves, in their WSL terminal or with `! sudo npx playwright install-deps chromium` in this session, and wait for them. Then run `npx playwright install chromium`.
- macOS, Linux, CI: no extra system step. `npx playwright install chromium` if the repo doesn't already pin a Playwright browser.
- If the repo already uses Playwright, use its pinned version (`npx playwright --version` from the repo) so browsers match.

Installing is not enough: check that Chromium draws frames. From the repo folder:

```bash
node "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-browser-check.cjs"
```

It launches headless Chromium three times and waits for a `requestAnimationFrame` in each. Under WSL, Chromium often starts fine but never draws, and then every Playwright click hangs on "waiting for element to be stable". If it prints less than `frames=3/3`, retry with:

```bash
node "${CLAUDE_PLUGIN_ROOT}/scripts/zeview-browser-check.cjs" --args "--disable-gpu --disable-software-rasterizer"
```

Record the args that gave `frames=3/3` as `Browser launch args` in the profile, and put them in every launch in verify.md's Drive section (`chromium.launch({ args: [...] })`) and in any preload the repo's own e2e scripts need. If no args give 3/3, stop and report it; a verify file that can't click is not usable.

Record what was installed and when in the profile.

## 5. Real-user e2e

Headless Playwright covers verify. For flows that need a real signed-in browser (OAuth, extensions, third-party widgets), the user's Chrome is driven through the Claude in Chrome extension when it's connected. Record in the profile which features need it; verify then asks before driving the user's own browser.

## 6. Nonprod secrets

If verify needs nonprod services, the profile names the Vault path and a read-only nonprod role. Fetch at run time, keep secrets in the environment of the process that needs them, never in files under the repo or in logs.
