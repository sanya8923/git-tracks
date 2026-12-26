# `safe-unlock.sh` — contract

> Contract for the `scripts/safe-unlock.sh` helper. The script itself
> is the source of truth — this file documents what it guarantees so
> callers (skills, other scripts, humans at the terminal) can rely on
> the behavior without re-reading the bash.

---

## What it does

Resolves a stuck `.git/index.lock` in a repository **safely** —
without ever blindly `rm`-ing the lock. A blind `rm` while a live
process holds the lock corrupts the index; this helper refuses to do
that.

---

## Algorithm

1. **Retry with backoff.** If the lock disappears on its own within
   ~30 seconds, no recovery is needed — return success.
2. **Check for a live holder.** If `lsof` (or `fuser` as a fallback)
   reports a process still holding the lock, STOP with a non-zero
   exit and print the holding process. The caller must investigate
   instead of forcing.
3. **Check the age.** A fresh lock (< 60 seconds old) is presumed to
   belong to a process that just hasn't yet shown up to `lsof` — STOP
   and ask the caller to wait or retry.
4. **Demote, don't delete.** A lock that is both demonstrably orphaned
   (no live holder) AND old (≥ 60 seconds) is moved to
   `.git/index.lock.stale.<YYYYMMDD-HHMMSS>` via `mv`, never `rm`. The
   timestamped file remains on disk — if recovery turns out to be
   wrong, the caller can `mv` it back.

---

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Lock is gone (either never existed, cleared by retry, or demoted to `.stale.<ts>`). Safe to retry the git operation. |
| `1` | Lock is still present and was NOT demoted — either a live process holds it, or it's too fresh to be considered orphaned. The caller must NOT force. |

---

## Usage

```bash
# In a skill or script, after a git operation fails with
# "Unable to create '.git/index.lock': File exists":
bash "<plugin>/scripts/safe-unlock.sh" "$REPO_PATH"   # defaults to "." if omitted
# Then re-run the failing git command.
```

The helper accepts the repository path as `$1` (default: `.`). It must
be invoked from a directory inside a git working tree — it uses
`git rev-parse --git-path` to locate the lock file, which means it
works for submodules and worktrees as well as plain repos.

---

## What this helper does NOT do

- It does NOT skip hooks (`--no-verify`), bypass signing, or otherwise
  weaken the integrity of the next git operation.
- It does NOT touch any lock other than `.git/index.lock`. Locks under
  `.git/refs/heads/*` or `.git/HEAD.lock` are left alone — they
  indicate ref-level contention that's not safe to demote.
- It does NOT loop forever. If recovery isn't possible in ~30 seconds
  + the age check, it returns failure and lets the caller decide.

Skills that use this helper should NEVER fall back to `rm
.git/index.lock` if the helper refuses — the refusal IS the safety
guarantee.
