# Changelog

All notable changes to the `git-tracks` Claude Code plugin will be
documented in this file. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.2.0]

### Fixed

- The plugin can be installed: the repo now has its own
  `.claude-plugin/marketplace.json`. The install line in the 0.1.0 README
  ended in "not found in any configured marketplace".
- Skills call the bundled scripts through `${CLAUDE_PLUGIN_ROOT}`. In 0.1.0
  they pointed at `scripts/` in the user's own repo, where nothing exists.
- `track-start` and `track-finish` define the shell variables they use
  (`MAIN_CHECKOUT`, `WORKTREE_ROOT` and others).
- `status.sh` and `rescue.sh` find the main checkout when run from inside a
  track's worktree. `status.sh` no longer skips worktrees whose path has a
  space.
- `track-finish` leaves a worktree entered with `EnterWorktree` before it
  merges: Claude Code blocks git in the main checkout until then.
- `lifecycle.md` no longer contradicts `track-start` about dirty working
  trees and switching the main checkout.
- Commands in the README carry the plugin prefix, as in
  `/git-tracks:track-handoff`.

### Changed

- `track-handoff` is about a fifth of its former length: handoff file,
  README, commit, report. The file is about 25 lines instead of nine fixed
  sections.
- When the context window fills up, the advice is `/compact`, not a handoff.
- The handoff report ends with a ready phrase for starting the next session.

### Removed

- `journal.md` and `backlog.md` as required files. Existing ones are left
  alone.
- `track-handoff` no longer updates the memory index, checks subagent
  reports, or takes `--no-commit`.
- The "Phase 0 cwd-guard" snippet in `concepts.md`: no skill used it.

### Known limitations

- No GitHub pull-request mode for `track-finish`: it merges locally and
  pushes.
- Scripts read `GIT_TRACKS_*` environment variables, not `.git-tracks.yaml`.

## [0.1.0] — initial release

### Added

- Three Claude Code skills: `track-start`, `track-handoff`,
  `track-finish` — implementing the branch-and-worktree-per-track
  lifecycle.
- Helper scripts: `scripts/status.sh` (health-check all live
  worktrees), `scripts/rescue.sh` (restore a lost worktree from
  `origin`), `scripts/safe-unlock.sh` (safely resolve a stuck
  `.git/index.lock`).
- Reference docs in `references/`: `concepts.md` (SSOT for the rules),
  `lifecycle.md` (full procedure), `submodules.md` (pointer-commit
  guard and full submodule contract), `config-schema.md`
  (`.git-tracks.yaml` schema + env var overrides), `safe-unlock.md`
  (helper contract), `work-folder-templates.md` (README / journal /
  backlog templates), `handoff-file-template.md` (handoff file
  template).
- Minimal and full example configurations under `examples/`.
- Opt-in memory-index integration: `track-start` / `track-handoff` /
  `track-finish` can maintain an external "active tracks" list under
  a directory-based write-lock when `memory_index.enabled: true` in
  `.git-tracks.yaml`.
- Opt-in submodule contract with the mandatory pointer-commit guard
  (`push_strategy: independent` / `pointer-only` / omitted).

### Known limitations (deferred to 0.2.x)

- `scripts/init-config.sh` (YAML → env vars helper) is not yet
  bundled. Scripts work via `GIT_TRACKS_*` env vars; the skills are
  responsible for translating YAML to env vars during a session.
- No GitHub-PR mode for `track-finish` (current behavior is local
  rebase + merge + push). PR-mode is a planned 0.2.x addition.
- No `track-pause` / `track-resume` lifecycle. Pausing is currently
  done by stopping work; the memory-index `paused_path` field is
  hand-maintained.
