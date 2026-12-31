#!/usr/bin/env bash
# Self-check for the pipeline's bookkeeping: onboarding, the state machine,
# and the gate. The agents are prompts and are not tested here.
set -uo pipefail

FACTORY="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$FACTORY/bin/factory"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
ok()   { echo "  ok  $*"; }

# A repo to onboard: go.mod + Makefile, so init should guess `make`.
R="$TMP/repo"
mkdir -p "$R"
cd "$R"
git init -q -b main
printf 'module example.com/x\n\ngo 1.27\n' > go.mod
printf 'build:\n\ttrue\ntest:\n\ttrue\nlint:\n\ttrue\n' > Makefile
echo x > README.md
git add -A && git commit -q -m init

"$BIN" init > /dev/null 2>&1
[ -f factory/config.json ] || fail "init wrote no config.json"
grep -q 'make test' factory/checks.sh || fail "init did not guess the Makefile checks"
grep -q '^/factory/jobs/$' .gitignore || fail "init did not ignore the job folders"
ok "init onboards a Go repo"

JOB=$("$BIN" new 7 "Add an RSS feed")
[ "$JOB" = "001-add-an-rss-feed" ] || fail "unexpected job id: $JOB"
[ "$("$BIN" new 8 second)" = "002-second" ] || fail "job numbering does not increment"
ok "new numbers and slugs jobs"

# The state machine must refuse a move that would strand a job.
"$BIN" set "$JOB" status=spec > /dev/null || fail "intake -> spec was refused"
"$BIN" set "$JOB" status=done 2> /dev/null && fail "spec -> done was allowed"
"$BIN" set "$JOB" status=build risk=low surfaces=ui,security > /dev/null
python3 -c "
import json,sys
j=json.load(open('factory/jobs/$JOB/job.json'))
assert j['surfaces']==['ui','security'], j['surfaces']
assert j['risk']=='low', j['risk']
" || fail "set did not record risk and surfaces"
ok "the state machine refuses illegal moves"

# A worktree for the gate to run in.
WT="$TMP/wt"
git worktree add -q "$WT" -b "factory/$JOB"
"$BIN" set "$JOB" worktree="$WT" status=gate round=1 > /dev/null

( cd "$WT" && echo "// feature" >> main.go && git add -A && git commit -q -m feat )
"$BIN" gate "$JOB" > /dev/null || fail "gate failed on a passing build"
grep -q '^VERDICT: PASS' "factory/jobs/$JOB/round-1/checks.md" || fail "gate wrote no PASS verdict"
ok "gate passes a green build"

# Editing a protected path is a gate failure, not a review comment.
( cd "$WT" && mkdir -p .github/workflows && echo "on: push" > .github/workflows/evil.yml \
  && git add -A && git commit -q -m ci )
"$BIN" gate "$JOB" > /dev/null && fail "gate allowed an edit to a protected path"
grep -q 'protected paths' "factory/jobs/$JOB/round-1/checks.md" || fail "gate did not name the protected path"
ok "gate blocks edits to protected paths"

# A failing checks.sh must fail the gate and keep the output.
( cd "$WT" && git rm -q -r --cached .github > /dev/null && rm -rf .github && git commit -q -am "drop ci" )
printf '#!/usr/bin/env bash\nset -e\necho "boom: the suite is red"\nexit 1\n' > factory/checks.sh
"$BIN" gate "$JOB" > /dev/null && fail "gate passed a failing checks.sh"
grep -q 'boom: the suite is red' "factory/jobs/$JOB/round-1/checks.md" \
  || fail "gate did not keep the check output"
ok "gate blocks a failing build and keeps the output"

"$BIN" status | grep -q "$JOB" || fail "status does not list the job"
ok "status lists jobs"

# An Astro repo should get npm checks, not make.
N="$TMP/node"; mkdir -p "$N"; cd "$N"; git init -q -b main
printf '{"scripts":{"build":"astro build","validate":"html-validate x"}}\n' > package.json
echo x > README.md; git add -A; git commit -q -m init
"$BIN" init > /dev/null 2>&1
grep -q 'npm run build' factory/checks.sh || fail "init did not guess npm checks"
grep -q 'npm run validate' factory/checks.sh || fail "init missed the validate script"
grep -q 'npm run test' factory/checks.sh && fail "init invented a script that does not exist"
ok "init guesses npm checks from package.json"

# A repo whose default branch is not `main` must still gate correctly.
M="$TMP/master-repo"; mkdir -p "$M"; cd "$M"; git init -q -b master
printf 'build:\n\ttrue\ntest:\n\ttrue\nlint:\n\ttrue\n' > Makefile
printf 'module example.com/m\n\ngo 1.27\n' > go.mod
echo x > README.md; git add -A; git commit -q -m init
"$BIN" init > /dev/null 2>&1
python3 -c "
import json; c=json.load(open('factory/config.json'))
assert c['base']=='master', c['base']
" || fail "init did not detect the master branch"

J2=$("$BIN" new 1 on-master)
W2="$TMP/wt2"
git worktree add -q "$W2" -b "factory/$J2"
"$BIN" set "$J2" status=spec > /dev/null
"$BIN" set "$J2" status=build > /dev/null
"$BIN" set "$J2" worktree="$W2" status=gate round=1 > /dev/null
( cd "$W2" && echo "// x" >> go.mod && git add -A && git commit -q -m c )
"$BIN" gate "$J2" > /dev/null || fail "gate failed against a master-based repo"
ok "gate honours a non-main base branch"

# The board serves the dashboard and the job files, and nothing else.
cd "$R"
PORT=$(python3 -c "import socket;s=socket.socket();s.bind(('127.0.0.1',0));print(s.getsockname()[1]);s.close()")
"$BIN" board --port "$PORT" > /dev/null 2>&1 &
BOARD=$!
trap 'kill $BOARD 2>/dev/null; rm -rf "$TMP"' EXIT
for _ in $(seq 1 200); do
  curl -sf -o /dev/null "http://127.0.0.1:$PORT/api/jobs" 2>/dev/null && break
done
curl -s "http://127.0.0.1:$PORT/" | grep -q '<title>factory</title>' \
  || fail "board did not serve the dashboard"
curl -s "http://127.0.0.1:$PORT/api/jobs" | grep -q "$JOB" \
  || fail "board did not list the job"
curl -s "http://127.0.0.1:$PORT/api/jobs" | grep -q 'VERDICT: FAIL' \
  || fail "board did not send the verdict heads"
ok "board serves the dashboard and the jobs api"

code=$(curl -s -o /dev/null -w '%{http_code}' \
  "http://127.0.0.1:$PORT/api/file?job=$JOB&path=../../../../../../etc/passwd")
[ "$code" = "403" ] || fail "board allowed a path traversal (got $code)"
code=$(curl -s -o /dev/null -w '%{http_code}' \
  "http://127.0.0.1:$PORT/api/file?job=$JOB&path=job.json")
[ "$code" = "404" ] || fail "board served a non-markdown file (got $code)"
ok "board refuses traversal and non-markdown paths"
kill $BOARD 2>/dev/null

echo "all good"
