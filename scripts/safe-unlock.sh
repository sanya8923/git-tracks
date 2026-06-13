#!/usr/bin/env bash
# safe-unlock.sh — safely release a stuck .git/index.lock.
#
# Why: background processes (gitstatusd from your shell prompt, MCP servers,
# parallel agents) sometimes leave behind .git/index.lock, and the next git
# operation fails with `Unable to create '.git/index.lock': File exists`.
# Naively running `rm` on the lock is DANGEROUS: if a LIVE process still holds
# it, deleting causes a race and corrupts the index.
#
# Algorithm:
#   1. retry-backoff 1/2/4/8/16s — most locks clear themselves once the
#      background process finishes its commit.
#   2. lsof/fuser — if a live process holds the lock → STOP (don't touch,
#      print who holds it).
#   3. age ≥ 60s — a fresh lock may have just been created by a live process
#      we couldn't probe → STOP.
#   4. mv to <lock>.stale.<ts> (NOT rm) — reversible; you can restore from
#      <lock>.stale.* if you decide the move was wrong.
#
# Usage:
#   bash scripts/safe-unlock.sh [repo-dir]   # repo-dir defaults to .
# Exit codes: 0 — lock released or wasn't there; 1 — STOP (live holder or
# fresh lock).
set -euo pipefail

repo="${1:-.}"
cd "$repo"

lock="$(git rev-parse --git-path index.lock)"

# 1. retry-backoff: the background process often releases the lock by itself
for s in 1 2 4 8 16; do
  [ ! -e "$lock" ] && { echo "index.lock absent — ok"; exit 0; }
  echo "index.lock present, waiting ${s}s (background process may finish)"
  sleep "$s"
done
[ -e "$lock" ] || { echo "index.lock cleared by itself — ok"; exit 0; }

# 2. is a live process holding it? → don't touch
# Try lsof first (BSD/macOS/most Linux), then fuser (minimal containers),
# then bail with "unknown" — never assume safe to delete.
if command -v lsof >/dev/null 2>&1; then
  if lsof "$lock" >/dev/null 2>&1; then
    echo "STOP: index.lock held by a LIVE process — must not remove:"
    lsof "$lock"
    exit 1
  fi
elif command -v fuser >/dev/null 2>&1; then
  if fuser "$lock" >/dev/null 2>&1; then
    echo "STOP: index.lock held by a LIVE process — must not remove:"
    fuser -v "$lock" 2>&1 || true
    exit 1
  fi
else
  echo "STOP: neither lsof nor fuser available — cannot prove the lock is orphaned."
  echo "      Install one of them, or remove the lock manually after confirming no git process is running."
  exit 1
fi

# 3. lock age (BSD stat -f / GNU stat -c)
mtime="$(stat -f %m "$lock" 2>/dev/null || stat -c %Y "$lock" 2>/dev/null)"
age=$(( $(date +%s) - mtime ))
if [ "$age" -lt 60 ]; then
  echo "STOP: lock too fresh (${age}s) — may belong to a live process we couldn't probe. Wait or check processes."
  exit 1
fi

# 4. stale orphan-lock → mv (not rm), reversible
stale="$lock.stale.$(date +%Y%m%d-%H%M%S)"
mv "$lock" "$stale"
echo "released stale orphan-lock (${age}s) → $stale (mv, not rm — reversible)"
