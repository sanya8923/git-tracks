---
name: track-handoff
description: >
  Mid-track session save. Writes a handoff file under
  `<work_dir>/<slug>/handoffs/`, refreshes the track's README + journal +
  backlog, commits and pushes the `track/<slug>` branch (and any submodule
  changes per `.git-tracks.yaml`), optionally updates the active-tracks
  memory index. NO merge into the integration branch — that's
  `track-finish` only. Triggers: "/track-handoff", "save handoff",
  "session handoff", "сделай handoff", "подготовь handoff", "сохрани
  контекст для следующей сессии". Argument: <slug> (optional; inferred
  from current worktree if omitted).
---

# track-handoff

Skill for **passing context** from one work session to the next on the
same track. The full lifecycle model lives in
[`concepts.md`](../../references/concepts.md) and
[`lifecycle.md`](../../references/lifecycle.md). This skill implements
**Step 3 — HANDOFF** of the lifecycle.

The track folder has three role-files plus a handoff archive:

- `README.md` — status, entry points, **what is in focus right now**
  (active next steps).
- `journal.md` — session-by-session log, deltas, facts.
- `backlog.md` — **deferred topics for this track**: surfaced during
  the work, need their own thinking session some day, NOT blockers.
- `handoffs/` — full handoff files, one per session.

## When to use

- End of a work session on a track, you want to resume later without
  losing context.
- A big session is near the context limit / about to be compacted —
  freeze state before that happens.
- Handing the work off to another LLM / another machine.

## When NOT to use

- A single small step, no architectural decisions — an empty handoff
  is useless.
- The track is being closed for good — use `track-finish` instead.

---

## Step 0 — Resolve the slug

`/track-handoff <slug>`. Validate:
- kebab-case (`[a-z0-9-]+`);
- no version suffix (`vN`).

If `.git-tracks.yaml` declares `categories`, the slug must start with one
of them.

If the argument is missing — try to infer:

1. **Inside a track worktree?** If `git branch --show-current` returns
   `track/<X>`, use `<X>` as the slug. This is the most reliable signal.
2. **Edited files in `<work_dir>/<X>/` this session** → use `<X>`.
3. **Otherwise** — ask one line: "Which track? Format: `<slug>`."

---

## Step 1 — Determine the version

```bash
ls "$WORK_DIR/<slug>/handoffs/"*-session-handoff-<slug>-v*.md 2>/dev/null
```

- No track folder or no `handoffs/` → `v1`.
- Existing files → find max `vN`, use `v(N+1)`.

Date in the filename = today's date. Don't reuse a date from existing
files.

---

## Step 2 — Analyse the session

Form (mentally, no external tools):

- **TL;DR** — 2-3 sentences for the next session: where we stopped, what
  is critical to know first.
- **What was done** — list of created/updated files + key discussions.
- **Architectural decisions** — concrete "was → became", 1-2 lines each.
- **Open questions** — what waits for an answer **on the current topic**.
  These are active next steps.
- **Next steps** — 2-3 options for the next session, in order of likely
  usefulness.
- **Rules and feedback** — new "don't do X", "always do Y" from this
  session.
- **Deferred topics (backlog candidates)** — thoughts that came up
  during the session, deserve their own thinking session some day, but
  **not blockers** and **not next steps**. They go into `backlog.md`
  (see Step 3d), NOT into "Open questions" of the handoff.

**Difference "open questions" vs "backlog":**
- Open question — about the **current topic**, waits for action in the
  next session or two.
- Backlog entry — about a **topic needing a separate session some day**,
  waits for a trigger. Without a trigger, it just sleeps.
- When in doubt, put it in backlog. Easier to promote later than to
  carry a "hanging" open question for months.

If the session is too short or has no results — ask: "Are you sure you
need a handoff? Session doesn't look rich." Don't produce empty
handoffs.

---

## Step 2b — Subagent reports on disk (rule C1)

If the session ran a **fan-out** (several reviewer/researcher subagents
producing reports of 200-500 lines each), those reports are ephemeral —
they live in the chat reply and are lost on compaction or in the next
session, and a handoff cannot hold the full body.

[`concepts.md`](../../references/concepts.md) rule 6: every such
subagent saves its full report to
`<work_dir>/<slug>/audits/YYYY-MM-DD-<phase>.md` via Write BEFORE
returning, and **the orchestrator verifies the file after return** and
writes a fallback if the subagent didn't.

