# Changelog

All notable changes to the `git-tracks` Claude Code plugin will be
documented in this file. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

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
