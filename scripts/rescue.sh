#!/usr/bin/env bash
# git-tracks/rescue.sh <slug> — restore a track's worktree from an existing
# track/<slug> branch on origin.
#
# Use when the worktree folder is gone (deleted, on a different machine, lost
# after `git worktree prune`) but the track/<slug> branch is still alive on
# origin.
#
# Configuration (env vars):
#   GIT_TRACKS_ROOT             — main repo checkout (default: first entry of `git worktree list`)
#   GIT_TRACKS_WORKTREE_ROOT    — where worktrees live (default: <repo>-tracks)
#   GIT_TRACKS_SUBMODULES       — comma-separated `path[:branch]` pairs of
#                                 submodules that must be initialised and pinned
#                                 to a fixed branch. Empty = just `git submodule
#                                 update --init --recursive` and leave whatever
#                                 the gitlink points at.
set -euo pipefail

# The first entry of `git worktree list` is the main checkout, also when this
# runs from inside a track's worktree.
main_checkout() { git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p'; }
ROOT="${GIT_TRACKS_ROOT:-$(main_checkout)}"
[ -n "$ROOT" ] || { echo "STOP: not inside a git repository"; exit 2; }
default_tracks_dir() {
  local parent base
  parent="$(dirname "$ROOT")"
  base="$(basename "$ROOT")"
  echo "$parent/${base}-tracks"
}
TRACKS_DIR="${GIT_TRACKS_WORKTREE_ROOT:-$(default_tracks_dir)}"

slug="${1:-}"
[ -n "$slug" ] || { echo "usage: rescue.sh <slug>"; exit 2; }

wt="$TRACKS_DIR/$slug"
[ ! -e "$wt" ] || { echo "STOP: $wt already exists — nothing to restore (cd there and continue)"; exit 1; }

cd "$ROOT"
echo "== fetch track/$slug =="
git fetch origin "track/$slug:refs/remotes/origin/track/$slug" || { echo "STOP: branch track/$slug not on origin"; exit 1; }

echo "== worktree add =="
# For a remote-only branch we need to create a local branch with upstream,
# otherwise the worktree ends up detached.
if git show-ref --verify --quiet "refs/heads/track/$slug"; then
  git worktree add "$wt" "track/$slug"
else
  git worktree add "$wt" -b "track/$slug" --track "refs/remotes/origin/track/$slug"
fi

cd "$wt"
echo "== submodule init =="
git submodule update --init --recursive

if [ -n "${GIT_TRACKS_SUBMODULES:-}" ]; then
  echo "== pin submodules to fixed branches =="
  IFS=',' read -r -a subs <<< "$GIT_TRACKS_SUBMODULES"
  for entry in "${subs[@]}"; do
    sub_path="${entry%%:*}"
    sub_branch="${entry#*:}"
    [ "$sub_branch" = "$entry" ] && sub_branch="${GIT_TRACKS_MAIN_BRANCH:-main}"
    [ -d "$sub_path" ] || { echo "  skip $sub_path (not present)"; continue; }
    (
      cd "$sub_path"
      git fetch origin "$sub_branch:refs/remotes/origin/$sub_branch"
      git switch "$sub_branch" 2>/dev/null || git switch -c "$sub_branch" --track "origin/$sub_branch"
      git pull --ff-only origin "$sub_branch"
    )
    echo "  ✓ $sub_path on $sub_branch"
  done
fi

echo "OK: track restored at $wt (branch track/$slug)"
