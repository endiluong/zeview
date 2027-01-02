#!/usr/bin/env bash
# Publish evidence media to an orphan branch in the repo and print one
# embeddable URL per file, so the PR evidence pack shows images.
#
# Usage:
#   zeview-upload.sh --dest <folder> [--allow-public] [--repo owner/name]
#                    [--remote origin] [--branch zeview-evidence] FILE...
#
# Files land at <branch>:<dest>/<basename>, or a short name (see below). The branch never touches your
# working tree, index or current branch: the commit is built with git
# plumbing and pushed straight to the remote. URLs are pinned to the commit:
#   https://github.com/<owner>/<name>/raw/<sha>/<dest>/<file>
# A URL over 140 characters gets a short name instead, built from the file's
# content: <first folder of dest>/<16 hex digits>.<extension>. Claude Code's
# cloud sessions turn image links with a URL of 150 or more characters into
# plain text whenever they edit a PR body, which broke earlier packs.
# GitHub shows them only to people who can see the repo, so on a private
# repo the images stay private.
#
# On a public repo the script refuses unless --allow-public is given; pass it
# only when the profile records "Public media OK: yes".
#
# Prints lines "<file>\t<url>". Needs git; needs gh unless --repo is given
# together with --allow-public (as the tests do).
set -euo pipefail

dest=""
allow_public=0
repo=""
remote=origin
branch=zeview-evidence
files=()
while [ $# -gt 0 ]; do
	case "$1" in
		--dest) dest="$2"; shift 2 ;;
		--allow-public) allow_public=1; shift ;;
		--repo) repo="$2"; shift 2 ;;
		--remote) remote="$2"; shift 2 ;;
		--branch) branch="$2"; shift 2 ;;
		--) shift; files+=("$@"); break ;;
		-*) printf 'zeview-upload: unknown option %s\n' "$1" >&2; exit 1 ;;
		*) files+=("$1"); shift ;;
	esac
done
if [ -z "$dest" ] || [ "${#files[@]}" -eq 0 ]; then
	printf 'usage: zeview-upload.sh --dest <folder> [--allow-public] FILE...\n' >&2
	exit 1
fi
case "$dest" in
	/*|*..*) printf 'zeview-upload: --dest must be a relative path without ..\n' >&2; exit 1 ;;
esac
dest="${dest%/}"

if [ -z "$repo" ]; then
	url="$(git remote get-url "$remote")"
	case "$url" in
		*github.com[:/]*) ;;
		*) printf 'zeview-upload: remote %s is not on github.com; this helper only builds GitHub URLs\n' "$remote" >&2; exit 1 ;;
	esac
	repo="${url%.git}"
	repo="${repo#*github.com[:/]}"
fi
if ! printf '%s' "$repo" | grep -Eq '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'; then
	printf 'zeview-upload: cannot tell owner/name from %s; pass --repo owner/name\n' "$repo" >&2
	exit 1
fi

if [ "$allow_public" -ne 1 ]; then
	private="$(gh api "repos/$repo" --jq .private)"
	if [ "$private" != "true" ]; then
		printf 'zeview-upload: %s is public, so these images would be public. Refusing without --allow-public (needs "Public media OK: yes" in the profile).\n' "$repo" >&2
		exit 4
	fi
fi

for f in "${files[@]}"; do
	[ -f "$f" ] || { printf 'zeview-upload: no such file %s\n' "$f" >&2; exit 1; }
done
dupes="$(for f in "${files[@]}"; do basename "$f"; done | sort | uniq -d)"
if [ -n "$dupes" ]; then
	printf 'zeview-upload: two files share the name %s; upload them under different --dest folders\n' "$dupes" >&2
	exit 1
fi

urlpath() {
	python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$1"
}

max_url=140
# The commit SHA isn't known yet, but it is always 40 characters in a URL.
url_for() { printf 'https://github.com/%s/raw/%s/%s' "$repo" "$1" "$(urlpath "$2")"; }
forty=0000000000000000000000000000000000000000
paths=()
blobs=()
for f in "${files[@]}"; do
	blob="$(git hash-object -w -- "$f")"
	name="$(basename "$f")"
	path="$dest/$name"
	url="$(url_for "$forty" "$path")"
	if [ "${#url}" -gt "$max_url" ]; then
		ext="$(printf '%s' "$name" | sed -nE 's/.*(\.[A-Za-z0-9]{1,8})$/\1/p')"
		path="${dest%%/*}/${blob:0:16}$ext"
		url="$(url_for "$forty" "$path")"
		if [ "${#url}" -gt "$max_url" ]; then
			printf 'zeview-upload: the URL of %s is still %s characters long; use a shorter first folder in --dest\n' "$f" "${#url}" >&2
		fi
	fi
	blobs+=("$blob")
	paths+=("$path")
done

# Build the new commit on top of the remote branch, if it exists.
parent=""
if git fetch -q "$remote" "refs/heads/$branch" 2>/dev/null; then
	parent="$(git rev-parse FETCH_HEAD)"
fi

index="$(mktemp)"
rm -f "$index"
trap 'rm -f "$index"' EXIT
export GIT_INDEX_FILE="$index"
if [ -n "$parent" ]; then
	git read-tree "$parent"
else
	git read-tree --empty
fi
for i in "${!files[@]}"; do
	git update-index --add --cacheinfo "100644,${blobs[$i]},${paths[$i]}"
done
tree="$(git write-tree)"
unset GIT_INDEX_FILE

msg="zeview evidence: $dest"
if [ -n "$parent" ]; then
	commit="$(git commit-tree "$tree" -p "$parent" -m "$msg")"
else
	commit="$(git commit-tree "$tree" -m "$msg")"
fi
git push -q "$remote" "$commit:refs/heads/$branch"

for i in "${!files[@]}"; do
	printf '%s\t%s\n' "${files[$i]}" "$(url_for "$commit" "${paths[$i]}")"
done
