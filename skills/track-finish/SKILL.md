---
name: track-finish
description: >
  Close a track: rebase its branch onto the integration branch, merge it,
  delete the worktree and the `track/<slug>` branch (locally and on
  origin), optionally archive the `<work_dir>/<slug>/` folder and remove
  the track from the active-tracks memory index. Triggers: "/track-finish",
  "finish track", "close track", "закрой трек", "финиш трека".
  Argument: <slug> (full track name). Do not confuse with `track-start`
  (new track) or `track-handoff` (mid-track save).
---

# track-finish

Skill for **closing a track**. Removes the worktree and the track branch,
optionally archives the work folder and the memory-index entry, and
leaves a final snapshot of the track's files in the integration branch.

The full model lives in [`concepts.md`](../../references/concepts.md) and
[`lifecycle.md`](../../references/lifecycle.md). This skill implements
**Step 4 — FINISH** of the lifecycle.

## When to use

- All goals of the track are met, no open questions, ready to close.
- You decide to abandon a track (even if unfinished) — clears the
  workspace.
- A track has been frozen for so long it's effectively dead — archive
  rather than leave a stale worktree.

## When NOT to use

- The track is still in progress, just paused — use `track-handoff`.
- A short freeze (a few weeks) — leave the worktree alone.

## What it does NOT do

- Does NOT delete `<work_dir>/<slug>/` contents — they stay in
  `<main_branch>` (archived if configured).
- Does NOT delete other artifacts the track touched — they reach
  `<main_branch>` through the merge.
- Does NOT rewrite history — `<main_branch>` gets all the track's
  commits via the merge.

## What it does

Closing a track is **the first and only merge** of the track's work into
the integration branch. Until this moment the track lived in
`track/<slug>` and `track-handoff` only committed to it — never merged.
Here we:

1. Rebase the track branch onto the current integration branch (resolving
   conflicts).
2. Merge with `--no-ff` into the integration branch.
3. Push the integration branch.
4. Only then — remove worktree and branch.

---

## Step 0 — Resolve the argument to a full track name

`track-finish <arg>`. The argument can be:

- **Full track name** (the `<slug>` used at `track-start`) — use as-is.
- **A substring** — look it up:
  ```bash
  ls "$WORKTREE_ROOT" 2>/dev/null | grep -- "<arg>"
  ```
  One match — use it. Multiple — ask the user. Zero — ask for the full
  name.

If the argument is missing, ask: "Which track are we closing?"

The rest of the skill uses `<slug>` = the resolved full name.

---

## Step 1 — Pre-flight check

1. **Worktree exists?**
   ```bash
   test -d "$WORKTREE_ROOT/<slug>"
   ```
   If not, say "Worktree not found. If the branch is still alive — you
   can skip to Step 4 (branch delete) after confirmation."

2. **Worktree is on the right branch?**
   ```bash
   git -C "$WORKTREE_ROOT/<slug>" branch --show-current
   ```
   Must be `track/<slug>`. Otherwise STOP — something is off, don't
   auto-delete.

3. **No uncommitted changes in the worktree?**
   ```bash
   git -C "$WORKTREE_ROOT/<slug>" status --porcelain
   ```
   Non-empty → ask the user to run `/track-handoff <slug>` or clean up
   manually before closing.

4. **All track-branch commits pushed to origin?**
   ```bash
   cd "$WORKTREE_ROOT/<slug>"
   git log "origin/track/<slug>..HEAD" --oneline
   ```
   Any output → push first.

5. **Submodules clean?** For every submodule declared in
   `.git-tracks.yaml`:
   ```bash
   git -C "$WORKTREE_ROOT/<slug>/<submodule-path>" status --porcelain
   ```
   Any output → STOP, ask the author to clean the submodule before
   finish.

---

## Step 2 — Rebase + merge into the integration branch

**Early exit — if the track is already merged.** A manual merge may have
landed before `track-finish`. Check via **origin** (not local — local
might not be pushed yet):

```bash
cd "$WORKTREE_ROOT/<slug>"
git fetch origin "$MAIN_BRANCH" "track/<slug>:refs/remotes/origin/track/<slug>" 2>/dev/null \
  || git fetch origin "$MAIN_BRANCH"
if git merge-base --is-ancestor "track/<slug>" "origin/$MAIN_BRANCH"; then
  echo "Track already in origin/$MAIN_BRANCH — skip rebase+merge, go to Step 3."
elif git merge-base --is-ancestor "track/<slug>" "$MAIN_BRANCH"; then
  echo "STOP: track merged into LOCAL $MAIN_BRANCH but not pushed. First: git checkout $MAIN_BRANCH && git push origin $MAIN_BRANCH."
fi
```

If neither condition matched — proceed with the rebase + merge.

```bash
cd "$WORKTREE_ROOT/<slug>"
git fetch origin "$MAIN_BRANCH"
git rebase "origin/$MAIN_BRANCH"
```

