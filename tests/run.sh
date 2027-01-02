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

# --- zeview-docs.sh ---------------------------------------------------------

docs="$scripts/zeview-docs.sh"
cd "$tmp/team"
out="$("$docs")"
check "docs: none found still exits 0" "$(printf '%s\n' "$out" | grep -c '=missing$')" "3"
check "docs: one warning per missing doc" "$(printf '%s\n' "$out" | grep -c '^warning: docs/')" "3"
mkdir docs
echo "base rule" >docs/PRODUCT.md
printf ' \n' >docs/DESIGN.md
out="$("$docs")"
check "docs: working tree" "$(val "$out" product)" "$tmp/team/docs/PRODUCT.md"
check "docs: blank file is missing" "$(val "$out" design)" "missing"
check "docs: warns only about the missing" "$(printf '%s\n' "$out" | grep -c '^warning: ')" "2"
check "docs: uncommitted doc isn't on the ref" "$(val "$("$docs" --ref main)" product)" "missing"
git add docs/PRODUCT.md && git commit -q -m "add product doc"
git checkout -q -b loosen
echo "looser rule" >docs/PRODUCT.md && git commit -q -am "loosen"
out="$(cd docs && "$docs" --ref main --out "$tmp/principles")"
check "docs: --out prints the copy" "$(val "$out" product)" "$tmp/principles/PRODUCT.md"
check "docs: --ref reads the base, not the PR" "$(cat "$tmp/principles/PRODUCT.md")" "base rule"
check "docs: missing doc isn't copied" "$(ls "$tmp/principles")" "PRODUCT.md"
set +e
"$docs" --ref nope >/dev/null 2>&1
check "docs: unknown ref is an error" "$?" "2"
"$docs" --out >/dev/null 2>&1
check "docs: bad usage" "$?" "1"
set -e
mkdir -p "$tmp/local/.zeview/docs" && echo "private rule" >"$tmp/local/.zeview/docs/SECURITY.md"
out="$(cd "$tmp/local-wt" && "$docs" --ref HEAD)"
check "docs: local storage found from a worktree" "$(val "$out" security)" "$tmp/local/.zeview/docs/SECURITY.md"
cd "$tmp/app"
mkdir -p "$ZEVIEW_HOME/projects/acme__app/docs" && echo "home rule" >"$ZEVIEW_HOME/projects/acme__app/docs/DESIGN.md"
check "docs: home storage" "$(val "$("$docs")" design)" "$ZEVIEW_HOME/projects/acme__app/docs/DESIGN.md"

check "docs: says a doc is private" "$(val "$("$docs")" design_from)" "private"
mkdir docs && echo "repo rule" >docs/DESIGN.md && echo "report bugs to x" >docs/SECURITY.md
check "docs: private doc wins over the repo's" "$(val "$("$docs")" design)" "$ZEVIEW_HOME/projects/acme__app/docs/DESIGN.md"
check "docs: falls back to the repo's" "$(val "$("$docs")" security_from)" "repo"
rm -r docs
cd "$tmp/team"
git checkout -q main
rm -f docs/DESIGN.md
echo "root rule" >SECURITY.md && ln -s ../SECURITY.md docs/SECURITY.md && ln -s ../../gone.md docs/DESIGN.md
git add . && git commit -q -m "link docs"
out="$("$docs" --ref main --out "$tmp/linked")"
check "docs: --ref follows a symlink" "$(cat "$tmp/linked/SECURITY.md")" "root rule"
check "docs: --ref dangling symlink is missing" "$(val "$out" design)" "missing"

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
for i in $(seq 1 20); do c record "par:$i" pass --run r >/dev/null & done; wait
check "checks: parallel records all kept" "$(c list | grep -c '^par:')" "20"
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
check "usage: new tokens dedupe streamed messages" "$(printf '%s' "$out" | j 'd["new_tokens"]')" "$((100 + 50 + 10 + 20 + 200 + 7 + 3))"
check "usage: cache reads apart" "$(printf '%s' "$out" | j 'd["cache_read"]')" "1000"
check "usage: output tokens" "$(printf '%s' "$out" | j 'd["tokens"]["output"]')" "73"
check "usage: subagent files" "$(printf '%s' "$out" | j 'd["subagent_transcripts"]')" "1"
out="$(u --session "$sess" --since 2026-12-09T10:04:00Z)"
check "usage: since filters" "$(printf '%s' "$out" | j 'd["new_tokens"]')" "$((10 + 20 + 200 + 7 + 3))"
out="$(u --session "$sess" --since 2026-12-09T10:04:00Z --until 2026-12-09T10:06:00Z)"
check "usage: until filters" "$(printf '%s' "$out" | j 'd["new_tokens"]')" "10"
out="$(CLAUDE_CONFIG_DIR=/nonexistent u --session "$sess" --config-dir "$CLAUDE_CONFIG_DIR")"
check "usage: explicit config dir" "$(printf '%s' "$out" | j 'd["cache_read"]')" "1000"
out="$(u --session missing)"
check "usage: missing transcript" "$(printf '%s' "$out" | j 'd["available"]')" "False"

