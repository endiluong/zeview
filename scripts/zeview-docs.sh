#!/usr/bin/env bash
# Find a project's principle docs: PRODUCT.md, DESIGN.md and SECURITY.md.
#
# Usage:
#   zeview-docs.sh [--ref REF] [--out DIR]
#
# When the project's Zeview storage is local or home, a doc in
# <zeview_dir>/docs/ wins; otherwise the repo's docs/ folder is used.
#   --ref REF  read docs/ from this commit instead of the working tree. Reviews
#              pass the PR's base, so a PR can't loosen the rules it is held to.
#   --out DIR  copy the docs that were found into DIR.
#
# Output: one product=, design= and security= line, each a path or "missing";
# for a doc that was found, a <key>_from= line, "repo" or "private" (private docs
# must not be quoted on a PR); then one "warning: ..." line per missing doc. With --out the path is the
# copy; with --ref alone it is REF:docs/<file>. An empty file counts as missing.
#
# Exit codes: 0 even when docs are missing, 1 for bad usage, 2 when the repo or
# REF can't be read.
set -euo pipefail

usage() {
	printf 'usage: zeview-docs.sh [--ref REF] [--out DIR]\n' >&2
	exit 1
}

ref=""
out=""
while [ $# -gt 0 ]; do
	[ $# -ge 2 ] && [ -n "$2" ] || usage
	case "$1" in
		--ref) ref="$2" ;;
		--out) out="$2" ;;
		*) usage ;;
	esac
	shift 2
done

located="$("$(dirname "${BASH_SOURCE[0]}")/zeview-locate.sh")" || exit 2
val() { printf '%s\n' "$located" | sed -n "s/^$1=//p"; }
repo_root="$(val repo_root)"
private_docs=""
case "$(val storage)" in local | home) private_docs="$(val zeview_dir)/docs" ;; esac

if [ -n "$ref" ] && ! git -C "$repo_root" rev-parse --verify --quiet "$ref^{commit}" >/dev/null; then
	printf 'zeview-docs: no commit named %s here; fetch it first\n' "$ref" >&2
	exit 2
fi
[ -z "$out" ] || mkdir -p "$out"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

has_text() { grep -q '[^[:space:]]' "$tmp"; }

# from_private FILE, from_repo FILE: put the doc's text in $tmp and its location
# in $found; fail when it isn't there or is blank.
from_private() {
	[ -n "$private_docs" ] || return 1
	found="$private_docs/$1"
	[ -f "$found" ] && cat "$found" >"$tmp" && has_text
}
from_repo() {
	if [ -z "$ref" ]; then
		found="$repo_root/docs/$1"
		[ -f "$found" ] && cat "$found" >"$tmp" && has_text
		return
	fi
	found="$ref:docs/$1"
	# Follow symlinks inside the commit: `git show` would print the link's target path.
	local sha type
	read -r sha type _ < <(printf '%s\n' "$found" | git -C "$repo_root" cat-file --batch-check --follow-symlinks) || return 1
	[ "$type" = blob ] && git -C "$repo_root" cat-file blob "$sha" >"$tmp" && has_text
}

warnings=""
for key in product design security; do
	file="$(printf '%s' "$key" | tr '[:lower:]' '[:upper:]').md"
	from=private
	from_private "$file" || { from=repo; from_repo "$file"; } || from=""
	if [ -n "$from" ]; then
		if [ -n "$out" ]; then
			cat "$tmp" >"$out/$file"
			found="$out/$file"
		fi
		printf '%s=%s\n' "$key" "$found"
		printf '%s_from=%s\n' "$key" "$from"
	else
		printf '%s=missing\n' "$key"
		warnings="${warnings}warning: docs/$file not found${ref:+ on $ref}, so its check was skipped. Create it with /zeview:setup principles.
"
	fi
done
printf '%s' "$warnings"
