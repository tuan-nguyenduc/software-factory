#!/usr/bin/env bash
# Self-check: scaffold every template and prove the output is real.
#   ./test.sh
set -euo pipefail

FACTORY="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
ok()   { echo "  ok  $*"; }

# Every template scaffolds, and leaves no placeholder behind.
for tpl in "$FACTORY"/templates/*/; do
  tpl=$(basename "$tpl")
  "$FACTORY/new" "$tpl" "demo" "$TMP/$tpl" > /dev/null
  grep -rl '__NAME__\|__OWNER__' "$TMP/$tpl" && fail "$tpl: placeholders left behind"
  [ -d "$TMP/$tpl/.git" ] || fail "$tpl: not a git repo"
  git -C "$TMP/$tpl" log -1 --format=%s | grep -q "scaffold demo" || fail "$tpl: no initial commit"
  ok "$tpl scaffolds clean"
done

# A scaffolded Go CLI compiles, tests and lints its own Makefile tabs.
if command -v go > /dev/null; then
  ( cd "$TMP/go-cli" && make build > /dev/null && make test > /dev/null ) \
    || fail "go-cli: make build/test failed"
  "$TMP/go-cli/bin/demo" -version | grep -q "^demo " || fail "go-cli: -version output wrong"
  ok "go-cli builds, tests and runs"
else
  echo "  skip  go not installed"
fi

# package.json must be parseable JSON.
if command -v node > /dev/null; then
  node -e 'JSON.parse(require("fs").readFileSync(process.argv[1]))' "$TMP/astro-site/package.json" \
    || fail "astro-site: package.json is not valid JSON"
  ok "astro-site package.json parses"
fi

# Workflows must be parseable YAML, templates and reusables alike.
if python3 -c 'import yaml' 2> /dev/null; then
  find "$FACTORY/.github/workflows" "$TMP" -name '*.yml' -print0 \
    | xargs -0 python3 -c '
import sys, yaml
for p in sys.argv[1:]:
    yaml.safe_load(open(p))
' || fail "a workflow is not valid YAML"
  ok "workflows parse as YAML"
else
  echo "  skip  python3 yaml not available"
fi

# Bad input is refused rather than interpreted.
"$FACTORY/new" go-cli "../escape" "$TMP/bad" 2> /dev/null && fail "accepted a path-traversing name"
"$FACTORY/new" nosuch demo "$TMP/bad" 2> /dev/null && fail "accepted an unknown template"
"$FACTORY/new" go-cli demo "$TMP/go-cli" 2> /dev/null && fail "overwrote an existing directory"
ok "bad input refused"

echo "all good"