**On conflicts:**

1. `git diff --name-only --diff-filter=U` — see the conflicting files.
2. **Submodule pointer conflict** (`M <submodule-path>` /
   `UU <submodule-path>`) — resolve WITHOUT `reset --hard`. Move the
   submodule to the desired branch and fix the gitlink:
   ```bash
   sub="<submodule-path>"
   sub_branch="<branch-from-config>"
   git -C "$sub" fetch origin "$sub_branch"
   git -C "$sub" switch "$sub_branch"
   git -C "$sub" pull --ff-only origin "$sub_branch"
   sub_sha="$(git -C "$sub" rev-parse HEAD)"
   git update-index --cacheinfo "160000,$sub_sha,$sub"
   git status --short "$sub"
   # then continue: git rebase --continue  (or git merge --continue)
   ```
3. **Conflicts in hand-maintained files** — STOP, ask the author to
   resolve manually. Auto-resolve is opt-in only for files declared
   under `conflict_auto_resolve_theirs` in `.git-tracks.yaml`.

After rebase:

```bash
git push --force-with-lease "origin" "track/<slug>"
```

Then merge into the integration branch:

```bash
cd "$MAIN_CHECKOUT"
git fetch origin
git checkout "$MAIN_BRANCH"
git pull --ff-only origin "$MAIN_BRANCH"
```

