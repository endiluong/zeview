# Where Zeview keeps its files

Run `"${CLAUDE_PLUGIN_ROOT}/scripts/zeview-locate.sh"` from inside the repo. It prints `key=value` lines; read them instead of guessing paths.

| Key | Meaning |
| --- | --- |
| `storage` | `committed`, `local`, `home`, or `none` when setup has not run |
| `zeview_dir` | Folder holding `profile.md`, `verify.md` and `features/` |
| `profile` | The project profile (`templates/profile.md` shape) |
| `verify` | The project verify file (`templates/verify.md` shape) |
| `state_dir` | Machine-local state, such as flaky-check counts. Always under `~/.zeview/state/` |
| `runs_dir` | Run records, screenshots and decision logs. Always under `~/.zeview/runs/` |
| `work_dir` | Review worktrees and per-run app data. Defaults to `${TMPDIR:-/tmp}/zeview-work/<slug>`; set `ZEVIEW_WORK` to move it. Never under a dot folder, because many servers refuse to serve files from a path with a dot segment |
| `main_root` | The main checkout. Differs from `repo_root` inside a linked worktree |

The three storage choices, picked per project during `/zeview:setup`:

- **committed**: `<repo>/.zeview/`, in git, shared with the team. Changes to it go through PRs like any other file.
- **local**: `<repo>/.zeview/`, hidden through `.git/info/exclude`, so it never shows up in `git status` and is never committed. Setup adds the exclude line.
- **home**: `~/.zeview/projects/<owner>__<repo>/`. Nothing at all is added to the repo. Use for work repos where the team hasn't adopted Zeview.

The principle docs (`PRODUCT.md`, `DESIGN.md`, `SECURITY.md`) go in `<repo>/docs/` with `committed` storage and in `<zeview_dir>/docs/` with `local` or `home`. `scripts/zeview-docs.sh` finds them. With `local` or `home`, a doc in `<zeview_dir>/docs/` wins over the repo's `docs/`, and its text is never quoted on a PR.

Run records, screenshots, state and stats never go in the repo, whatever the storage choice. Set `ZEVIEW_HOME` to move `~/.zeview`.

## Schema version

`profile.md` starts with YAML front matter holding `schema: 1`. Every skill checks it before reading further:

- Same number: go on. A field the profile doesn't have yet takes its default (newer releases add optional fields without bumping the schema).
- Lower number: tell the user which setup phase to re-run to upgrade the profile, and stop.
- Higher number: the profile was written by a newer Zeview. Tell the user to update the plugin on this machine (or that another machine pinned a newer release), and stop.

A machine pins a release by adding the marketplace at a tag, for example `/plugin marketplace add endiluong/zeview#v0.1.0`, so an update tried at home can't break a work project mid-sprint.
