---
name: track-start
description: >
  Start a new branch+worktree-per-track. Creates `track/<slug>` from
  `origin/<main_branch>`, adds a worktree under `<worktree_root>/<slug>/`,
  initialises submodules per `.git-tracks.yaml`, scaffolds `<work_dir>/<slug>/`
  with a README, optionally updates the active-tracks memory
  index, and pushes the new branch. Triggers: "/track-start", "start track",
  "new track", "заведи трек", "новый трек", "стартани трек <slug>".
  Argument: <slug> (required). Do not confuse with `track-handoff` (mid-track
  save) or `track-finish` (close + merge).
---

# track-start

Skill for **starting a new track** under the branch+worktree-per-track
model. Each track lives in its own `track/<slug>` branch and its own git
worktree so `git status` no longer mixes tracks together and parallel
work doesn't require stash juggling.

The full model lives in [`concepts.md`](../../references/concepts.md) and
[`lifecycle.md`](../../references/lifecycle.md). This skill implements
**Step 1 — START** of the lifecycle.

## When to use

- Starting a piece of work that will span several sessions.
- The work will touch many files across the repo and you want a clean
  `git status` plus the option to revert the whole thing as one branch.
- You want to keep `main` clean of half-finished work.

## When NOT to use

- A single small edit — just commit to `main` directly.
- A throwaway experiment — don't pollute branch list with `track/*`.
- One isolated session with no handoff to anyone — `claude --worktree
  <name>` is built in and cleans up after itself.

## What it does NOT do

- Does NOT write the track's actual work content (that's `track-handoff`
  + your own edits).
- Does NOT merge into `main` (that's `track-finish` when the track closes).
- Does NOT rename an existing branch — it only creates a new one.

---

## Settings used below

Defaults, overridden by `.git-tracks.yaml` at the repo root if it exists
([schema](../../references/config-schema.md)):

```bash
MAIN_CHECKOUT="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
MAIN_BRANCH=main
WORK_DIR=work
WORKTREE_ROOT="${MAIN_CHECKOUT}-tracks"
SUBMODULE_ENTRIES=()   # one "path:branch" per submodule declared in the config
```

Shell variables do not survive between Bash calls. Set them again at the top
of every call that uses them.

---

## Step 0 — Validate the argument

`track-start <slug>` (or invoke via slash command). Validate:

- `<slug>` is in kebab-case (`[a-z0-9-]+`).
- No version suffix (`vN`).
- If `.git-tracks.yaml` defines `categories`, the slug must start with one
  of them followed by `-` (e.g. with `categories: [feature, refactor]`,
  valid slugs are `feature-payment-flow`, `refactor-auth-module`). If no
  `categories` declared, any kebab-case slug is valid.

If the argument is missing, ask one line: "Which track? Format:
`<slug>`, e.g. `feature-payment-flow` or `refactor-auth-module`."

---

## Step 1 — Pre-flight check (in the main checkout)

Run from the main checkout.

1. **A dirty working tree does NOT block start.** The worktree is created
   from `origin/<main_branch>` (Step 2), so any noise / ahead-commits in
   the main checkout never leak into the new worktree. Just report the
   noise to the user as information:
   ```bash
   git status --porcelain
   ```
   Non-empty → print and continue.

2. **Update `origin/<main_branch>`** (the track branches off it). You
   don't have to be on `<main_branch>` locally — the worktree pulls
   from origin directly.
   ```bash
   # Use the "$var":literal:"$var" quoted form. Bare "$var:refs/..."
   # breaks in zsh — `:r` is a history modifier that strips file
   # extensions, so $MAIN_BRANCH:refs becomes $MAIN_BRANCH then "efs"
   # appended. The quoted form terminates expansion before the colon.
   git fetch origin "$MAIN_BRANCH":refs/remotes/origin/"$MAIN_BRANCH"
   ```
   If fetch fails (no network, no access) → STOP: "Can't update
   origin/<main_branch> — check origin access." A local divergence/ahead
   is only a warning.

3. **Check the worktree folder doesn't exist yet** (otherwise this skill
   already ran for this slug).
   ```bash
   test -d "$WORKTREE_ROOT/<slug>" && echo EXISTS
   ```
   If EXISTS → STOP: "Worktree already there. If it's yours — `cd
   $WORKTREE_ROOT/<slug>` and continue. If lost — `bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/rescue.sh" <slug>`."

