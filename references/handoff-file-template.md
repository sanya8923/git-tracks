# Handoff file template

> Template for the per-session handoff file at
> `<work_dir>/<slug>/handoffs/<YYYY-MM-DD>-session-handoff-<slug>-vN.md`.
> Used by `track-handoff` Step 3b.

Replace placeholders. The section headers are fixed — don't rename or
reorder them; downstream tools and humans alike look up sections by
header.

---

```markdown
# Session handoff — <Topic in one phrase> (vN)

**Date:** <YYYY-MM-DD>
**Version:** vN
**Track:** `<work_dir>/<slug>/` (worktree `<absolute-path-to-worktree>`)
**Status:** <Phase X of Y — DONE / IN PROGRESS / BLOCKED on Z>
**Previous version:** [`v(N-1)`](<YYYY-MM-DD>-session-handoff-<slug>-v(N-1).md)

---

## TL;DR for the next session

<2-3 sentences. The single most important paragraph in the whole
file. The next session reads this first and decides whether to load
more context.>

---

## What was done in this session

### Created / updated files

| File | What | Size / notes |
|---|---|---|
| ... | ... | ... |

### Key discussions

- <discussion 1: the decision and why>
- <discussion 2>

---

## Key decisions of this session

### 1. <Decision title>

<Was → became, 2-4 lines. Just enough to reconstruct the choice
later without re-running the discussion.>

### 2. <Next decision>

...

---

## Open questions

> About the **current topic**. Wait for an answer in the next session
> or two. **Not deferred topics** — those go to
> [`../backlog.md`](../backlog.md).

1. <question 1>
2. <question 2>

---

## Track backlog

[`../backlog.md`](../backlog.md) — <N> deferred topics, of which
<M> were added in this session.

---

## Next steps

### Variant A (most likely) — <title>

<3-5 lines: what to do, what's the expected outcome, rough effort.>

### Variant B — <title>

<...>

### Variant C — close the session here

<Sometimes the right next step is "don't continue this thread now".
Naming the option explicitly prevents the next session from feeling
forced to push.>

---

## Rules and feedback from this session

- <New rule that came up, why it matters. Goes to memory as feedback
  entry if it's a durable rule.>
- <"Don't do X again" finding.>

---

## Critical files / links

**Primary artifacts of this session:**

- <path to the main deliverable>
- <path to a secondary file>

**Subagent reports on disk (if any fan-out happened):**

- `<work_dir>/<slug>/audits/<YYYY-MM-DD>-<phase>.md`
- ...

**Git state:**

- Branch: `track/<slug>` — <count> commits, pushed to origin.
- Last commit: `<short-sha> <message>`.

---

## One-line context for the next session

> *<The shortest possible re-entry sentence. Often a single phrase
> that names what to do next and where the work lives.>*
```

---

## Sizing guidance

- TL;DR — 2-3 sentences. Hard cap.
- Key decisions — 1-4 entries, 2-4 lines each.
- Next steps — 2-3 variants, A is "most likely", C is "close session
  here" or "wait" or some other passive option.
- Critical files — only paths, no commentary. Commentary belongs in
  the body of "What was done".

If a handoff exceeds ~250 lines, ask whether the session actually
covered enough ground — handoffs that grow that long usually mean the
session should have been broken up into two with a handoff in between.
