#!/usr/bin/env bash
# Find a project's principle docs: PRODUCT.md, DESIGN.md and SECURITY.md.
#
# Usage:
#   zeview-docs.sh [--ref REF] [--out DIR]
#
# Each doc is looked up in the repo's docs/ folder first, then, when the
# project's Zeview storage is local or home, in <zeview_dir>/docs/.
#   --ref REF  read docs/ from this commit instead of the working tree. Reviews
#              pass the PR's base, so a PR can't loosen the rules it is held to.
#   --out DIR  copy the docs that were found into DIR.
#
# Output: one product=, design= and security= line, each a path or "missing",
# then one "warning: ..." line per missing doc. With --out the path is the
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

# fetch FILE: put the doc's text in $tmp and its location in $found.
fetch() {
	if [ -n "$ref" ]; then
		found="$ref:docs/$1"
		git -C "$repo_root" show "$found" >"$tmp" 2>/dev/null && grep -q '[^[:space:]]' "$tmp" && return 0
	else
		found="$repo_root/docs/$1"
		[ -f "$found" ] && cat "$found" >"$tmp" && grep -q '[^[:space:]]' "$tmp" && return 0
	fi
	[ -n "$private_docs" ] || return 1
	found="$private_docs/$1"
	[ -f "$found" ] && cat "$found" >"$tmp" && grep -q '[^[:space:]]' "$tmp"
}

warnings=""
for key in product design security; do
	file="$(printf '%s' "$key" | tr '[:lower:]' '[:upper:]').md"
	if fetch "$file"; then
		if [ -n "$out" ]; then
			cat "$tmp" >"$out/$file"
			found="$out/$file"
		fi
		printf '%s=%s\n' "$key" "$found"
	else
		printf '%s=missing\n' "$key"
		warnings="${warnings}warning: docs/$file not found${ref:+ on $ref}, so its check was skipped. Create it with /zeview:setup principles.
"
	fi
done
printf '%s' "$warnings"
