# Track folder template

`track-start` creates `<work_dir>/<slug>/README.md`. `track-handoff` updates
it and adds files under `handoffs/`. Nothing else is required: session
history is in `git log -- <work_dir>/<slug>`, deferred topics are in the
project's issue tracker.

```markdown
---
slug: <slug>
status: active
started: YYYY-MM-DD
updated: YYYY-MM-DD
latest_handoff:
---

# <track title>

<2 or 3 sentences: what this track is about and when it is done.>

## Status

<Up to 5 lines: where the work stands. Rewritten at every handoff.>

## Entry points

- <the most relevant source file, doc or issue>

## Out of scope

- <what this track deliberately leaves out, and why>
```

Tracks started with version 0.1 also have `journal.md` and `backlog.md`.
They can stay; the skills no longer write to them.