# --- zeview-log.sh ----------------------------------------------------------

log="$tmp/logs/d.tsv"
"$scripts/zeview-log.sh" "$log" verify "drove create-note" "touched by diff" "run/x.png" "=pass"
check "log: header" "$(head -1 "$log")" "$(printf 'ts\tphase\tdecision\twhy\tevidence\tresult')"
check "log: formula cell quoted" "$(tail -1 "$log" | cut -f6)" "'=pass"

# --- zeview-upload.sh -------------------------------------------------------

git init -q --bare "$tmp/remote.git"
new_repo "$tmp/up"
cd "$tmp/up"
git remote set-url origin "$tmp/remote.git"
echo "work in progress" >wip.txt
printf 'png1' >"$tmp/shot.png"
printf 'png2' >"$tmp/other.png"
before="$(git status --porcelain; git rev-parse HEAD)"
out="$("$scripts/zeview-upload.sh" --dest pr-7/review-1 --repo acme/up --allow-public "$tmp/shot.png")"
sha1="$(git --git-dir="$tmp/remote.git" rev-parse zeview-evidence)"
check "upload: url pinned to commit" "$(printf '%s' "$out" | cut -f2)" "https://github.com/acme/up/raw/$sha1/pr-7/review-1/shot.png"
check "upload: file content on branch" "$(git --git-dir="$tmp/remote.git" show zeview-evidence:pr-7/review-1/shot.png)" "png1"
check "upload: working tree untouched" "$(git status --porcelain; git rev-parse HEAD)" "$before"
"$scripts/zeview-upload.sh" --dest pr-7/review-2 --repo acme/up --allow-public "$tmp/other.png" >/dev/null
check "upload: second upload keeps first" "$(git --git-dir="$tmp/remote.git" show zeview-evidence:pr-7/review-1/shot.png)" "png1"
check "upload: branch is orphan" "$(git --git-dir="$tmp/remote.git" rev-list --count zeview-evidence)" "2"
set +e
"$scripts/zeview-upload.sh" --dest ../x --repo acme/up --allow-public "$tmp/shot.png" 2>/dev/null
check "upload: rejects .. in dest" "$?" "1"
set -e
printf 'png3' >"$tmp/Screen Shot #1.png"
out="$("$scripts/zeview-upload.sh" --dest pr-7/r3 --repo acme/up --allow-public "$tmp/Screen Shot #1.png")"
check "upload: url is encoded" "$(printf '%s' "$out" | cut -f2 | sed 's#.*/r3/##')" "Screen%20Shot%20%231.png"
cp "$tmp/shot.png" "$tmp/assistant-viewer-download.png"
out="$("$scripts/zeview-upload.sh" --dest pr-7/review-20261231-023533-dd74114/boards --repo acme/up --allow-public "$tmp/assistant-viewer-download.png" "$tmp/shot.png" | cut -f2)"
short="$(printf '%s\n' "$out" | sed -n 1p)"
check "upload: a long URL gets a short name" "$(printf '%s' "$short" | sed -E 's#raw/[0-9a-f]{40}/pr-7/[0-9a-f]{16}\.png$#OK#')" "https://github.com/acme/up/OK"
check "upload: the short name holds the file" "$(git --git-dir="$tmp/remote.git" show "zeview-evidence:pr-7/${short##*/}")" "png1"
check "upload: a URL within the limit keeps its name" "$(printf '%s\n' "$out" | sed -n 2p | sed 's#.*/##')" "shot.png"
mkdir -p "$tmp/before" "$tmp/after"; printf b >"$tmp/before/list.png"; printf a >"$tmp/after/list.png"
set +e
"$scripts/zeview-upload.sh" --dest pr-7/r4 --repo acme/up --allow-public "$tmp/before/list.png" "$tmp/after/list.png" 2>/dev/null
check "upload: rejects duplicate names" "$?" "1"
git remote set-url origin https://gitlab.example.com/team/up.git
"$scripts/zeview-upload.sh" --dest pr-7/r5 --allow-public "$tmp/shot.png" 2>/dev/null
check "upload: rejects non-GitHub remote" "$?" "1"
set -e
git remote set-url origin "$tmp/remote.git"
rm wip.txt

# --- zeview-app.py ----------------------------------------------------------

app="$tmp/appsrv"
mkdir -p "$app"
cat >"$app/serve.py" <<'PY'
import http.server, os, socketserver
class H(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers()
        self.wfile.write(os.environ["ZEVIEW_DATA_DIR"].encode())
    def log_message(self, *a): pass
socketserver.TCPServer(("127.0.0.1", int(os.environ["PORT"])), H).serve_forever()
PY
a1="$(python3 "$scripts/zeview-app.py" start --run-dir "$tmp/r1" --base-port 38100 --health "http://127.0.0.1:{port}/" -- python3 "$app/serve.py")"
a2="$(python3 "$scripts/zeview-app.py" start --run-dir "$tmp/r2" --base-port 38100 --data-dir "$tmp/work/r2" -- python3 "$app/serve.py")"
p1="$(val "$a1" port)"; p2="$(val "$a2" port)"
check "app: port at or above base" "$([ "$p1" -ge 38100 ] && echo yes)" "yes"
check "app: two runs get different ports" "$([ "$p1" != "$p2" ] && echo yes)" "yes"
check "app: first instance answers" "$(python3 -c "import urllib.request,sys; print(urllib.request.urlopen(sys.argv[1]).status)" "http://127.0.0.1:$p1/")" "200"
check "app: own data dir" "$(python3 -c "import urllib.request,sys; print(urllib.request.urlopen(sys.argv[1]).read().decode())" "http://127.0.0.1:$p2/")" "$tmp/work/r2"
set +e
python3 "$scripts/zeview-app.py" start --run-dir "$tmp/r1" -- python3 "$app/serve.py" 2>/dev/null
check "app: refuses a second start in one run" "$?" "1"
set -e
python3 "$scripts/zeview-app.py" stop --run-dir "$tmp/r1" >/dev/null
check "app: stop" "$(val "$(python3 "$scripts/zeview-app.py" status --run-dir "$tmp/r1")" running)" "no"
check "app: other run still up" "$(val "$(python3 "$scripts/zeview-app.py" status --run-dir "$tmp/r2")" running)" "yes"
python3 "$scripts/zeview-app.py" stop --run-dir "$tmp/r2" >/dev/null

# Two starts at once still get different ports.
python3 "$scripts/zeview-app.py" start --run-dir "$tmp/r3" --base-port 38200 -- python3 "$app/serve.py" >"$tmp/r3.out" &
python3 "$scripts/zeview-app.py" start --run-dir "$tmp/r4" --base-port 38200 -- python3 "$app/serve.py" >"$tmp/r4.out" &
wait
check "app: parallel starts get different ports" "$([ "$(val "$(cat "$tmp/r3.out")" port)" != "$(val "$(cat "$tmp/r4.out")" port)" ] && echo yes)" "yes"
python3 "$scripts/zeview-app.py" stop --run-dir "$tmp/r3" >/dev/null
python3 "$scripts/zeview-app.py" stop --run-dir "$tmp/r4" >/dev/null

# A wrapper that exits early doesn't leave its children running.
set +e
python3 "$scripts/zeview-app.py" start --run-dir "$tmp/r5" --timeout 10 -- sh -c 'sleep 300 & echo $! >"$0/child.pid"; exit 1' "$tmp" 2>/dev/null
check "app: early exit reported" "$?" "1"
sleep 0.5
kill -0 "$(cat "$tmp/child.pid")" 2>/dev/null
check "app: early exit stops children" "$?" "1"
set -e

# --- zeview-gate.py ---------------------------------------------------------

sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
# gate BODY: judge a PR whose latest commit is $sha; prints the exit code, then the output.
gate() {
	local rc=0 out
	out="$(python3 -c 'import json,sys; print(json.dumps({"head":{"sha":sys.argv[1]},"body":sys.argv[2] or None}))' "$sha" "$1" |
		GITHUB_ACTIONS="${2:-}" python3 "$scripts/zeview-gate.py" --pr-json -)" || rc=$?
	printf '%s %s' "$rc" "$out"
}
# pack HEAD CRITICAL [OUTCOME] [QUOTED TEXT]
pack() {
	printf 'Intro\n<!-- zeview:evidence:start -->\n%s\n<!-- zeview:data\n{"schema":1,"head":"%s","verify_outcome":"%s",\n "review_findings":{"critical":%s,"warning":2,"nit":0}}\n-->\n<!-- zeview:evidence:end -->\n' \
		"${4:-}" "$1" "${3:-pass}" "$2"
}
has() { case "$1" in *"$2"*) echo yes ;; *) echo "no: $1" ;; esac; }
old=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb

