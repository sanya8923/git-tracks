# Submodules contract

> Detailed contract for submodule handling across `track-start`,
> `track-handoff` and `track-finish`. Expands [`concepts.md`](concepts.md)
> rule 3 and [`lifecycle.md`](lifecycle.md) §5. If your repo has no
> submodules, you can skip this file entirely.

The three lifecycle skills delegate **all** submodule logic here. They
must call into the recipes in this file rather than re-implementing them
inline — the pointer-commit guard in particular is **mandatory**, not
optional.

---

## 1. Declaring submodules

In `.git-tracks.yaml`:

```yaml
submodules:
  - path: vendor/shared-lib
    default_branch: main
    push_strategy: independent
  - path: third-party/docs
    default_branch: stable
    push_strategy: pointer-only
  - path: vendor/legacy-thing
    # no push_strategy → skills don't touch this submodule
```

Each entry:

| Field | Required | Meaning |
|---|---|---|
| `path` | yes | Submodule path relative to the superproject root. |
| `default_branch` | recommended | Branch the submodule should sit on inside every worktree. If omitted, `track-start` leaves the submodule on whatever the superproject pointer references; `track-handoff` cannot run independent-push for it. |
| `push_strategy` | optional | One of `independent`, `pointer-only`, or omitted. See §2. |

The same data is exposed to scripts as the `GIT_TRACKS_SUBMODULES` env
var — comma-separated `path[:branch]` pairs (no `push_strategy` —
scripts only need to know what to fast-forward).

---

## 2. The three push strategies

| Strategy | Skills do | When to use |
|---|---|---|
| `independent` | Commit local submodule edits, fast-forward / rebase on `origin/<default_branch>`, push the submodule, then stage the pointer in the superproject **under the pointer-commit guard** (§3). | Submodule is its own deployable repo with its own history; the superproject just pins versions. |
| `pointer-only` | Stage the gitlink in the superproject if the working tree changed, but never push the submodule itself. | Read-only / vendored submodule; pointer bumps come from upstream, not from your work. |
| omitted | Don't touch the submodule. | Long-lived fork you never edit. |

`track-start` always fast-forwards declared submodules to their
`default_branch` regardless of `push_strategy` — that's not a "push",
just bringing the worktree up to known state.

`track-finish` enforces "submodule clean and pushed" for every
declared submodule (independent of `push_strategy`) before removing
the worktree — see §6.

---

## 3. Pointer-commit guard (A4 GUARD) — MANDATORY

The single most important rule: **commit the submodule pointer in the
superproject ONLY if the submodule HEAD is provably reachable from its
upstream branch**. Without this rule, the superproject can pin a
submodule commit that doesn't exist anywhere except your machine —
anyone restoring the worktree elsewhere (CI, another session, the
`scripts/rescue.sh` flow) breaks immediately.

The guard belongs to `track-handoff` step 4 (after the
independent-push attempt) and to `track-finish` rebase-conflict
resolution (§5).

```bash
# $sub          — submodule path (e.g. "vendor/shared-lib")
# $sub_branch   — its default branch (e.g. "main")
#
# Run AFTER the independent-push attempt (so origin is up to date with
# whatever local commits we managed to push).

git -C "$sub" fetch origin "$sub_branch":refs/remotes/origin/"$sub_branch" -q
if git -C "$sub" merge-base --is-ancestor HEAD "origin/$sub_branch"; then
  git add "$sub"                  # safe: submodule HEAD is on origin
  sub_synced=1
else
  echo "STOP submodule-pointer: $sub HEAD is NOT on origin/$sub_branch."
  echo "The submodule push didn't land. NOT staging $sub pointer."
  echo "Resolve manually:  cd $sub && git push origin HEAD:$sub_branch  →  re-run handoff."
  sub_synced=0
fi
```

Treat `sub_synced=0` as a soft failure: the rest of the handoff still
runs (the work folder, the track-branch commit, the push of the track
branch). The final report must honestly say which submodules
were and were not synced. Don't pretend everything is fine just because
the script kept running.

---

## 4. Independent-push recipe (step 4 of `track-handoff`)

Full sequence for one submodule with `push_strategy: independent`:

```bash
sub="vendor/shared-lib"               # from .git-tracks.yaml
sub_branch="main"                     # default_branch from same config

cd "$sub"

# 4.1 — refresh remote tracking ref. Some git versions stash origin
# fetches in FETCH_HEAD only; explicit refspec is the portable form.
git fetch origin "$sub_branch":refs/remotes/origin/"$sub_branch"

# 4.2 — make sure we're on the declared branch.
git switch "$sub_branch" || git switch -c "$sub_branch" --track origin/"$sub_branch"
test "$(git branch --show-current)" = "$sub_branch" \
  || { echo "ERROR: $sub not on $sub_branch"; exit 1; }

# 4.3 — refuse to operate on a half-broken state.
test -z "$(git status --short | grep '^??')" \
  || { echo "ERROR: untracked files in $sub — clean manually"; git status --short; exit 1; }
test ! -e "$(git rev-parse --git-path rebase-merge)" \
  -a ! -e "$(git rev-parse --git-path rebase-apply)" \
  -a ! -e "$(git rev-parse --git-path MERGE_HEAD)" \
  || { echo "ERROR: $sub has rebase/merge in progress — resolve first"; exit 1; }

# 4.4 — commit any local edits on the submodule.
if ! git diff --quiet || ! git diff --cached --quiet; then
  git add -u
  git commit -m "[<slug>] $sub changes"
fi

# 4.5 — integrate with origin before pushing (ff / already-includes /
# rebase). A rebase conflict here STOPs — never auto-resolve.
if   git merge-base --is-ancestor HEAD "origin/$sub_branch"; then
  git merge --ff-only "origin/$sub_branch"
elif git merge-base --is-ancestor "origin/$sub_branch" HEAD; then
  :
else
  git rebase "origin/$sub_branch"
fi

# 4.6 — push. Non-fast-forward → re-fetch and rebase ONCE; if our HEAD
# already includes origin and push is still rejected, it's auth /
# protected-branch / hook — STOP, don't loop.
if ! git push origin "HEAD:$sub_branch"; then
  git fetch origin "$sub_branch":refs/remotes/origin/"$sub_branch"
  if git merge-base --is-ancestor "origin/$sub_branch" HEAD; then
    echo "push rejected but HEAD already includes origin/$sub_branch — STOP (auth/hook/protected?)"
    exit 1
  fi
  git rebase "origin/$sub_branch" && git push origin "HEAD:$sub_branch"
fi

cd -    # back to the superproject

# 4.7 — apply the pointer-commit guard (§3). This is the only line that
# stages the submodule pointer in the superproject.
git -C "$sub" fetch origin "$sub_branch":refs/remotes/origin/"$sub_branch" -q
if git -C "$sub" merge-base --is-ancestor HEAD "origin/$sub_branch"; then
  git add "$sub"
  sub_synced=1
else
  echo "STOP submodule-pointer: $sub HEAD NOT on origin/$sub_branch — NOT staging pointer."
  sub_synced=0
fi
```

