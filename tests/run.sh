#!/usr/bin/env bash
# Tests for Zeview's helper scripts. Needs bash, git and python3.
# Usage: tests/run.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
scripts="$root/scripts"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export ZEVIEW_HOME="$tmp/zhome"
export GIT_CONFIG_GLOBAL="$tmp/gitconfig"
git config --global user.email test@example.com
git config --global user.name test
git config --global init.defaultBranch main

pass=0
fail=0
check() {
	local name="$1" got="$2" want="$3"
	if [ "$got" = "$want" ]; then
		pass=$((pass + 1))
	else
		fail=$((fail + 1))
		printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$name" "$want" "$got"
	fi
}
val() { printf '%s\n' "$1" | sed -n "s/^$2=//p"; }

new_repo() {
	local dir="$1"
	git init -q "$dir"
	git -C "$dir" remote add origin "git@github.com:acme/$(basename "$dir").git"
	git -C "$dir" commit -q --allow-empty -m init
}

# --- zeview-locate.sh -------------------------------------------------------

new_repo "$tmp/app"
cd "$tmp/app"

out="$("$scripts/zeview-locate.sh")"
check "locate: no profile" "$(val "$out" storage)" "none"
check "locate: slug from remote" "$(val "$out" slug)" "acme__app"
check "locate: runs under home" "$(val "$out" runs_dir)" "$ZEVIEW_HOME/runs/acme__app"

out="$("$scripts/zeview-locate.sh" init home)"
echo "schema: 1" >"$(val "$out" profile)"
out="$("$scripts/zeview-locate.sh")"
check "locate: home storage" "$(val "$out" storage)" "home"
check "locate: home dir" "$(val "$out" zeview_dir)" "$ZEVIEW_HOME/projects/acme__app"
check "locate: home leaves repo clean" "$(git status --porcelain)" ""

new_repo "$tmp/local"
cd "$tmp/local"
out="$("$scripts/zeview-locate.sh" init local)"
echo "schema: 1" >"$(val "$out" profile)"
out="$("$scripts/zeview-locate.sh")"
check "locate: local storage" "$(val "$out" storage)" "local"
check "locate: local hidden from git" "$(git status --porcelain)" ""
"$scripts/zeview-locate.sh" init local >/dev/null
check "locate: exclude line added once" "$(grep -c '^/.zeview/$' .git/info/exclude)" "1"

# Worktree of a repo with local storage finds the main checkout's profile.
git worktree add -q --detach "$tmp/local-wt" HEAD
out="$(cd "$tmp/local-wt" && "$scripts/zeview-locate.sh")"
check "locate: worktree finds local profile" "$(val "$out" storage)" "local"
check "locate: worktree main_root" "$(val "$out" main_root)" "$tmp/local"

new_repo "$tmp/team"
cd "$tmp/team"
out="$("$scripts/zeview-locate.sh" init committed)"
echo "schema: 1" >"$(val "$out" profile)"
check "locate: committed before add" "$("$scripts/zeview-locate.sh" | sed -n 's/^storage=//p')" "committed"
git add .zeview && git commit -q -m "add zeview"
check "locate: committed after add" "$("$scripts/zeview-locate.sh" | sed -n 's/^storage=//p')" "committed"
git worktree add -q --detach "$tmp/team-wt" HEAD
check "locate: worktree uses its own committed copy" \
	"$(cd "$tmp/team-wt" && "$scripts/zeview-locate.sh" | sed -n 's/^zeview_dir=//p')" "$tmp/team-wt/.zeview"

# --- zeview-checks.py -------------------------------------------------------

st="$tmp/state"
c() { python3 "$scripts/zeview-checks.py" --state "$st" "$@"; }

