#!/usr/bin/env bash
#
# Writes `code=true` to $GITHUB_OUTPUT when the change touches a file that
# matches a code pattern or no docs pattern, and `code=false` when every
# changed file is docs. When the file list is unknown, it assumes code.
#
# Env: GH_TOKEN, GITHUB_REPOSITORY, GITHUB_OUTPUT, EVENT, PR, BEFORE, AFTER,
#      DOCS_PATTERNS, CODE_PATTERNS (shell `case` globs separated by spaces
#      or newlines; code wins over docs).
set -euo pipefail

# Globs stay literal in loops (`set -f`) and match ignoring case.
set -f
shopt -s nocasematch

# Usage: matches FILE PATTERNS. True when FILE matches any of the globs in
# PATTERNS, separated by spaces or newlines.
matches() {
  local pattern
  # Unquoted on purpose: split the list into globs.
  # shellcheck disable=SC2086
  for pattern in $2; do
    # Unquoted on purpose: the pattern is a glob.
    # shellcheck disable=SC2254
    case "$1" in $pattern) return 0 ;; esac
  done
  return 1
}

is_docs() {
  ! matches "$1" "${CODE_PATTERNS:-}" && matches "$1" "$DOCS_PATTERNS"
}

changed_files() {
  local files limit
  # One line per file: its name and, for a rename, a tab and the old name.
  local names='[.filename, (.previous_filename // empty)] | @tsv'
  if [ "$EVENT" = pull_request ] || [ "$EVENT" = pull_request_target ]; then
    limit=3000
    files=$(gh api --paginate "repos/$GITHUB_REPOSITORY/pulls/$PR/files" --jq ".[] | $names") || return 1
  elif [ "$EVENT" = push ] && [[ ! "$BEFORE" =~ ^0+$ ]]; then
    limit=300
    files=$(gh api "repos/$GITHUB_REPOSITORY/compare/$BEFORE...$AFTER" --jq ".files[] | $names") || return 1
  else
    # Manual run or new branch: the list is unknown.
    return 0
  fi
  # The API lists at most $limit files: from there on, the list is unknown.
  if [ "$(grep -c . <<< "$files")" -lt "$limit" ]; then
    tr '\t' '\n' <<< "$files"
  fi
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
