#!/usr/bin/env bash
# Prints `true` when the commits from <base> to <head> touch what a check on a
# Mac could tell, `false` when they touch only what it never reads. CI asks
# this before it takes a Mac.
#
#   app-affected.sh <base> <head>
#
# The files that do not count are listed, not those that do, so a new kind of
# file is checked until it is known not to matter. Without a <base> to compare
# with, as after a forced push, the answer is `true`.
set -euo pipefail

base="${1?usage: app-affected.sh <base> <head>}"
head="${2:?usage: app-affected.sh <base> <head>}"

if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  echo true
  exit 0
fi

# Without --no-renames a file moved out of the app shows under its new name
# alone.
git diff --name-only --no-renames "$base" "$head" | {
  affected=false
  while IFS= read -r file; do
    case "$file" in
    docs/* | *.md | LICENSE | flake.nix | flake.lock | .envrc.sample | .gitattributes | .gitignore) ;;
    *) affected=true ;;
    esac
  done
  echo "$affected"
}
