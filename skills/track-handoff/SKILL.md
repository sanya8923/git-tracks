---
name: track-handoff
description: >
  Save a track at the end of a work session: write a short handoff file,
  update the track's README, commit and push the `track/<slug>` branch.
  Never merges (that is `track-finish`). Triggers: "/track-handoff",
  "save handoff", "session handoff", "сделай handoff", "подготовь handoff",
  "сохрани контекст для следующей сессии". Argument: <slug> (optional,
  taken from the current branch).
argument-hint: "[slug]"
---

# track-handoff

Leaves enough in git for another session, person or machine to continue
the track. Four steps: file, README, commit, report.

**Not needed when:**

- the context window is filling up but the work goes on: use `/compact`;
- the same person continues on the same machine and the conversation is
  enough: use `claude --resume`;
- the track is done: use `track-finish`.

## 1. Settings and slug

Defaults, overridden by `.git-tracks.yaml` at the repo root if it exists
([schema](../../references/config-schema.md)):

```bash
MAIN_CHECKOUT="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
MAIN_BRANCH=main
WORK_DIR=work
WORKTREE_ROOT="${MAIN_CHECKOUT}-tracks"
```

Shell variables do not survive between Bash calls. Set them again at the
top of every call that uses them.

The slug is the argument, or `<X>` when the current branch is `track/<X>`.
Otherwise ask one line: "Which track?" If `track/<slug>` exists but this is
not its worktree, work in `$WORKTREE_ROOT/<slug>`; do not switch branches in
the main checkout.

## 2. Handoff file

`$WORK_DIR/<slug>/handoffs/YYYY-MM-DD-session-handoff-<slug>-vN.md`, where
`vN` is the highest existing number plus one. Use the
[template](../../references/handoff-file-template.md) and stay within about
25 lines.

- Write only what you verified this session, and say how. Mark the rest
  "not verified".
- Link to files, commits and issues instead of retelling them.
- Never write secrets, tokens or passwords: the file goes to git.
- Do not edit earlier handoff files.

## 3. Track README

In `$WORK_DIR/<slug>/README.md` set `latest_handoff` and `updated`, and
rewrite the "Status" section (5 lines at most) instead of adding to it. No
README yet: create it from the
[template](../../references/work-folder-templates.md).

Unfinished work that is not a next step belongs in the project's issue
tracker. Put only its link in the handoff. If the track already has a
`journal.md` or `backlog.md` from version 0.1, leave them as they are.

## 4. Commit and push

Only on `track/<slug>`. Anywhere else, write the files, skip this step and
say so in the report.

1. **Submodules.** Only if `.git-tracks.yaml` declares some: follow
   [submodules.md](../../references/submodules.md) §4. The pointer-commit
   guard there is mandatory.
2. **Commit.** Stage your files by name (the track folder plus what this
   session changed), show `git status --short`, then
   `git commit -m "[<slug>] handoff vN"`. A failing hook gets fixed, not
   skipped.
3. **Push.** `git push -u origin "track/<slug>"`. If it is rejected, fetch and
   rebase onto `origin/track/<slug>`, then push again. On a conflict, stop
   and ask. No force push.

If git reports that `index.lock` exists, do not delete it. Run
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/safe-unlock.sh" .`

## Report

Four lines: path to the handoff file; commit and whether the push went
through; what is still open and on whom; the phrase to start the next session
with ("Continue track `<slug>`, read `<path to handoff>`").
