#!/usr/bin/env bash
# Find where this project's Zeview files live, or create the folder for them.
#
# Usage:
#   zeview-locate.sh                 print key=value lines for the current repo
#   zeview-locate.sh init <storage>  create the Zeview folder; storage is one of
#                                    committed | local | home
#
# Output keys: repo_root, main_root, slug, storage, zeview_dir, profile,
# verify, state_dir, runs_dir, work_dir. storage is "none" when setup has
# not run.
#
# ZEVIEW_HOME overrides the home folder (default ~/.zeview).
# ZEVIEW_WORK overrides where review worktrees go (default
# ${TMPDIR:-/tmp}/zeview-work). That path must have no segment starting
# with a dot: servers such as Express sendFile refuse to serve from one.
set -euo pipefail

zeview_home="${ZEVIEW_HOME:-$HOME/.zeview}"

repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
	printf 'zeview-locate: not inside a git repository\n' >&2
	exit 2
}

# In a linked worktree (the fresh reviewer works in one), a local or
# home profile belongs to the main checkout, so resolve that too.
# `git worktree list` names the main worktree first; this also holds for
# submodules and --separate-git-dir, where the git dir isn't <root>/.git.
main_root="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
[ -n "$main_root" ] && [ -d "$main_root" ] || main_root="$repo_root"

remote="$(git config --get remote.origin.url 2>/dev/null || true)"
if [ -n "$remote" ]; then
	# git@github.com:owner/repo.git, https://host/owner/repo(.git) -> owner__repo
	path="${remote%.git}"
	path="${path##*[:/]}"
	owner="${remote%.git}"
	owner="${owner%/*}"
	owner="${owner##*[:/]}"
	slug="${owner}__${path}"
else
	slug="$(basename "$main_root")"
fi
slug="$(printf '%s' "$slug" | tr -c 'A-Za-z0-9._-' '_')"

home_dir="$zeview_home/projects/$slug"
state_dir="$zeview_home/state/$slug"
runs_dir="$zeview_home/runs/$slug"
work_dir="${ZEVIEW_WORK:-${TMPDIR:-/tmp}/zeview-work}/$slug"
case "/$work_dir/" in
	*/.*)
		printf 'zeview-locate: work_dir %s has a dot segment; apps that ignore dotfiles will 404 there. Set ZEVIEW_WORK to a path without one.\n' "$work_dir" >&2
		exit 3
		;;
esac

is_excluded() {
	# true when .zeview/ is hidden through .git/info/exclude (or any ignore rule)
	git -C "$main_root" check-ignore -q "$main_root/.zeview/profile.md" 2>/dev/null
}

detect() {
	if [ -f "$repo_root/.zeview/profile.md" ] && git -C "$repo_root" ls-files --error-unmatch .zeview/profile.md >/dev/null 2>&1; then
		storage=committed
		zeview_dir="$repo_root/.zeview"
	elif [ -f "$main_root/.zeview/profile.md" ]; then
		if is_excluded; then storage=local; else storage=committed; fi
		zeview_dir="$main_root/.zeview"
	elif [ -f "$home_dir/profile.md" ]; then
		storage=home
		zeview_dir="$home_dir"
	else
		storage=none
		zeview_dir=""
	fi
}

print() {
	printf 'repo_root=%s\n' "$repo_root"
	printf 'main_root=%s\n' "$main_root"
	printf 'slug=%s\n' "$slug"
	printf 'storage=%s\n' "$storage"
	printf 'zeview_dir=%s\n' "$zeview_dir"
	if [ -n "$zeview_dir" ]; then
		printf 'profile=%s\n' "$zeview_dir/profile.md"
		printf 'verify=%s\n' "$zeview_dir/verify.md"
	else
		printf 'profile=\nverify=\n'
	fi
	printf 'state_dir=%s\n' "$state_dir"
	printf 'runs_dir=%s\n' "$runs_dir"
	printf 'work_dir=%s\n' "$work_dir"
}

case "${1:-}" in
	"")
		detect
		print
		;;
	init)
		want="${2:-}"
		case "$want" in
			committed)
				zeview_dir="$main_root/.zeview"
				;;
			local)
				zeview_dir="$main_root/.zeview"
				# --path-format=absolute needs git 2.31; resolve the path by hand.
				exclude="$(cd "$main_root" && git rev-parse --git-path info/exclude)"
				case "$exclude" in /*) ;; *) exclude="$main_root/$exclude" ;; esac
				mkdir -p "$(dirname "$exclude")"
				touch "$exclude"
				grep -qxF '/.zeview/' "$exclude" || printf '/.zeview/\n' >>"$exclude"
				;;
			home)
				zeview_dir="$home_dir"
				;;
			*)
				printf 'usage: zeview-locate.sh init committed|local|home\n' >&2
				exit 1
				;;
		esac
		mkdir -p "$zeview_dir/features" "$state_dir" "$runs_dir" "$work_dir"
		storage="$want"
		print
		;;
	*)
		printf 'usage: zeview-locate.sh [init committed|local|home]\n' >&2
		exit 1
		;;
esac