**Before merge — safely release `.git/index.lock` if it's stuck.** Do
not blindly `rm` — the lock may be held by a live process (an MCP
server, a parallel agent, your shell's `gitstatusd`):

```bash
# Prefer the bundled helper:
bash scripts/safe-unlock.sh "$MAIN_CHECKOUT"
# Or inline (BSD/GNU stat fallback, lsof + fuser fallback):
lock="$(git -C "$MAIN_CHECKOUT" rev-parse --git-path index.lock)"
for s in 1 2 4 8 16; do [ ! -e "$lock" ] && break; echo "index.lock present, waiting ${s}s"; sleep "$s"; done
if [ -e "$lock" ]; then
  holders=""
  if command -v lsof >/dev/null 2>&1 && lsof "$lock" >/dev/null 2>&1; then holders="$(lsof "$lock")"
  elif command -v fuser >/dev/null 2>&1 && fuser "$lock" >/dev/null 2>&1; then holders="$(fuser -v "$lock" 2>&1)"
  fi
  if [ -n "$holders" ]; then echo "STOP: index.lock held by a LIVE process:"; echo "$holders"; exit 1; fi
  mtime="$(stat -f %m "$lock" 2>/dev/null || stat -c %Y "$lock" 2>/dev/null)"
  age=$(( $(date +%s) - mtime ))
  [ "$age" -ge 60 ] || { echo "STOP: lock too fresh (${age}s)"; exit 1; }
  mv "$lock" "$lock.stale.$(date +%Y%m%d-%H%M%S)"   # mv, not rm — reversible
fi
```

Then merge:

```bash
git merge "track/<slug>" --no-ff -m "Merge track/<slug> into $MAIN_BRANCH"
git push origin "$MAIN_BRANCH"
```

`--no-ff` keeps a visible merge boundary in `git log --graph` so you
can later see "the track started here, ended here."

After merge, return to the worktree for the rest of the steps:

```bash
cd "$WORKTREE_ROOT/<slug>"
```

### Option `--no-merge`

If the user passed `--no-merge` (closing a track without merging — e.g.
abandoning it), skip Step 2 entirely. The branch on origin remains as
an archive of what was done (until someone explicitly deletes it).

---

## Step 3 — Remove the worktree (after pre-flight)

If your repo has submodules, **`git worktree remove` without `--force`
always fails** with `working trees containing submodules cannot be moved
or removed`. `--force` is fine here, but only AFTER the pre-flight
proved the worktree is clean — otherwise you lose uncommitted work.

```bash
wt="$WORKTREE_ROOT/<slug>"

# 1. Working tree clean (including submodules)?
test -z "$(git -C "$wt" status --porcelain --ignore-submodules=none)" \
  || { echo "STOP: uncommitted edits in worktree:"; git -C "$wt" status --short; exit 1; }
# 2. Every declared submodule clean and pushed?
for entry in "${SUBMODULE_ENTRIES[@]}"; do
  sub="${entry%%:*}"
  sub_branch="${entry#*:}"
  test -z "$(git -C "$wt/$sub" status --porcelain)" \
    || { echo "STOP: uncommitted edits in submodule $sub"; exit 1; }
  git -C "$wt/$sub" fetch origin "$sub_branch:refs/remotes/origin/$sub_branch" -q
  git -C "$wt/$sub" merge-base --is-ancestor HEAD "origin/$sub_branch" \
    || { echo "STOP: $sub HEAD not pushed to origin/$sub_branch — resolve first"; exit 1; }
done

# 3. Clean → --force is fine (it's only needed because of submodules, not dirt):
git -C "$MAIN_CHECKOUT" worktree remove --force "$wt"
```

Verify the folder is gone:

```bash
test -d "$WORKTREE_ROOT/<slug>" && echo STILL_EXISTS
```

If `STILL_EXISTS` — `rm -rf` manually ONLY after `git status --short`
confirms the tree was clean AND the author confirms.

---

## Step 4 — Clean the worktree registry

```bash
cd "$MAIN_CHECKOUT"
git worktree prune
git worktree list
```

`prune` removes stale entries. `list` should no longer show the closed
track.

---

## Step 5 — Delete the branch (local and origin)

**Default — safe `-d`** (refuses if work isn't in `<main_branch>`):

```bash
cd "$MAIN_CHECKOUT"
git branch -d "track/<slug>"
```

**Force `-D` — only when ALL of these hold** (otherwise STOP, don't
suggest force):

```bash
test -z "$(git log --oneline "$MAIN_BRANCH..track/<slug>")" \
  || { echo "STOP: un-merged commits $MAIN_BRANCH..track:"; git log --oneline "$MAIN_BRANCH..track/<slug>"; exit 1; }
git ls-remote --exit-code origin "refs/heads/track/<slug>" >/dev/null \
  || { echo "STOP: branch not on origin — no archive, push first"; exit 1; }
# only with user confirmation:
git branch -D "track/<slug>"
```

Delete from origin (plain `--delete`, **not** `--force-with-lease`: for
a merged branch force isn't needed and looks scary to permission
classifiers). Guard against unreachable commits before delete:

```bash
git fetch origin "track/<slug>:refs/remotes/origin/track/<slug>" 2>/dev/null || true
if git rev-parse --verify -q "refs/remotes/origin/track/<slug>" >/dev/null; then
  git merge-base --is-ancestor "origin/track/<slug>" "$MAIN_BRANCH" \
    || { echo "STOP: origin/track/<slug> contains commits not in $MAIN_BRANCH:"; \
         git log --oneline "$MAIN_BRANCH..origin/track/<slug>"; exit 1; }
  git push origin --delete "track/<slug>"
fi
```

If the branch is already gone from origin — the block is skipped.

---

## Step 6 — Update the memory index (optional)

Only if `memory_index.enabled: true`. Take the write-lock (see
[`concepts.md`](../../references/concepts.md) §"Memory index
write-lock") for the entire read-modify-write of the index file.

In the `## Active tracks` section:
- **Remove** the track's line from the index entirely. A closed track
  doesn't sit in the index under any sub-heading — the index only
  reflects live work.

If your workflow also maintains a "paused" list (a separate file
referenced by `memory_index.paused_path`) — remove the slug from there
too if present.

Release the lock.

---

## Step 7 — Archive the work folder (optional)

If `archive_finished_tracks: true` in `.git-tracks.yaml`, move the
track's work folder out of the active `<work_dir>/` and into
`<work_dir>/_archive/`. Update its README frontmatter:

```yaml
status: archived
finished: YYYY-MM-DD
```

Then move + commit + push:

```bash
cd "$MAIN_CHECKOUT"
mkdir -p "$WORK_DIR/_archive"
git mv "$WORK_DIR/<slug>" "$WORK_DIR/_archive/<slug>"
git add "$WORK_DIR/_archive/<slug>/"
git commit -m "[<slug>] track finished → archive"
git push origin "$MAIN_BRANCH"
```

Without `archive_finished_tracks`, the work folder stays at
`<work_dir>/<slug>/` after merge — you'll find the artifacts in
`<main_branch>` history but no auto-archive happens.

---

## Step 8 — Report to the user

```
✅ Track <slug> closed.

Worktree removed:    <worktree_root>/<slug>/
Branch deleted:      track/<slug> (local + origin)
Memory index:        track line removed
Artifacts:           <work_dir>/_archive/<slug>/ (in <main_branch>)

Next — `git push` if not already done.
```

---

## Rollback on error

If a step fails (e.g. `git branch -d` refused because of an unmerged
commit):

1. Do NOT auto-force anything destructive.
2. Tell the user what failed and why.
3. If the worktree was already removed, restore it from the still-alive
   branch:
   ```bash
   git worktree add "$WORKTREE_ROOT/<slug>" "track/<slug>"
   ```
4. If the branch is also gone but origin still has it:
   ```bash
   git fetch origin "track/<slug>"
   git branch "track/<slug>" "origin/track/<slug>"
   git worktree add "$WORKTREE_ROOT/<slug>" "track/<slug>"
   ```

---

## Boundary with the other plugin skills

| Skill | Purpose |
|---|---|
| `track-start` | start a new track (once per track) |
| `track-handoff` | mid-track session save |
| `track-finish` | **close the track** (once per track) |
