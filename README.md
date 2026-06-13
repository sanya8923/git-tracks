# git-tracks — Claude Code plugin

Branch + worktree per long-lived work track. Three Claude Code skills
(`/track-start`, `/track-handoff`, `/track-finish`) plus helper scripts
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

```bash
/plugin install git-tracks   # once your marketplace is configured
```

Or clone this repo into your CC plugins directory. The skills,
scripts, and references will be auto-discovered.

## Try it

In any git repo:

```bash
/track-start my-first-track
```

This creates `track/my-first-track` branched off `main`, adds a
worktree at `../my-repo-tracks/my-first-track/`, scaffolds
`work/my-first-track/` (README + journal + backlog + handoffs/), and
pushes the new branch to origin. Open the worktree in a new editor
window and work in it.

End of session:

```bash
/track-handoff my-first-track
```

Writes a structured handoff file, updates the journal, commits and
pushes the track branch. **Does not merge into main** — the only
moment that happens is at finish.

When the work is done:

```bash
/track-finish my-first-track
```

Rebases the track on `main`, merges with `--no-ff`, pushes, removes
the worktree, deletes the branch on origin. The track folder
optionally moves to `work/_archive/` if you set
`archive_finished_tracks: true` in `.git-tracks.yaml`.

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

```bash
bash scripts/status.sh        # health-check every live worktree
bash scripts/rescue.sh <slug> # restore a worktree (branch still on origin)
bash scripts/safe-unlock.sh . # safely resolve a stuck .git/index.lock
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
skills/
  track-start/SKILL.md  — /track-start
  track-handoff/SKILL.md — /track-handoff
  track-finish/SKILL.md — /track-finish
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
examples/
  minimal/.git-tracks.yaml — repo with no submodules
  full/.git-tracks.yaml    — repo with submodules + memory index
CHANGELOG.md
LICENSE                  — MIT
```

## License

MIT. See [LICENSE](LICENSE).

## Status

`0.1.0` — initial release. See [CHANGELOG.md](CHANGELOG.md) for known
limitations (notably: `scripts/init-config.sh` and GitHub-PR mode in
`track-finish` are deferred to 0.2.x).