A rebase conflict in step 4.5 is a hard STOP — ask the user to resolve
in the submodule worktree before re-running the handoff. The exception
is files listed under `conflict_auto_resolve_theirs` in
`.git-tracks.yaml` (typically regenerated artifacts like `*.lock`
or `health/*.json`) — those may be auto-resolved with `--theirs`.

---

## 5. Pointer conflict at `track-finish`

`track-finish` rebases the track branch on top of the current
integration branch. The most common conflict at this stage is the
submodule pointer itself — both branches moved it. **Do not
`reset --hard`**. Pick the correct submodule commit and stamp the
gitlink directly:

```bash
sub="vendor/shared-lib"
sub_branch="main"

git -C "$sub" fetch origin "$sub_branch"
git -C "$sub" switch "$sub_branch"
git -C "$sub" pull --ff-only origin "$sub_branch"
sub_sha="$(git -C "$sub" rev-parse HEAD)"

# Stamp the conflict resolution directly into the index. Mode 160000 is
# the only valid mode for a gitlink entry.
git update-index --cacheinfo "160000,$sub_sha,$sub"
git add "$sub"
```

Then continue the rebase (`git rebase --continue`). The pointer now
points at a commit that's been confirmed to live on `origin/$sub_branch`
— the §3 guard is implicit here because the previous lines fast-forwarded
the submodule from origin.

---

## 6. `track-finish` worktree removal with submodules

`git worktree remove` without `--force` **always fails** when the
worktree contains submodules — `working trees containing submodules
cannot be moved or removed`. `--force` is fine here, but only AFTER
the pre-flight has proved the worktree is clean. Otherwise `--force`
silently destroys uncommitted submodule edits.

```bash
wt="$WORKTREE_ROOT/<slug>"

# Pre-flight 1: working tree clean (including dirty submodules).
test -z "$(git -C "$wt" status --porcelain --ignore-submodules=none)" \
  || { echo "STOP: uncommitted edits in worktree"; git -C "$wt" status --short; exit 1; }

# Pre-flight 2: every declared submodule clean AND pushed to its branch.
# SUBMODULE_ENTRIES holds one "path:branch" per declared submodule
for entry in "${SUBMODULE_ENTRIES[@]}"; do
  sub="${entry%%:*}"
  sub_branch="${entry#*:}"
  test -z "$(git -C "$wt/$sub" status --porcelain)" \
    || { echo "STOP: uncommitted edits in submodule $sub"; exit 1; }
  git -C "$wt/$sub" fetch origin "$sub_branch:refs/remotes/origin/$sub_branch" -q
  git -C "$wt/$sub" merge-base --is-ancestor HEAD "origin/$sub_branch" \
    || { echo "STOP: $sub HEAD not pushed to origin/$sub_branch — resolve first"; exit 1; }
done

# Clean → --force is safe (it's only needed because of submodules, not dirt).
git -C "$MAIN_CHECKOUT" worktree remove --force "$wt"
```

---

## 7. FAQ

### Untracked files in the submodule

`git add -u` only stages tracked files, on purpose. The recipe in §4.3
refuses to run if `git status --short` shows `??` entries — that
prevents accidentally committing local debug files to the submodule
branch. Either commit those files explicitly, ignore them via
`.gitignore`, or delete them, then re-run the handoff.

### Two worktrees both moved the same submodule branch

Whichever worktree pushes second hits a non-ff. The §4.6 single-rebase
recovery handles it — but the underlying issue is that two tracks are
fighting over the same submodule. The right fix is process: open a
short handoff in one track to push the submodule first, then move on
in the other.

### `git submodule update --init --recursive` after `track-start`

`git worktree add` does NOT auto-init submodules. `track-start` runs
the init for you (lifecycle §1 step 5). If you ever skip the skill,
run it manually inside the worktree before doing any work.

### "My submodule is on a detached HEAD"

A fresh worktree pins each submodule to the SHA recorded in the
superproject — that's a detached HEAD by design. `track-start` §3
switches each declared submodule to `default_branch` after init, so
under the skills you never see detached HEAD for declared submodules.
For undeclared submodules, the detached HEAD is intentional — leave it
alone.

### "What if I don't have submodules?"

This whole file is a no-op. Leave `submodules: []` in your config (or
omit the key entirely) and the skills will skip every recipe here.
