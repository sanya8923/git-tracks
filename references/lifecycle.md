# Git workflow for parallel tracks — lifecycle

> Detailed procedure for the branch+worktree-per-track model. Expands
> [`concepts.md`](concepts.md) (SSOT). If a rule in the core changes,
> update `concepts.md` first, then update the procedure here.

---

## 1. Why this convention

When many independent pieces of work share a single long-lived branch you
end up with:

- `git status` showing 50+ files from different tracks mixed together —
  no clear "what am I working on right now".
- Abandoning one track means digging its files out of the shared branch's
  history by hand.
- Submodule pointers (if any) jump around as several tracks move them in
  parallel.
- A final merge becomes a one-shot ordeal: hundreds of commits on a
  shared branch cannot be reverted per-track.

The branch+worktree-per-track model gives each track its own git branch
and its own working directory. `git status` shows only the current track.
Abandoning a track = delete the branch. Working on N tracks in parallel
= N windows of your editor, each in a different worktree.

---

## 2. Cheatsheet

```bash
# Start a new track
/track-start <slug>
# → creates branch track/<slug>, worktree at <worktree_root>/<slug>/,
#   initialises submodules per config, scaffolds work/<slug>/README.md

# Open an existing track in a new window
cd <worktree_root>/<slug>

# Save a mid-session handoff
/track-handoff <slug>
# → writes a handoff file, commit + push to the track branch (NO merge into main)

# Finish a track
/track-finish <slug>
# → rebase on main, merge into main, remove worktree, delete track/<slug>

# Inspect all live tracks
bash <plugin>/scripts/status.sh

# Restore a lost worktree (branch still on origin)
bash <plugin>/scripts/rescue.sh <slug>
```

`<plugin>` is the folder git-tracks is installed in or cloned to. Run the
scripts from inside your own repository, or ask Claude to run them.

---

## 3. Architecture

### Branch model

One trunk — the integration branch (`main` by default; overridable via
`main_branch` in `.git-tracks.yaml`). One branch per active track,
branched off `main`.

```
main                                       ← single trunk
├── track/feature-payment-refactor
├── track/research-event-schema
└── track/refactor-auth-module
```

- `main` is the only trunk. The main checkout always lives on it.
- `track/<slug>` is one branch per track. Based on `main`. Lives until
  the track is closed. **Merges back into `main` only when `track-finish`
  runs** — not on every handoff.
- `track-finish` merges locally and pushes. There is no pull-request mode
  yet.

### Worktree model

```
<repo>/                                    ← main checkout, on main
<worktree_root>/
  ├── feature-payment-refactor/             ← worktree, on track/feature-payment-refactor
  ├── research-event-schema/
  └── refactor-auth-module/
```

`<worktree_root>` defaults to `<repo>-tracks/` (sibling of the repo);
override via `worktree_root` in `.git-tracks.yaml` or
`$GIT_TRACKS_WORKTREE_ROOT`.

- The main checkout (`<repo>/`) always stays on `main`. Use it for shared
  edits, merges, and getting an overview of all tracks.
- Worktrees — one per active track. Open several editor windows in
  parallel; their working trees never conflict.
- `track-finish` removes the worktree when the track is closed.

### What goes into a track branch

- `<work_dir>/<slug>/` — README and handoffs for the track.
- Any product/source files the track touches (the actual work).
- Submodule pointer bumps for submodules declared in `.git-tracks.yaml`
  (see [`submodules.md`](submodules.md) for the pointer-commit guard).

### What goes directly into `main` (light mode)

Small, cross-cutting edits that don't belong to any single track: editing
top-level docs, adding a global script, fixing a typo. No track needed.

---

## 4. Lifecycle of a track

### Step 1 — START

`/track-start <slug>` performs:

1. In the main checkout, print `git status --porcelain` for information. A
   dirty tree does not block the start.
2. `git fetch origin main`. The main checkout itself is not switched or
   pulled.
3. `git worktree add <worktree_root>/<slug> -b track/<slug> origin/main`.
4. `cd <worktree_root>/<slug>`.
5. `git submodule update --init --recursive` **in the worktree** — required;
   otherwise submodule directories will be empty.
6. For every submodule declared in `.git-tracks.yaml` with a fixed
   `default_branch`, switch the submodule to that branch and fast-forward
   from origin.
7. Create `<work_dir>/<slug>/README.md` from the template.
8. (Optional) If `memory_index.enabled: true`, append the track to the
   `## Active tracks` section of the memory index under a write-lock
   (see [`concepts.md`](concepts.md) §"Memory index write-lock").
