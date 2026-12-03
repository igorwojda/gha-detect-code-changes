#!/usr/bin/env bash
#
# Writes `code=true` to $GITHUB_OUTPUT when the change touches a file that
# matches none of the docs patterns, and `code=false` when every changed file
# is docs. When the file list is unknown, it assumes code.
#
# Env: GH_TOKEN, GITHUB_REPOSITORY, GITHUB_OUTPUT, EVENT, PR, BEFORE, AFTER,
#      DOCS_PATTERNS (newline-separated shell `case` globs).
set -euo pipefail

is_docs() {
  local pattern
  while IFS= read -r pattern; do
    pattern="${pattern#"${pattern%%[![:space:]]*}"}"
    pattern="${pattern%"${pattern##*[![:space:]]}"}"
    [ -z "$pattern" ] && continue
    # Unquoted on purpose: the pattern is a glob.
    # shellcheck disable=SC2254
    case "$1" in $pattern) return 0 ;; esac
  done <<< "$DOCS_PATTERNS"
  return 1
}

changed_files() {
  if [ "$EVENT" = pull_request ] || [ "$EVENT" = pull_request_target ]; then
    gh api --paginate "repos/$GITHUB_REPOSITORY/pulls/$PR/files" --jq '.[].filename'
  elif [ "$EVENT" = push ] && [[ ! "$BEFORE" =~ ^0+$ ]]; then
    local files
    files=$(gh api "repos/$GITHUB_REPOSITORY/compare/$BEFORE...$AFTER" --jq '.files[].filename')
    # The compare API lists at most 300 files: past that, the list is unknown.
    if [ "$(grep -c . <<< "$files")" -lt 300 ]; then
      echo "$files"
    fi
  fi
  # Manual run or new branch: the list is unknown.
}

if ! files=$(changed_files); then
  echo "::warning::Could not list the changed files, assuming code changed."
  files=""
fi

code=true
if [ -n "$files" ]; then
  code=false
  while IFS= read -r f; do
    if ! is_docs "$f"; then
      code=true
      echo "Code change: $f"
      break
    fi
  done <<< "$files"
else
  echo "Changed files unknown, assuming code changed."
fi

[ "$code" = false ] && echo "Docs-only change."
echo "code=$code" >> "$GITHUB_OUTPUT"