check "gate: clean review passes" "$(gate "$(pack $sha 0)")" "0 clean: the review of aaaaaaa has no criticals"
check "gate: CRLF body passes" "$(gate "$(pack $sha 0 | sed 's/$/\r/')" | cut -c1)" "0"
check "gate: short SHA passes" "$(gate "$(pack aaaaaaa 0)" | cut -c1)" "0"
check "gate: too-short SHA fails" "$(gate "$(pack aaa 0)" | cut -c1)" "1"
check "gate: critical fails" "$(has "$(gate "$(pack $sha 1)")" "1 error: the review of aaaaaaa found 1 critical finding.")" "yes"
check "gate: older commit fails" "$(has "$(gate "$(pack $old 0)")" "1 error: the posted review is for bbbbbbb, but the latest commit is aaaaaaa")" "yes"
check "gate: empty body fails" "$(has "$(gate "")" "1 error: no evidence pack")" "yes"
check "gate: cut-off pack fails" "$(gate "$(pack $sha 0 | sed '/evidence:end/d')" | cut -c1)" "1"
check "gate: null criticals fail" "$(gate "$(pack $sha null)" | cut -c1)" "1"
check "gate: bad JSON fails" "$(gate "$(pack $sha '')" | cut -c1)" "1"
check "gate: verify fail without criticals warns" "$(has "$(gate "$(pack $sha 0 fail)")" "0 warning: the review has no criticals, but its verify outcome is 'fail'")" "yes"
check "gate: a quoted clean pack can't hide a critical" "$(gate "$(pack $sha 2 pass "$(pack $sha 0)")" | cut -c1)" "1"
check "gate: annotates on GitHub Actions" "$(has "$(gate "$(pack $sha 3)" true)" "1 ::error title=Zeview gate::the review of aaaaaaa found 3 critical findings")" "yes"
mkdir -p "$tmp/bin"
printf '#!/bin/sh\n[ "$*" = "api repos/acme/app/pulls/7" ] && cat "%s/pr.json"\n' "$tmp" >"$tmp/bin/gh"
chmod +x "$tmp/bin/gh"
python3 -c 'import json,sys; print(json.dumps({"head":{"sha":sys.argv[1]},"body":sys.argv[2]}))' "$sha" "$(pack $sha 0)" >"$tmp/pr.json"
check "gate: reads the PR through gh" "$(PATH="$tmp/bin:$PATH" GITHUB_REPOSITORY=acme/app python3 "$scripts/zeview-gate.py" 7 | cut -d: -f1)" "clean"
set +e
PATH="$tmp/bin:$PATH" python3 "$scripts/zeview-gate.py" 8 --repo acme/app >/dev/null 2>&1
check "gate: unreadable PR is an error" "$?" "2"
set -e