`track-handoff` is the last chance to catch this before losing context:

1. Detect if the session had a fan-out with subagent reports. If not —
   skip this step.
2. Check `audits/` for today's files:
   ```bash
   ls "$WORK_DIR/<slug>/audits/$(date +%Y-%m-%d)-"*.md 2>/dev/null
   ```
3. **Expected-files checklist.** Every fan-out report should have a
   file. If missing:
   - The orchestrator **writes a fallback** from the chat output it has
     (Write into the same path) BEFORE creating the handoff.
   - If the content is already lost (compaction ate the chat) — record
     an explicit warning in the handoff: "subagent report
     `<phase>` lost; that phase will need to be re-run."
4. In the handoff (Step 3b) under "Critical files / links", list every
   `audits/*.md` created — so the next session reads them instead of
   re-running the expensive phase.

---

## Step 3a — Create or update the track folder

**Track root:** `<work_dir>/<slug>/`

### If the folder does not exist

Create the structure:

```
<work_dir>/<slug>/
├── README.md
├── journal.md
├── backlog.md
└── handoffs/
```

`backlog.md` is created **empty** from the template (Step 3d) even if
no deferred topics surfaced — the canonical slot must exist.

See [`work-folder-templates.md`](../../references/work-folder-templates.md)
for the README / journal / backlog templates.

### If the folder already exists

- **README.md** — update the `latest_handoff` frontmatter field to the
  new path, update the "Status" section (3-5 lines), add new "Entry
  points" if any appeared. Don't rewrite the whole file — diff-style.
- **journal.md** — **prepend a new entry** at the top:

  ```markdown
  ## YYYY-MM-DD — <one phrase about the session>

  **Goal:** <why this session>

  **Delta:**
  - <key change 1>
  - <key change 2>

  **What was NOT done:** <if worth mentioning>

  **Open for next session:** <1-3 items>

  **Handoff:** [`<name>`](handoffs/<name>.md)

  ---
  ```

---

## Step 3b — Create the handoff file

**Path:** `<work_dir>/<slug>/handoffs/YYYY-MM-DD-session-handoff-<slug>-vN.md`

See [`handoff-file-template.md`](../../references/handoff-file-template.md)
for the full template. The fixed sections are:

1. TL;DR for the next session (2-3 sentences)
2. What was done — files + discussions
3. Key decisions of this session
4. Open questions (current topic; deferred → backlog.md)
5. Backlog of the track — pointer + what was added this session
6. Next steps — Variants A/B/C
7. Rules and feedback
8. Critical files / links (including any `audits/*.md`)
9. One-line context for the next session

---

## Step 3d — `backlog.md` of the track

Every track has a canonical `<work_dir>/<slug>/backlog.md` for **deferred
topics** — thoughts that came up during the work, deserve their own
thinking session some day, but are not blockers. This file is the only
place for "came up, not now". Open questions in the README and in
handoffs only cover the current focus.

### 3d.1 — Create `backlog.md` if missing

When creating the track folder in Step 3a, also create `backlog.md` from
the template — even if there are no deferred topics yet. The canonical
slot must exist.

If the folder exists already but `backlog.md` does not — create it from
the template.

### 3d.2 — Record new deferred topics from this session

For every backlog candidate found in Step 2, append an entry to
`backlog.md`. Format:

```markdown
## P{2|3} <Topic title in one phrase>

<2-3 lines of context: when it came up, in which discussion, why
interesting.>

**Trigger:** <a concrete event or condition that means "now it's
time to think about this seriously".>

**Source:** [handoff vN](handoffs/YYYY-MM-DD-session-handoff-<slug>-vN.md) (optional)
```

Priorities:
- **P2** — likely useful in the foreseeable future (1-3 months); don't
  forget.
- **P3** — "some day", no clear trigger. Candidate for removal at the
  next backlog review (~6 months).

Order is free; **new entries on top** (like the journal). Optional
grouping under sub-headings (`## By screenshot tool`, `## By theory`) is
fine.

### Forbidden

- Don't create `backlog.md` with extra sections "for structure" — an
  empty template is enough.
- Don't duplicate an item between the README's "Next steps" and the
  backlog — an item has one place.
