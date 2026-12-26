#!/usr/bin/env bash
# Checks status.sh and rescue.sh on a throwaway repo whose path has a space.
# Usage: bash tests/scripts.sh
set -uo pipefail

scripts="$(cd "$(dirname "$0")/../scripts" && pwd)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com \
  GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
unset "${!GIT_TRACKS_@}" 2>/dev/null

failed=0
check() {  # $1 — name, $2 — expected exit code, $3 — expected text, rest — command
  local name="$1" want="$2" text="$3" out code; shift 3
  out="$("$@" 2>&1)"; code=$?
  if [ "$code" = "$want" ] && printf '%s' "$out" | grep -qF -- "$text"; then echo "ok   $name"
  else echo "FAIL $name (exit $code, expected $want and \"$text\")"; printf '%s\n' "$out"; failed=1; fi
}

git init -q --bare "$tmp/origin.git"
repo="$tmp/my repo"; wt="$tmp/my repo-tracks/demo"
git init -q "$repo" && cd "$repo" || exit 1
git checkout -q -b main
git commit -q --allow-empty -m init
git remote add origin "$tmp/origin.git"
git push -q -u origin main 2>/dev/null
git worktree add -q "$wt" -b track/demo origin/main
git -C "$wt" push -q -u origin track/demo 2>/dev/null

check "status from the main checkout" 0 "demo on track/demo" bash "$scripts/status.sh"
cd "$wt" || exit 1
check "status from inside the worktree" 0 "main checkout on main" bash "$scripts/status.sh"
check "rescue refuses a live track" 1 "already exists" bash "$scripts/rescue.sh" demo

git switch -q -c other
check "status reports a wrong branch" 1 "expected track/*" bash "$scripts/status.sh"
git switch -q track/demo

cd "$repo" || exit 1
rm -rf "$wt"; git worktree prune
check "rescue restores a lost worktree" 0 "track restored" bash "$scripts/rescue.sh" demo
check "status after rescue" 0 "demo on track/demo" bash "$scripts/status.sh"

cd "$tmp" || exit 1
check "status outside a repo" 2 "not inside a git repository" bash "$scripts/status.sh"
exit "$failed"
