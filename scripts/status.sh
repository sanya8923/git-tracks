#!/usr/bin/env bash
# git-tracks/status.sh — health-check of the branch+worktree-per-track model.
# Exit 0 only when everything is healthy; otherwise print problems and exit 1.
#
# Configuration via environment variables (override the defaults):
#   GIT_TRACKS_ROOT             — main repo checkout. Default: first entry of `git worktree list`
#   GIT_TRACKS_WORKTREE_ROOT    — where track worktrees live.
#                                 Default: <repo-parent>/<repo-name>-tracks
#   GIT_TRACKS_SUBMODULES       — comma-separated `path[:branch]` pairs of
#                                 submodules that must stay on a fixed branch in
#                                 every worktree (e.g. "vendor/shared-lib:main").
#                                 Empty = skip submodule checks.
#   GIT_TRACKS_MEMORY_INDEX     — path to a markdown file with an `## Active
#                                 tracks` section listing live tracks (one
#                                 markdown link per line). Empty = skip the
#                                 MEMORY ↔ reality cross-check.
#   GIT_TRACKS_MAIN_BRANCH      — name of the integration branch (default: main).
set -uo pipefail

# The first entry of `git worktree list` is the main checkout, also when this
# runs from inside a track's worktree.
main_checkout() { git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p'; }
ROOT="${GIT_TRACKS_ROOT:-$(main_checkout)}"
[ -n "$ROOT" ] || { echo "STOP: not inside a git repository"; exit 2; }
MAIN_BRANCH="${GIT_TRACKS_MAIN_BRANCH:-main}"

# Default worktree root: sibling of the repo, named "<repo>-tracks/".
default_tracks_dir() {
  local parent base
  parent="$(dirname "$ROOT")"
  base="$(basename "$ROOT")"
  echo "$parent/${base}-tracks"
}
TRACKS_DIR="${GIT_TRACKS_WORKTREE_ROOT:-$(default_tracks_dir)}"

problems=0
fail() { echo "  ✗ $*"; problems=$((problems+1)); }
ok()   { echo "  ✓ $*"; }

echo "== main checkout =="
cur="$(git -C "$ROOT" branch --show-current)"
if [ "$cur" = "$MAIN_BRANCH" ]; then ok "main checkout on $MAIN_BRANCH"
else fail "main checkout on '$cur', expected $MAIN_BRANCH"; fi

echo "== track worktrees =="
check_worktree() {  # $1 — path, $2 — branch (empty when detached)
  case "$1" in
    "$ROOT") : ;;  # main checkout — checked above
    "$TRACKS_DIR"/*)
      case "$2" in
        track/*) ok "$(basename "$1") on $2" ;;
        *) fail "$(basename "$1") on '$2', expected track/*" ;;
      esac ;;
  esac
}
path=""; br=""
while IFS= read -r line; do
  case "$line" in
    "worktree "*) path="${line#worktree }"; br="" ;;
    "branch refs/heads/"*) br="${line#branch refs/heads/}" ;;
    "") [ -z "$path" ] || check_worktree "$path" "$br"; path="" ;;
  esac
done < <(git -C "$ROOT" worktree list --porcelain; echo)

if [ -n "${GIT_TRACKS_SUBMODULES:-}" ]; then
  echo "== submodules (in every checkout) =="
  IFS=',' read -r -a subs <<< "$GIT_TRACKS_SUBMODULES"
  for entry in "${subs[@]}"; do
    sub_path="${entry%%:*}"
    sub_branch="${entry#*:}"
    [ "$sub_branch" = "$entry" ] && sub_branch="$MAIN_BRANCH"
    for sp in "$ROOT/$sub_path" "$TRACKS_DIR"/*/"$sub_path"; do
      [ -d "$sp" ] || continue
      name="$(echo "$sp" | sed "s#$HOME/##")"
      sb="$(git -C "$sp" branch --show-current 2>/dev/null)"
      if [ -z "$sb" ]; then fail "$name: detached HEAD (expected $sub_branch)"; continue; fi
      [ "$sb" = "$sub_branch" ] && ok "$name on $sub_branch" || fail "$name on '$sb', expected $sub_branch"
      git -C "$sp" fetch origin "$sub_branch:refs/remotes/origin/$sub_branch" -q 2>/dev/null || true
      if git -C "$sp" merge-base --is-ancestor HEAD "origin/$sub_branch" 2>/dev/null; then :
      else fail "$name: HEAD not reachable from origin/$sub_branch (un-synced edits)"; fi
      [ -z "$(git -C "$sp" status --porcelain 2>/dev/null)" ] || fail "$name: uncommitted edits in submodule"
    done
  done
fi

if [ -n "${GIT_TRACKS_MEMORY_INDEX:-}" ]; then
  echo "== memory index ↔ reality (Active tracks) =="
  MEM="$GIT_TRACKS_MEMORY_INDEX"
  if [ ! -f "$MEM" ]; then
    fail "memory index not found: $MEM"
  else
    # parse from "## Active tracks" until the next "## " heading
    while IFS= read -r slug; do
      [ -z "$slug" ] && continue
      has_branch=0
      git -C "$ROOT" show-ref --verify --quiet "refs/heads/track/$slug" && has_branch=1
      git -C "$ROOT" show-ref --verify --quiet "refs/remotes/origin/track/$slug" && has_branch=1
      if git -C "$ROOT" worktree list --porcelain | grep -q "^branch refs/heads/track/$slug$"; then has_wt=1; else has_wt=0; fi
      if [ "$has_branch" = 1 ] && [ "$has_wt" = 1 ]; then ok "$slug: branch + worktree"
      elif [ "$has_branch" = 1 ]; then fail "$slug: branch exists, worktree MISSING — run scripts/rescue.sh $slug"
      else fail "$slug: NO branch track/$slug — memory index drifted (remove the line or restore the track)"; fi
    done < <(awk '/^## Active tracks/{f=1; next} /^## /{f=0} f' "$MEM" | sed -n 's/^- \[\([^]]*\)\](.*/\1/p')
  fi
fi

echo
if [ "$problems" -eq 0 ]; then echo "STATUS: OK (exit 0)"; exit 0
else echo "STATUS: $problems problem(s) (exit 1)"; exit 1; fi
