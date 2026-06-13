# git-tracks core — single source of truth for the rules

> This is the **only** SSOT for the branch+worktree-per-track model.
> Skills, agents, scripts and project docs LINK here instead of duplicating
> the rules. Lifecycle procedure lives in [`lifecycle.md`](lifecycle.md) — it
> EXPANDS this file, never duplicates.

## The two modes

- **Light mode (default).** Small change → work directly in the main checkout
  on the integration branch (`main` by default) → `commit` + `push`. **Do not
  open a track.** This is normal for quick, short edits.
- **Heavy mode (track).** Only for **large, isolated, multi-session** work
  (a big refactor, building a new module, restructuring a subsystem). Uses a
  dedicated branch `track/<slug>` plus a dedicated worktree at
  `<worktree_root>/<slug>/`.

Default `<worktree_root>` is a sibling of the repo named `<repo>-tracks/`,
overridable via `worktree_root` in `.git-tracks.yaml` or
`$GIT_TRACKS_WORKTREE_ROOT`.

## Rules when a track is active

1. Write files **in the track's worktree**, not in the main checkout.
2. Track commits go to the `track/<slug>` branch. **Merging into the
   integration branch is the job of `track-finish` only** — not on every
   handoff.
3. If your repo uses submodules pinned to a fixed branch, declare them in
   `.git-tracks.yaml` (see [`config-schema.md`](config-schema.md)). The
   skills then guarantee the submodule stays on that branch in every
   worktree.
4. Status files of the track (`README.md` / `journal.md` / `backlog.md` /
   `handoffs/`) live in `<work_dir>/<slug>/` — by default `work/<slug>/`.
5. If you dispatch a subagent that writes files or runs git inside an active
   track, **pass the absolute worktree path to the subagent in its prompt**,
   together with a link to this file. A subagent does not see your CLAUDE.md
   or memory — only its own definition and your prompt.
6. **Fan-out review/research — results to disk, not chat.** Every subagent
   prompt MUST as its first instruction: "save the full report to
   `<work_dir>/<slug>/audits/YYYY-MM-DD-<phase>.md` via Write BEFORE
   returning; return only the path + a 3-5 line summary to chat." After
   the subagent returns, **the orchestrator verifies the file itself**
   (`test -f`); if missing, the orchestrator writes a fallback report from
   the chat output into the same path. The subagent's chat reply is what it
   "intended to do"; the file is what actually exists — trust the file.

## Phase 0 cwd-guard (canonical snippet)

A skill that writes into a track-owned directory must first verify it isn't
writing into the main checkout when a track owns the work. The strongest
signal is the `TRACK_WORKTREE` environment variable that the orchestrator
passes to subagents — NOT the existence of a per-item folder (a new item
has no folder yet).

```bash
# Generic guard, no project-specific paths.
# Pass --allow-main if you intentionally want to write in the main checkout.
cwd="$(pwd -P)"
main="$(git rev-parse --show-toplevel)"
if [ -n "${TRACK_WORKTREE:-}" ]; then
  case "$cwd" in "$TRACK_WORKTREE"*) : ;; *)
    echo "STOP: track active ($TRACK_WORKTREE) but cwd=$cwd. cd \"$TRACK_WORKTREE\" and retry."; exit 1 ;;
  esac
elif [ "$cwd" = "$main" ]; then
  owners="$(git worktree list --porcelain | awk '/^worktree /{print $2}' | grep -v "^$main$" || true)"
  n="$(printf '%s\n' "$owners" | grep -c . || true)"
  if [ "$n" -ge 1 ]; then
    echo "STOP: cwd=main but there are active track worktrees. If this task belongs to a track, go to its worktree."
    printf 'candidates:\n%s\n' "$owners"; [ "$n" -gt 1 ] && echo "(disambiguate which one)"; exit 1
  fi
  case " $* " in *" --allow-main "*) : ;; *)
    echo "STOP: running in main checkout with no active track. If intentional, pass --allow-main."; exit 1 ;;
  esac
fi
```

> Skills keep this snippet **inline** (as a fallback), even when this file
> isn't installed yet — so the guard works regardless of plugin state.

## Memory index write-lock (optional)

If your workflow maintains an **external "Active tracks" index** (e.g. an
agent memory file with a list of open tracks), the three lifecycle skills
need to coordinate writes to that file. Without a lock, two parallel
sessions can both read the file, both edit it, and one overwrites the
other → a track is lost from the index.

This is opt-in via `memory_index.enabled: true` and
`memory_index.locking: true` in `.git-tracks.yaml`. When enabled, the
skills wrap every read-modify-write of the index file in a directory-based
lock (`mkdir` is atomic on POSIX — no util-linux `flock` needed for macOS
portability). Hold the lock through the **entire** read→Edit→release cycle.

```bash
# Acquire lock before reading the memory index. got=1 only if WE created
# the directory (mkdir is atomic: if another holder owns it, mkdir fails
# and got stays 0; you cannot check `[ -d "$lock" ]` because the directory
# also exists when someone else holds it).
lock="${GIT_TRACKS_MEMORY_LOCK:-$(dirname "$GIT_TRACKS_MEMORY_INDEX")/.memory-index.lock}"
got=0
for s in 0 1 2 4 8 16; do sleep "$s"; mkdir "$lock" 2>/dev/null && { got=1; break; }; done
if [ "$got" = 0 ]; then
  # Couldn't acquire in ~31s: free if ≥120s stale (mv, not rm — reversible).
  mtime="$(stat -f %m "$lock" 2>/dev/null || stat -c %Y "$lock" 2>/dev/null)"
  age=$(( $(date +%s) - mtime ))
  [ "$age" -ge 120 ] && { mv "$lock" "$lock.stale.$(date +%Y%m%d-%H%M%S)"; mkdir "$lock" && got=1; }
fi
[ "$got" = 1 ] || { echo "STOP: memory index under a fresh lock (${age}s) — a parallel session is writing, retry later"; exit 1; }
```

Then the orchestrator does Read + Edit on the index. **After writing —
release the lock**, even if Edit failed (use `trap`):

```bash
release_lock() { rmdir "$lock" 2>/dev/null || true; }
trap release_lock EXIT
# … Read + Edit happen here …
```

> Skills keep this snippet **inline** (as a fallback), same as the cwd-guard.
> The lock is a directory, not `flock`, so it runs on macOS without
> util-linux. Always release the lock, even if the Edit failed.