out="$(c record e2e:a flaky --run r1)"
check "checks: one flaky run stays active" "$(printf '%s' "$out" | cut -f2)" "status=active"
out="$(c record e2e:a flaky --run r1)"
check "checks: same run counted once" "$(printf '%s' "$out" | cut -f4)" "flaky_runs=1"
out="$(c record e2e:a flaky --run r2)"
check "checks: second flaky run quarantines" "$(printf '%s' "$out" | cut -f2,6)" "status=quarantined	QUARANTINED"
check "checks: quarantined is non-blocking" "$(c status e2e:a | cut -f3)" "non-blocking"
for i in 1 2 3 4 5 6 7 8 9; do c record e2e:a pass --run "p$i" >/dev/null; done
check "checks: 9 clean runs not enough" "$(c status e2e:a | cut -f2)" "status=quarantined"
c record e2e:a fail --run f1 >/dev/null
for i in 1 2 3 4 5 6 7 8 9; do c record e2e:a pass --run "q$i" >/dev/null; done
check "checks: a failure resets the streak" "$(c status e2e:a | cut -f2)" "status=quarantined"
out="$(c record e2e:a pass --run q10)"
check "checks: 10 clean runs restore" "$(printf '%s' "$out" | cut -f2,6)" "status=active	RESTORED"
check "checks: list quarantined empty" "$(c list --quarantined)" ""
check "checks: unknown check is active" "$(c status lint | cut -f2)" "status=active"

# --- zeview-usage.py --------------------------------------------------------

export CLAUDE_CONFIG_DIR="$tmp/claude"
sess=11111111-2222-3333-4444-555555555555
proj="$CLAUDE_CONFIG_DIR/projects/-home-me-app"
mkdir -p "$proj/$sess/subagents" "$CLAUDE_CONFIG_DIR/projects/other"
cat >"$proj/$sess.jsonl" <<'EOF'
{"type":"user","timestamp":"2026-12-09T10:00:00Z","message":{"role":"user","content":"hi"}}
{"type":"assistant","timestamp":"2026-12-09T10:01:00Z","message":{"id":"m1","usage":{"input_tokens":100,"output_tokens":5,"cache_read_input_tokens":1000,"cache_creation_input_tokens":0}}}
{"type":"assistant","timestamp":"2026-12-09T10:01:01Z","message":{"id":"m1","usage":{"input_tokens":100,"output_tokens":50,"cache_read_input_tokens":1000,"cache_creation_input_tokens":0}}}
{"type":"assistant","timestamp":"2026-12-09T10:10:00Z","message":{"id":"m2","usage":{"input_tokens":10,"output_tokens":20,"cache_read_input_tokens":0,"cache_creation_input_tokens":200}}}
not json
EOF
cat >"$proj/$sess/subagents/agent-x.jsonl" <<'EOF'
{"type":"assistant","timestamp":"2026-12-09T10:05:00Z","message":{"id":"s1","usage":{"input_tokens":7,"output_tokens":3}}}
EOF
cat >"$CLAUDE_CONFIG_DIR/projects/other/other-session.jsonl" <<'EOF'
{"type":"assistant","timestamp":"2026-12-09T10:05:00Z","message":{"id":"o1","usage":{"input_tokens":999999,"output_tokens":1}}}
EOF

u() { python3 "$scripts/zeview-usage.py" "$@"; }
j() { python3 -c "import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1]))" "$1"; }
out="$(u --session "$sess")"
check "usage: total dedupes streamed messages" "$(printf '%s' "$out" | j 'd["tokens"]["total"]')" "$((100 + 50 + 1000 + 10 + 20 + 200 + 7 + 3))"
check "usage: output tokens" "$(printf '%s' "$out" | j 'd["tokens"]["output"]')" "73"
check "usage: minutes" "$(printf '%s' "$out" | j 'd["minutes"]')" "10.0"
check "usage: subagent files" "$(printf '%s' "$out" | j 'd["subagent_transcripts"]')" "1"
out="$(u --session "$sess" --since 2026-12-09T10:04:00Z)"
check "usage: since filters" "$(printf '%s' "$out" | j 'd["tokens"]["total"]')" "$((10 + 20 + 200 + 7 + 3))"
out="$(u --session missing)"
check "usage: missing transcript" "$(printf '%s' "$out" | j 'd["available"]')" "False"

# --- zeview-log.sh ----------------------------------------------------------

log="$tmp/logs/d.tsv"
"$scripts/zeview-log.sh" "$log" verify "drove create-note" "touched by diff" "run/x.png" "=pass"
check "log: header" "$(head -1 "$log")" "$(printf 'ts\tphase\tdecision\twhy\tevidence\tresult')"
check "log: formula cell quoted" "$(tail -1 "$log" | cut -f6)" "'=pass"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