4. **Check the branch `track/<slug>` doesn't exist** (local or origin).
   ```bash
   git rev-parse --verify track/<slug> 2>/dev/null && echo LOCAL_EXISTS
   git ls-remote --exit-code origin track/<slug> 2>/dev/null && echo REMOTE_EXISTS
   ```
   If either exists → STOP: "Branch `track/<slug>` already exists. Pick a
   different slug or remove the branch (`git branch -d track/<slug>` +
   `git push origin :track/<slug>`) if you're sure you don't need it."

---

## Step 2 — Create the worktree

```bash
git worktree add "$WORKTREE_ROOT/<slug>" -b "track/<slug>" "origin/$MAIN_BRANCH"
```

Notes:
- Creates `track/<slug>` from **`origin/<main_branch>`** (the freshest
  trunk), not from your local HEAD — so any dirt or ahead-commits in
  your local main don't leak into the track.
- Does NOT auto-initialise submodules (next step).

`cd` into the worktree before continuing.

---

## Step 3 — Initialise submodules

Always:

```bash
git submodule update --init --recursive
```

If `.git-tracks.yaml` declares submodules with a `default_branch`, switch
each declared submodule to its branch and fast-forward from origin:

```bash
# Example for one submodule entry (path: vendor/shared-lib, default_branch: main):
cd vendor/shared-lib
git fetch origin main:refs/remotes/origin/main
git switch main || git switch -c main --track origin/main
git pull --ff-only origin main
cd ../..
```

If a submodule's `default_branch` is omitted, leave the submodule HEAD
on whatever the superproject pointer references.

---

## Step 4 — Scaffold the track folder

In the worktree:

```bash
mkdir -p "$WORK_DIR/<slug>"
```

If `<work_dir>/<slug>/README.md` already exists (e.g. someone pre-seeded
it on `main` before running this skill), do **not** overwrite. Otherwise
write it from the template in
[`work-folder-templates.md`](../../references/work-folder-templates.md).
`track-handoff` adds `handoffs/` later.

---

## Step 5 — Update the memory index (optional)

Only if `memory_index.enabled: true` in `.git-tracks.yaml`. See
[`concepts.md`](../../references/concepts.md) §"Memory index
write-lock" for the index format and the lock contract you MUST hold
during read-modify-write.

In short: append a single naked link to the README of the new track
under the `## Active tracks` section of the index file. No version, no
status, no date — anything beyond the link belongs to the README itself.

```markdown
- [<slug>](<absolute-path-to>/<work_dir>/<slug>/README.md)
```

Use an absolute path to the README inside the worktree. The
`<work_dir>/<slug>/` folder only exists in the worktree until the track
is merged into `main`; a relative path from the memory index file would
not resolve.

---

## Step 6 — Initial commit + push

In the worktree:

```bash
git add "$WORK_DIR/<slug>/"
git commit -m "[<slug>] track started"
git push -u origin "track/<slug>"
```

Do **not** commit submodule pointer bumps on start — the track hasn't
edited any submodule yet, and Step 3 only pulled `origin/<branch>` for
declared submodules (no pointer movement relative to `origin/main`).
Submodule pointer commits happen later in `track-handoff` when the track
actually changes submodule contents — and only under the **pointer-commit
guard** (see [`submodules.md`](../../references/submodules.md)).

---

## Step 7 — Report to the user

Print one block:

```
✅ Track <slug> started.

Worktree:   <worktree_root>/<slug>/
Branch:     track/<slug> (pushed to origin)
Work files: <work_dir>/<slug>/README.md

Next — `cd <worktree_root>/<slug>` and work.
At the end of each session — `/git-tracks:track-handoff <slug>` (commit + push to track branch).
When the track is done — `/git-tracks:track-finish <slug>` (rebase + merge into main, drop worktree).
```

---

## Rollback on error

If any step fails, roll back:

```bash
# Remove worktree (if created)
git worktree remove "$WORKTREE_ROOT/<slug>" --force 2>/dev/null

# Delete local branch (if created)
git branch -D "track/<slug>" 2>/dev/null

# Delete remote branch (if push succeeded)
git push origin ":track/<slug>" 2>/dev/null
```

Then tell the user what failed and why.

---

## Boundary with the other plugin skills

| Skill | Purpose |
|---|---|
| `track-start` | start a new track (once per track) |
| `track-handoff` | mid-track session save — commit + push to the track branch (no merge) |
| `track-finish` | close the track (once per track) — rebase + merge into main, remove worktree, delete branch |