9. `git add <work_dir>/<slug>/ && git commit -m "[<slug>] track started"
   && git push -u origin track/<slug>`.

### Step 2 — WORK

You just work in the worktree. `git status` shows only your files.

**Submodule note.** If your repo has submodules pinned to a fixed branch
and another worktree may move them, run `cd <submodule> && git pull
--ff-only` at the start of each session to avoid surprise non-fast-forward
pushes later.

### Step 3 — HANDOFF (at the end of each work session)

`/track-handoff <slug>` performs:

1. Write a short handoff file (about 25 lines) at
   `<work_dir>/<slug>/handoffs/YYYY-MM-DD-session-handoff-<slug>-vN.md`.
2. Update `latest_handoff`, `updated` and "Status" in the track's `README.md`.
3. For every submodule declared with `push_strategy: independent`, run
   the submodule sync (see [`submodules.md`](submodules.md)): commit
   submodule edits to its tracked branch, push, then bump the submodule
   pointer in the superproject — but **only if** the submodule HEAD is
   provably reachable from upstream (the pointer-commit guard).
4. `git add <explicit files> && git commit -m "[<slug>] handoff vN"
   && git push origin track/<slug>`.

**`main` is not touched on handoff.** The whole point is that work
accumulates in the track branch until `track-finish` merges it.

A handoff is for the next session, person or machine. When the context
window fills up mid-work, use `/compact`; to return to the same conversation
on the same machine, use `claude --resume`.

### Step 4 — FINISH

`/track-finish <slug>` performs:

1. Pre-flight: working tree clean, everything pushed to origin.
2. **Rebase the track branch onto current `main`.** Conflicts in
   hand-maintained files (configs, registries) — resolved manually by
   the author. Submodule-pointer conflicts — see
   [`submodules.md`](submodules.md) for the `update-index --cacheinfo`
   recipe (no `reset --hard`).
3. **Merge the track branch into `main` with `--no-ff`** (visible merge
   boundary in `git log --graph`).
4. Push `main`.
5. `git worktree remove <worktree_root>/<slug>`.
6. `git branch -d track/<slug>` (local) + `git push origin :track/<slug>`
   (origin).
7. (Optional) Remove the track from the memory index under a write-lock.

This is the **only** moment in the lifecycle where the track's work
lands on `main`. Every intermediate handoff commit lived in the track
branch until this step.

---

## 5. Submodules

If your repo has no submodules, skip this section. Otherwise see
[`submodules.md`](submodules.md) for the full submodule contract —
including the **pointer-commit guard**, which is mandatory and prevents
the superproject from referencing a submodule commit that doesn't exist
upstream.

---

## 6. FAQ

### My worktree's submodules look empty after `track-start`

`git worktree add` does not auto-init submodules. The skill does it for
you in step 5. If you ever skip the skill, run manually inside the
worktree:

```bash
git submodule update --init --recursive
```

### Restore a lost worktree

```bash
bash <plugin>/scripts/rescue.sh <slug>
```

Requires `track/<slug>` to still exist on `origin` (which is why we push
on every handoff).

### Health-check all worktrees

```bash
bash <plugin>/scripts/status.sh   # exit 0 = healthy
```

### `rm -rf`-ed the worktree folder by accident

```bash
cd <repo> && git worktree prune
git worktree add <worktree_root>/<slug> track/<slug>
```

If the branch is still on `origin`, you lose nothing. That's why
`track-handoff` pushes after every commit.

### `track-finish` failed on a merge conflict

`main` advanced with other tracks that conflict with yours.
`track-finish` rebases the track branch on top of `main` before merging.
Resolve conflicts manually inside the worktree:

```bash
cd <worktree_root>/<slug>
# track-finish already ran `git fetch origin main && git rebase origin/main`
git status                # see the conflicting files
# resolve, then:
git add <resolved-files>
git rebase --continue
# re-run track-finish
```

### Two worktrees moved the same submodule branch — non-fast-forward push

Before working in the submodule: `cd <submodule> && git pull --ff-only`.
If that fails, the other worktree pushed first; rebase your local
submodule commits onto its updated branch and retry.

### I want to work in the main checkout, but it's on `main` without my track

That's normal. The main checkout is for cross-cutting edits, not track
work. If you want to move some edits to a track, stash them, switch to
the track's worktree, pop the stash.
