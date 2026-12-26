# `.git-tracks.yaml` — configuration schema

> Reference for the per-repo configuration file consumed by `track-start`,
> `track-handoff`, `track-finish`, and the helper scripts in `scripts/`.
> The file is optional — without it, the skills run on built-in defaults
> and assume no submodules and no memory index. Add only the keys you
> need to override.

---

## 1. Location and format

The file lives at the **superproject root** as `.git-tracks.yaml`. It's
plain YAML, no `$schema` header, no anchors. The skills parse it
permissively: unknown keys are ignored (forward compatibility); missing
keys fall back to defaults.

Scripts under `scripts/` do not parse YAML directly — they read the
same configuration from `GIT_TRACKS_*` environment variables (§4). The
skills are responsible for translating YAML → env vars when they shell
out, either by sourcing a helper or by inlining `export` lines in the
session.

---

## 2. Top-level fields

| Field | Type | Default | Meaning |
|---|---|---|---|
| `main_branch` | string | `main` | Integration branch. Tracks branch off it and merge back into it at `track-finish`. |
| `worktree_root` | path | `<repo-parent>/<repo>-tracks` | Where track worktrees live. Sibling of the repo by default. Absolute or relative to repo root. |
| `work_dir` | path | `work` | Folder inside each worktree that holds track status files (`<slug>/README.md`, `<slug>/handoffs/`). |
| `categories` | string[] | unset (no constraint) | If set, every slug must start with one of these prefixes (e.g. `infra-`, `platform-`). Skills reject slugs that don't match. |
| `submodules` | object[] | `[]` | Submodule contract. See [`submodules.md`](submodules.md) for full semantics. Schema in §3. |
| `memory_index` | object | `{enabled: false}` | Optional external "active tracks" index file. Schema in §4. |
| `archive_finished_tracks` | boolean | `false` | If true, `track-finish` moves the closed track's folder to `<work_dir>/_archive/<slug>/` instead of leaving it in place. |
| `conflict_auto_resolve_theirs` | string[] | `[]` | Glob patterns whose merge/rebase conflicts may be auto-resolved with `--theirs`. Reserve for regenerated artifacts (`*.lock`, `health/*.json`). Hand-maintained files must NOT appear here. |

---

## 3. `submodules` schema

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

| Field | Required | Meaning |
|---|---|---|
| `path` | yes | Submodule path relative to the superproject root. |
| `default_branch` | recommended | Branch the submodule should sit on in every worktree. If omitted, `track-start` leaves the submodule on whatever the superproject pointer references. |
| `push_strategy` | optional | `independent` / `pointer-only` / omitted. See [`submodules.md`](submodules.md) §2 for the full matrix. |

---

## 4. `memory_index` schema

The memory index is an external markdown file (typically an LLM agent's
"active tracks" listing) that the lifecycle skills can optionally
maintain. Without it, none of the skills touch any external file
outside the repo.

`track-start` adds the track's line and `track-finish` removes it;
`track-handoff` leaves the index alone. If you point it at Claude Code's own
auto memory, all worktrees of one repository already share that directory, and
only the first 200 lines or 25 KB of `MEMORY.md` load at session start.

```yaml
memory_index:
  enabled: true
  path: ~/.claude/projects/<project>/memory/MEMORY.md
  locking: true
  paused_path: ~/notes/paused-tracks.md   # optional
```

| Field | Required | Default | Meaning |
|---|---|---|---|
| `enabled` | yes | `false` | Master switch. If false, all the memory-index logic across skills is skipped. |
| `path` | when enabled | — | Absolute path (or `~/`-relative) to the index file. The skills add naked links under a `## Active tracks` section here. |
| `locking` | recommended | `false` | If true, every read-modify-write of the index file is wrapped in a directory-based lock (atomic `mkdir`, see [`concepts.md`](concepts.md) §"Memory index write-lock"). Required if you ever run two LLM sessions in parallel against the same index. |
| `paused_path` | optional | unset | Where paused tracks are listed if your workflow distinguishes paused from active. `track-finish` removes the slug from this file too. |

---

## 5. Environment variable overrides

Scripts read configuration from env vars rather than parsing YAML. The
skills are expected to export these before invoking the scripts (in a
future helper this will be automated). Env vars also override the YAML
when both are present — useful for one-off operations from a different
checkout.

| Env var | YAML equivalent | Used by |
|---|---|---|
| `GIT_TRACKS_ROOT` | (computed: first entry of `git worktree list`) | `status.sh`, `rescue.sh` |
| `GIT_TRACKS_WORKTREE_ROOT` | `worktree_root` | `status.sh`, `rescue.sh` |
| `GIT_TRACKS_MAIN_BRANCH` | `main_branch` | `status.sh` |
| `GIT_TRACKS_SUBMODULES` | `submodules[].path[:default_branch]` (CSV) | `status.sh`, `rescue.sh` |
| `GIT_TRACKS_MEMORY_INDEX` | `memory_index.path` | `status.sh` |
| `GIT_TRACKS_MEMORY_LOCK` | (derived from `memory_index.path`) | the lock snippet in `concepts.md` |

Format of `GIT_TRACKS_SUBMODULES`: comma-separated `path` or
`path:branch` entries. If `branch` is omitted, scripts fall back to
`GIT_TRACKS_MAIN_BRANCH` (default `main`).

```bash
export GIT_TRACKS_SUBMODULES="vendor/shared-lib:main,third-party/docs:stable"
```

`push_strategy` is **not** exposed via env vars — scripts only need to
know what to fast-forward, not what to push. The push-strategy decision
lives in the YAML and is honored by the skills.

---

## 6. Precedence

For any single setting:

1. Environment variable (highest — wins for the current invocation).
2. `.git-tracks.yaml` value.
3. Built-in default (lowest).

Skills should resolve YAML → env vars at the start of each session
once, not per-script. This keeps the precedence stable across all the
scripts called during the session.

---

## 7. Minimal example — repo with no submodules

```yaml
# .git-tracks.yaml
main_branch: main
worktree_root: ../my-repo-tracks
```

That's enough — no submodules, no memory index, no category constraint.
Defaults fill the rest.

---

## 8. Full example — repo with two submodules and a memory index

```yaml
# .git-tracks.yaml
main_branch: main
worktree_root: ~/work/my-repo-tracks
work_dir: work
categories:
  - infra
  - platform
  - product

submodules:
  - path: vendor/shared-lib
    default_branch: main
    push_strategy: independent
  - path: third-party/docs
    default_branch: stable
    push_strategy: pointer-only

memory_index:
  enabled: true
  path: ~/.config/llm-memory/MEMORY.md
  locking: true

archive_finished_tracks: true

conflict_auto_resolve_theirs:
  - "**/registry/health/*.json"
  - "**/*.lock"
```

Use this as a template — copy, trim down to what you actually need.

---

## 9. What is NOT configurable

Some choices are baked into the model on purpose, to keep the contract
across consumers stable:

- The branch name format is always `track/<slug>`. Not configurable.
- The pointer-commit guard ([`submodules.md`](submodules.md) §3) is
  mandatory whenever `push_strategy: independent` is in effect. There
  is no opt-out.
- `track-finish` merges with `--no-ff` (visible merge boundary). No
  fast-forward mode.
- Slugs are kebab-case (`[a-z0-9-]+`), no version suffix. Not
  configurable.

If you need to change any of these, the right move is a discussion in
the plugin's changelog process, not a per-repo override.
