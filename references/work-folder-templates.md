# Track folder templates

> Templates for the three role-files inside `<work_dir>/<slug>/`.
> `track-start` seeds them when creating a new track; `track-handoff`
> uses the same templates if the folder existed before the first
> handoff (rare but possible).

Replace the placeholders `<slug>`, `<YYYY-MM-DD>`, `<TL;DR>`, etc. with
real values. The templates are minimal on purpose — every section
should grow organically as the work progresses, not be over-structured
upfront.

---

## `README.md`

The README is the track's **status page** — what is the work about,
where to start, what's in focus right now. It evolves throughout the
track's life and is rewritten at every handoff (diff-style, not full
rewrite).

```markdown
---
slug: <slug>
status: active
started: <YYYY-MM-DD>
latest_handoff: handoffs/<YYYY-MM-DD>-session-handoff-<slug>-v1.md
---

# <slug>

<2-3 sentences: what this track is about, why it exists.>

## Status

<3-5 lines: where the work stands right now.>

## Entry points

- <link to the most relevant source file / doc>
- <link to a design note, if any>
- <link to the latest handoff>

## Active next steps

- [ ] <concrete next action 1>
- [ ] <concrete next action 2>
- [ ] <concrete next action 3>

## Out of scope

- <topic deliberately excluded from this track, with a 1-line reason>
```

---

## `journal.md`

The journal is an **append-only** session log. New entries go on top
(most recent first). Each entry is short — the long form lives in the
session's handoff file.

```markdown
# <slug> — journal

## <YYYY-MM-DD> — <one-phrase session title>

**Goal:** <why this session>

**Delta:**
- <key change 1>
- <key change 2>

**What was NOT done:** <if worth mentioning, else omit>

**Open for next session:** <1-3 items>

**Handoff:** [`<filename>`](handoffs/<filename>.md)

---
```

When `track-start` seeds an empty journal, the first entry just says
"track started — see handoffs/v1 for the full kickoff". Don't write a
fake delta on day one.

---

## `backlog.md`

The backlog is the canonical slot for **deferred topics** — thoughts
that came up during the work, deserve their own thinking session some
day, but are not blockers and not next steps. Created empty if no
deferred topics exist yet; the slot must still be present.

```markdown
# <slug> — backlog

> Deferred topics surfaced during the work. Not blockers, not next
> steps. Each entry waits for a trigger before being promoted to an
> active session.

<!-- Entries go below, newest on top. Format per entry:

## P{2|3} <Topic title in one phrase>

<2-3 lines of context: when it came up, why interesting.>

**Trigger:** <a concrete event or condition that means "now it's
time to think about this seriously".>

**Source:** [handoff vN](handoffs/<filename>.md) (optional)

-->
```

Priorities:

- **P2** — likely useful within 1-3 months; don't lose it.
- **P3** — "some day", no clear trigger. Candidate for cleanup at the
  next backlog review (~6 months).

A backlog entry **without a Trigger line** is incomplete — the trigger
is what makes the difference between a useful entry and a permanent
TODO. If you can't name a trigger, the topic probably doesn't belong
in the backlog yet.
