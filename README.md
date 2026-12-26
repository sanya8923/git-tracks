# git-tracks — Claude Code plugin

Branch + worktree per long-lived work track. Three Claude Code skills
(`track-start`, `track-handoff`, `track-finish`) plus helper scripts
for parallel work on big multi-session refactors without polluting the
integration branch.

## The problem this solves

When several pieces of long-running work share one branch:

- `git status` mixes 50+ files from different tracks — no clear "what
  am I working on right now".
- Abandoning one track means digging its files out of the shared
  branch's history by hand.
- Submodule pointers jump around as multiple tracks move them in
  parallel.
- Final merges become one-shot ordeals: hundreds of commits on a
  shared branch cannot be reverted per-track.

`git-tracks` puts every long-lived work track on its own branch
(`track/<slug>`) in its own worktree (`<repo>-tracks/<slug>/`).
`git status` shows only the current track. Abandoning a track =
delete the branch. N tracks in parallel = N editor windows in N
worktrees, never colliding.

It's intentionally **two-mode**: small edits go straight to the
integration branch ("light mode") — you don't open a track for a typo
fix. Tracks are for the work that's big enough to span sessions.

## Install

In Claude Code:

```
/plugin marketplace add sanya8923/git-tracks
/plugin install git-tracks@git-tracks
```

On Claude Code 2.1.275 or later, one line does both:

```
/plugin install git-tracks --marketplace sanya8923/git-tracks
```

## Try it

In any git repo with an `origin` remote:

```
/git-tracks:track-start my-first-track
```

This creates `track/my-first-track` branched off `origin/main`, adds a
worktree at `../my-repo-tracks/my-first-track/`, creates
`work/my-first-track/README.md`, and pushes the new branch. Open the worktree
in a new editor window and work in it.

End of session:

```
/git-tracks:track-handoff my-first-track
```

Writes a handoff file of about 25 lines (what is done and how it was checked,
decisions, next steps, who is waiting on whom), updates the track's README,
commits and pushes the track branch. **Does not merge into main**: that
happens only at finish.

When the work is done:

```
/git-tracks:track-finish my-first-track
```

Rebases the track on `main`, merges with `--no-ff`, pushes, removes the
worktree, deletes the branch on origin. Set `archive_finished_tracks: true` in
`.git-tracks.yaml` to move the track folder to `work/_archive/`.

You can also just say it: "start a track", "save a handoff", "close the
track".

## Do you need it?

Claude Code covers several nearby cases on its own:

| Situation | Use |
|---|---|
| The context window is filling up, the work goes on | `/compact` |
| Same person, same machine, back to the same conversation | `claude --resume` |
| One isolated session, nothing to hand over | `claude --worktree <name>` |
| Work that spans sessions, people or machines, with its state in git | `git-tracks` |

## Configuration

A repo-level `.git-tracks.yaml` controls per-repo behavior. The file
is optional — without it, the skills run on built-in defaults and
assume no submodules and no external memory index.

Minimal:

```yaml
main_branch: main
worktree_root: ../my-repo-tracks
```

Full schema (categories, submodules with push strategy, external
memory index, conflict auto-resolve patterns) — see
[`references/config-schema.md`](references/config-schema.md). Example
configurations live under [`examples/`](examples/).

## Helper scripts

Run them from inside your own repo (`<plugin>` is the folder git-tracks is
cloned or installed in), or ask Claude to run them:

```bash
bash <plugin>/scripts/status.sh        # health-check every live worktree
bash <plugin>/scripts/rescue.sh <slug> # restore a worktree (branch still on origin)
bash <plugin>/scripts/safe-unlock.sh . # safely resolve a stuck .git/index.lock
```

`safe-unlock.sh` never blindly `rm`s the lock — it retries with
backoff, checks `lsof`/`fuser` for live holders, and demotes the file
to `.stale.<ts>` (reversible `mv`) only if it's demonstrably orphaned.

## Submodules

If your repo has submodules pinned to a fixed branch, declare them in
`.git-tracks.yaml` and the skills will guarantee:

1. Every worktree's submodule sits on the declared branch (not
   detached HEAD).
2. `track-handoff` commits/pushes the submodule (if
   `push_strategy: independent`) and bumps the pointer in the
   superproject **only when the submodule HEAD is provably reachable
   from upstream** — the pointer-commit guard, which prevents the
   superproject from pinning a commit that doesn't exist anywhere
   except your machine.
3. `track-finish` blocks if any submodule is dirty or not pushed.

The full contract lives in
[`references/submodules.md`](references/submodules.md), including the
exact recipes for each push strategy and the pointer-commit guard.

## Layout

```
.claude-plugin/
  plugin.json           — CC plugin manifest
  marketplace.json      — lets you install from this repo
skills/
  track-start/SKILL.md  — /git-tracks:track-start
  track-handoff/SKILL.md — /git-tracks:track-handoff
  track-finish/SKILL.md — /git-tracks:track-finish
scripts/
  status.sh, rescue.sh, safe-unlock.sh
references/
  concepts.md           — single source of truth for the rules
  lifecycle.md          — full procedure expanding the SSOT
  submodules.md         — submodule contract + pointer-commit guard
  config-schema.md      — .git-tracks.yaml schema + env vars
  safe-unlock.md        — safe-unlock.sh contract
  work-folder-templates.md
  handoff-file-template.md
tests/
  scripts.sh            — checks status.sh and rescue.sh on a throwaway repo
examples/
  minimal/.git-tracks.yaml — repo with no submodules
  full/.git-tracks.yaml    — repo with submodules + memory index
CHANGELOG.md
LICENSE                  — MIT
```

## License

MIT. See [LICENSE](LICENSE).

## Status

`0.2.0`. See [CHANGELOG.md](CHANGELOG.md) for what changed and for known
limitations.
