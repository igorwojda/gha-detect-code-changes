#!/usr/bin/env bash
#
# Runs detect-code-changes.sh against a fake `gh` that serves API responses
# from a file. Needs bash and jq. Usage: tests/detect-code-changes-test.sh
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The fake `gh api` applies --jq to each page (one JSON document per line of
# $PAGES), like the real one, and then exits with $GH_EXIT.
mkdir "$tmp/bin"
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
paginate=false url='' filter=.
shift # api
while [ $# -gt 0 ]; do
  case "$1" in
    --paginate) paginate=true ;;
    --jq) filter=$2; shift ;;
    *) url=$1 ;;
  esac
  shift
done
case "$url $paginate" in
  "repos/o/r/pulls/7/files true" | "repos/o/r/compare/aaa...bbb false") ;;
  *) echo "Unexpected request: $url (paginate: $paginate)" >&2; exit 1 ;;
esac
jq -r "$filter" "$PAGES"
exit "${GH_EXIT:-0}"
GH
chmod +x "$tmp/bin/gh"

# The patterns from action.yml: the default block of an input.
default_patterns() {
  awk -v key="  $1:" '
    $0 == key { found = 1; next }
    found && /^    default: \|/ { list = 1; next }
    list && !/^      / { exit }
    list { print }
  ' "$root/action.yml"
}
DOCS_PATTERNS=$(default_patterns docs-patterns)
CODE_PATTERNS=$(default_patterns code-patterns)
[ -n "$DOCS_PATTERNS" ] && [ -n "$CODE_PATTERNS" ]
export DOCS_PATTERNS CODE_PATTERNS

failed=0

# Usage: check NAME EVENT EXPECTED PAGE... Each PAGE is a JSON array of files.
check() {
  local name=$1 event=$2 expected=$3 actual
  shift 3
  if [ "$event" = push ]; then
    printf '%s\n' "$@" | jq -c '{files: .}' > "$tmp/pages"
  else
    printf '%s\n' "$@" > "$tmp/pages"
  fi
  : > "$tmp/output"
  PATH="$tmp/bin:$PATH" PAGES="$tmp/pages" GITHUB_OUTPUT="$tmp/output" \
    GITHUB_REPOSITORY=o/r EVENT=$event PR=7 BEFORE=${BEFORE:-aaa} AFTER=bbb \
    "$root/detect-code-changes.sh" > "$tmp/log" 2>&1 || true
  actual=$(cat "$tmp/output")
  if [ "$actual" = "code=$expected" ]; then
    echo "ok   $event: $name"
  else
    echo "FAIL $event: $name (expected code=$expected, got '$actual')"
    sed 's/^/     /' "$tmp/log"
    failed=1
  fi
}

file() { printf '[{"filename":"%s","status":"modified"}]' "$1"; }
renamed() { printf '[{"filename":"%s","previous_filename":"%s","status":"renamed"}]' "$2" "$1"; }
# Usage: many COUNT. That many docs files, all renamed from other docs files.
many() {
  jq -nc --argjson n "$1" \
    '[range($n) | {filename: "docs/\(.).md", previous_filename: "old/\(.).md", status: "renamed"}]'
}

for event in pull_request pull_request_target push; do
  limit=3000
  [ "$event" = push ] && limit=300
  check "code file renamed to docs" "$event" true "$(renamed src/a.py docs/a.md)"
  check "docs file renamed to code" "$event" true "$(renamed docs/a.md src/a.py)"
  check "docs file renamed to docs" "$event" false "$(renamed docs/a.md docs/b.md)"
  check "docs file edited" "$event" false "$(file docs/a.md)"
  check "code file edited" "$event" true "$(file src/a.py)"
  check "docs file with spaces renamed" "$event" false "$(renamed 'docs/a b.md' 'docs/c d.md')"
  check "renamed docs, one below the limit" "$event" false "$(many $((limit - 1)))"
  check "renamed docs, at the limit" "$event" true "$(many "$limit")"
  check "renamed docs, over the limit" "$event" true "$(many $((limit + 1)))"
  check "no files" "$event" true '[]'
  GH_EXIT=1 check "API error after some docs files" "$event" true "$(file docs/a.md)"
done
check "code renamed to docs on page 2" pull_request true "$(file docs/a.md)" "$(renamed src/b.py docs/b.md)"
check "limit reached over several pages" pull_request true "$(many 1500)" "$(many 1500)"
BEFORE=0000000 check "new branch" push true "$(file docs/a.md)"
check "manual run" workflow_dispatch true "$(file docs/a.md)"

exit "$failed"