# --status posts the result; the fake gh logs its arguments, and refuses when told to.
cat >"$tmp/bin/gh" <<'SH'
#!/bin/sh
[ "$*" = "api repos/acme/app/pulls/7" ] && { cat "$GH_PR"; exit 0; }
echo "$*" >>"$GH_LOG"
[ -z "${GH_REFUSE:-}" ] || { echo "Resource not accessible by integration" >&2; exit 1; }
SH
export GH_PR="$tmp/pr.json" GH_LOG="$tmp/gh.log"
# status CRITICALS [GH_REFUSE]: prints the exit code, then the output; gh's arguments go to $GH_LOG.
status() {
	local rc=0 out
	: >"$GH_LOG"
	python3 -c 'import json,sys; print(json.dumps({"head":{"sha":sys.argv[1]},"body":sys.argv[2]}))' "$sha" "$(pack $sha "$1")" >"$GH_PR"
	out="$(PATH="$tmp/bin:$PATH" GH_REFUSE="${2:-}" GITHUB_ACTIONS= GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=acme/app GITHUB_RUN_ID=5 \
		python3 "$scripts/zeview-gate.py" 7 --status)" || rc=$?
	printf '%s %s' "$rc" "$out"
}
check "gate: --status posts a failure" "$(status 1 | cut -c1) $(cat "$GH_LOG")" "1 api -X POST repos/acme/app/statuses/$sha --silent -f state=failure -f context=Zeview review -f description=the review of aaaaaaa found 1 critical finding -f target_url=https://github.com/acme/app/actions/runs/5"
check "gate: --status posts a success" "$(status 0 | cut -c1) $(grep -c state=success "$GH_LOG")" "0 1"
out="$(status 0 1)"
check "gate: a refused status keeps the exit code" "$(has "$out" "0 clean")" "yes"
check "gate: a refused status warns" "$(has "$out" "needs \`statuses: write\`): Resource not accessible")" "yes"

# --- zeview-recheck.py ------------------------------------------------------

new_repo "$tmp/rc"
cd "$tmp/rc"
seq 1 100 >app.txt
git add . && git commit -qm base
git update-ref refs/remotes/origin/main HEAD
git checkout -qb feature
seq 1 200 >feature.txt
git add . && git commit -qm feature
r1="$(git rev-parse HEAD)"
echo fix >>feature.txt && git commit -qam fix
r2="$(git rev-parse HEAD)"
# rpack HEAD FULL [EDIT: python that changes the data dict d]
rpack() {
	python3 - "$1" "$2" "${3:-}" <<'PY'
import json, sys
d = {"schema": 1, "head": sys.argv[1], "base": "main", "full_review_head": sys.argv[2], "rechecks": 0,
     "verify_outcome": "fail", "review_findings": {"critical": 1, "warning": 0, "nit": 0},
     "findings": [{"n": 1, "severity": "critical", "title": "Save fails", "where": "feature.txt:1", "status": "open"},
                  {"n": 2, "severity": "nit", "title": "Name", "where": "feature.txt:2", "status": "fixed"}],
     "not_passed": ["e2e:save"]}
exec(sys.argv[3])
print("Intro\n<!-- zeview:evidence:start -->\nFinding text\n<!-- zeview:data\n" + json.dumps(d) + "\n-->\n<!-- zeview:evidence:end -->\nOutro")
PY
}
# recheck BODY HEAD [ARGS...]: judge the next review of a PR.
recheck() {
	local body="$1" head="$2"
	shift 2
	rm -rf "$tmp/rcout"
	python3 -c 'import json,sys; print(json.dumps({"head":{"sha":"x"},"body":sys.argv[1] or None}))' "$body" |
		"$scripts/zeview-recheck.py" --pr-json - --head "$head" --base main --out "$tmp/rcout" "$@"
}
reason() { val "$(recheck "$@")" reason; }

out="$(recheck "$(rpack $r1 $r1)" $r2)"
check "recheck: small fix gets a re-check" "$(val "$out" mode) $(val "$out" previous_head) $(val "$out" rechecks) $(val "$out" changed_lines)" "recheck $r1 1 1"
check "recheck: writes the changes since" "$(grep -c '^+fix$' "$tmp/rcout/since.patch")" "1"
check "recheck: writes the last pack only" "$(sed -n '1p;2p;$p' "$tmp/rcout/previous-pack.md" | tr '\n' ' ')" "<!-- zeview:evidence:start --> Finding text <!-- zeview:evidence:end --> "
check "recheck: writes the findings" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["findings"][0]["title"])' "$tmp/rcout/previous-data.json")" "Save fails"
check "recheck: no pack" "$(has "$(reason "" $r2)" "no evidence pack")" "yes"
check "recheck: older pack without findings" "$(reason "$(pack $r1 0)" $r2)" "the last pack has no findings list"
check "recheck: findings don't match the counts" "$(reason "$(rpack $r1 $r1 'd["review_findings"]["critical"] = 0')" $r2)" "the last pack's findings list doesn't match its counts"
check "recheck: blocked verify" "$(reason "$(rpack $r1 $r1 'd["verify_outcome"] = "blocked"')" $r2)" "the last review could not run verify to the end"
check "recheck: other base branch" "$(reason "$(rpack $r1 $r1 'd["base"] = "dev"')" $r2)" "the PR's base branch changed since the last review"
check "recheck: no new commits" "$(reason "$(rpack $r2 $r1)" $r2)" "no new commits since the last review"
check "recheck: a SHA that is really an option" "$(reason "$(rpack --output=x $r1)" $r2)" "the last pack does not say which commits it reviewed"
git checkout -q -b rewritten $r1~1
seq 1 200 >feature.txt && git add . && git commit -qm "feature again"
check "recheck: rewritten history" "$(reason "$(rpack $r1 $r1)" "$(git rev-parse HEAD)")" "the branch's history was rewritten since the last review"
git checkout -q feature
seq 1 60 >>feature.txt && git commit -qam "more"
r3="$(git rev-parse HEAD)"
check "recheck: second re-check counts up" "$(val "$(recheck "$(rpack $r2 $r1 'd["rechecks"] = 1')" $r3)" rechecks)" "2"
check "recheck: size counts from the full review" "$(reason "$(rpack $r2 $r1)" $r3 --max-lines 60)" "61 lines changed since the last full review (limit 60)"
seq 1 300 >>feature.txt && git commit -qam "a lot more"
check "recheck: over half of the PR" "$(has "$(reason "$(rpack $r1 $r1)" "$(git rev-parse HEAD)")" "over half of the PR's 561")" "yes"
git checkout -q -b merged $r2
git checkout -q -b side $r1~1 && echo side >side.txt && git add . && git commit -qm side
git checkout -q merged && git merge -q --no-edit side
check "recheck: merged branch" "$(reason "$(rpack $r1 $r1)" "$(git rev-parse HEAD)")" "another branch was merged in since the last full review"
set +e
echo '[]' | "$scripts/zeview-recheck.py" --pr-json - --head $r2 --base main --out "$tmp/rcout" 2>/dev/null
check "recheck: unreadable PR is an error" "$?" "2"
set -e

# --- zeview-safe-names.py ---------------------------------------------------

ev="$tmp/evidence"
mkdir -p "$ev/r1/feature:a"
echo 1 >"$ev/r1/test:pack.log"
echo 2 >"$ev/r1/test-pack.log"
echo 3 >"$ev/r1/feature:a/list?.png"
echo '{"features":[{"id":"feature:a","evidence":["feature:a/list?.png"]}],"checks":[{"id":"test:pack.log","evidence":["test:pack.log"]}]}' >"$ev/r1/run.json"
out="$("$scripts/zeview-safe-names.py" "$ev")"
check "safe-names: renames without overwriting" "$(cat "$ev/r1/test-pack.log" "$ev/r1/test-pack-2.log" "$ev/r1/feature-a/list-.png" | tr '\n' ' ')" "2 1 3 "
check "safe-names: prints the renames" "$(printf '%s\n' "$out" | tail -1)" "$(printf 'r1/test:pack.log\tr1/test-pack-2.log')"
check "safe-names: updates evidence paths, keeps ids" "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); f=d["features"][0]; c=d["checks"][0]; print(f["id"], *f["evidence"], c["id"], *c["evidence"])' "$ev/r1/run.json")" "feature:a feature-a/list-.png test:pack.log test-pack-2.log"
check "safe-names: a second run changes nothing" "$("$scripts/zeview-safe-names.py" "$ev")" ""

# --- locate: work_dir -------------------------------------------------------

cd "$tmp/app"
check "locate: work_dir has no dot segment" "$(val "$("$scripts/zeview-locate.sh")" work_dir | grep -c '/\.')" "0"
set +e
ZEVIEW_WORK="$tmp/.hidden" "$scripts/zeview-locate.sh" >/dev/null 2>&1
check "locate: refuses dot work_dir" "$?" "3"
set -e

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