- Don't reshape the README silently — any migration of existing
  sections goes through an explicit `ask`.

---

## Step 4 — Update the memory index (optional)

Only if `memory_index.enabled: true` in `.git-tracks.yaml`. Take the
write-lock (see [`concepts.md`](../../references/concepts.md) §"Memory
index write-lock") for
the entire read-modify-write of the index file.

### Format

A **naked link to the track's README**. No version, no status, no date,
no description — anything beyond the link belongs to the README.

```markdown
- [<slug>](<absolute-path-to>/<work_dir>/<slug>/README.md)
```

The `## Active tracks` section is a **flat list** of `status: active`
tracks only. No sub-headings like `### Active` / `### Paused` /
`### Finished` — paused tracks go to a separate `_index-paused.md`
file (if you use one), finished tracks disappear from the index
entirely (`track-finish` removes them).

### If the section exists and already has the line

Do nothing — the link is naked, so it doesn't change. Track status is
updated in the track's README, not in the memory index.

### If the section exists but no line for this track

Append the naked link.

### If the section does not exist

Create it.

### Forbidden

- Don't create `<slug>_active.md` overlay files in memory. The track
  folder IS the per-track state — the memory index is just a pointer.

Release the lock when done.

---

## Step 5 — Git operations

`track-handoff` has two modes:

- **In a track worktree** (current branch is `track/<slug>`) → the
  skill auto-commits and auto-pushes the track branch (this step).
- **Not in a track worktree** → the skill writes the handoff file and
  updates the memory index, but does NOT touch git. The user commits
  manually.

Option `--no-commit` disables Step 5 even in worktree mode.

### 5.0 — Detect the mode

```bash
git rev-parse --show-toplevel
git rev-parse --abbrev-ref HEAD
git rev-parse --verify "track/<slug>" 2>/dev/null
```

- Current branch = `track/<slug>` → worktree mode. Continue.
- Branch `track/<slug>` exists but we're not in its worktree → STOP
  and ask the user to `cd` into the worktree and re-run. Don't
  auto-switch.
- Branch does not exist → non-worktree mode. Skip Step 5, go to Step 6.

### 5.1 — Submodule sync

For every submodule declared with `push_strategy: independent` in
`.git-tracks.yaml`:

1. Switch the submodule to its `default_branch`.
2. Reject untracked files and any rebase/merge-in-progress (don't blind
   `git add .`).
3. Stage and commit any local edits.
4. Fast-forward / rebase against `origin/<default_branch>`.
5. Push to origin.
6. **Apply the pointer-commit guard:** only stage the submodule pointer
   in the superproject if the submodule HEAD is provably reachable from
   `origin/<default_branch>`. Otherwise the superproject would reference
   a commit that doesn't exist anywhere except your machine — and
   anyone restoring the worktree elsewhere breaks immediately.

The exact recipe lives in
[`submodules.md`](../../references/submodules.md) — including the full
shell snippet for the pointer-commit guard. The handoff skill MUST
call into that recipe; the guard is mandatory, not optional.

For submodules with `push_strategy: pointer-only` (commit the gitlink
in the superproject but don't push the submodule itself), skip 4-5.

For submodules with no `push_strategy` declared, don't touch them.

Conflicts during submodule rebase — STOP, ask the user to resolve
manually. Auto-resolve `--theirs` is allowed only for files matching
`conflict_auto_resolve_theirs` in `.git-tracks.yaml` (typically
regenerated files like `*.lock` or `health/*.json`).

### 5.2 — Commit on the track branch

```bash
git add "$WORK_DIR/<slug>/"
# Submodule pointers are already staged by 5.1 (under the guard).
# Plus any product files the session edited — pick them by context.
git status --porcelain   # show the user what will be committed
git commit -m "[<slug>] handoff vN

<TL;DR from the handoff file, 1-2 lines>
"
```

If a pre-commit hook fails — fix the underlying issue and retry. Do
NOT use `--no-verify` without explicit user permission.

### 5.3 — Push the track branch

```bash
git push origin "track/<slug>"
```

If push is rejected (non-ff on origin — someone else pushed to the
same track branch, which shouldn't normally happen):

```bash
git fetch origin "track/<slug>"
git rebase "origin/track/<slug>"
git push origin "track/<slug>"
```

If the rebase conflicts — STOP, ask the user to resolve.

### 5.4 — No merge into the integration branch

`track-handoff` never merges into `<main_branch>`. The track lives in
its own branch for its entire lifecycle; the only merge happens at
`track-finish`. This keeps `<main_branch>` clean of half-finished
states, makes track abandonment a single `branch -D`, and lets
hand-maintained registries / configs resolve their conflicts once (at
finish) instead of on every handoff.

If you need fresh `<main_branch>` history inside the track (e.g. a long
session while other tracks moved fast), do it manually:
`git fetch origin <main_branch> && git rebase origin/<main_branch>`.
This skill does not automate that.

### 5.5 — Stuck `.git/index.lock`

If git fails with `Unable to create '.git/index.lock': File exists` at
any point — don't blind `rm`. Use the bundled helper:

```bash
bash scripts/safe-unlock.sh .
```

It retries with backoff, then checks `lsof`/`fuser` for live holders,
and only `mv`s the lock to `.stale.<ts>` (reversible) if it's
demonstrably orphaned (age ≥ 60s and no live holder). See
[`safe-unlock.md`](../../references/safe-unlock.md) for the contract.

---

## Step 6 — Final report

After the work is done, report briefly. **The git line depends on the
mode:** in worktree mode Step 5 already committed and pushed — the
report must reflect that, not say "remember to commit" (that would
contradict reality). In non-worktree or `--no-commit` mode Step 5 was
skipped — then a manual-commit reminder is appropriate.

### Worktree mode (Step 5 executed)

```
Done.

📁 Track: <work_dir>/<slug>/ (created / updated)
📄 Handoff: <work_dir>/<slug>/handoffs/YYYY-MM-DD-session-handoff-<slug>-vN.md
📝 Journal: entry added
📑 Memory index: refreshed (if enabled)
✅ Git: committed and pushed to track/<slug> (<short-sha>).
   Submodules: <synced / NOT synced — list status per submodule>.
   Merge into <main_branch> — at track-finish.

Next session — open the handoff file, context picks up.
```

### Non-worktree / `--no-commit` mode (Step 5 skipped)

```
Done.

📁 Track: <work_dir>/<slug>/ (created / updated)
📄 Handoff: ...
📝 Journal: entry added
📑 Memory index: refreshed (if enabled)

Next session — open the handoff file, context picks up.
⚠️ Git: this mode does not commit — commit and push manually.
```

Don't restate the handoff body (it's already in the file). Just give
paths.

---

## Execution checklist

- [ ] Slug resolved (from argument / context / asked).
- [ ] Version computed correctly (from existing `handoffs/`).
- [ ] Track folder created or updated (README + journal).
- [ ] Handoff file created at `<work_dir>/<slug>/handoffs/…vN.md`.
- [ ] **(C1) If the session had a fan-out — every subagent report
      lives at `audits/YYYY-MM-DD-*.md`; missing ones the orchestrator
      wrote as fallback (or recorded a "lost" warning). Paths listed in
      "Critical files".**
- [ ] `backlog.md` exists. Deferred topics from this session went there
      (not into "Open questions").
- [ ] Memory index refreshed (if enabled): a naked link to the README,
      no version / status / date hooks. Flat list under `## Active tracks`.
- [ ] **(worktree mode)** Step 5 done: commit on track branch with
      `[<slug>]` prefix + push. **No merge into the integration
      branch** — that's `track-finish`. OR non-worktree mode — Step 5
      skipped consciously. OR `--no-commit`.
- [ ] Final report is short, only paths.

---

## Edge cases

- **Several tracks in one session** → one handoff per track, run
  sequentially. Ask which one first.
- **Discussion-only session, no files** → you can still make a handoff
  if there were architectural decisions. If nothing — ask again.
- **A file with the same path already exists** (shouldn't happen with
  correct numbering) → increment again, notify the user.
- **`work/<slug>/handoffs/` folder missing** → `mkdir -p`.
- **`git worktree` errors with "another git process seems to be
  running"** → see Step 5.5.

---

## Boundary with the other plugin skills

- **`track-start`** — creates the track (branch + worktree). Step 5
  of this skill only runs if the track was started that way.
- **`track-finish`** — closes the track (rebase + merge + remove
  worktree).
- **`concepts.md`** — single source of truth for the rules; if a rule
  here conflicts with concepts, fix concepts first.
