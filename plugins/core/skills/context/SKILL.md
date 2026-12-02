---
name: context
description: Project memory in project_context.md. Read it BEFORE starting a feature, bug fix or refactor to learn past decisions and why things are the way they are; read it when the user asks what was done before, why something was built a certain way, or what is next. Update it after finishing work (the Stop hook asks for this). Also used for "/core:context" to show or tidy the file.
argument-hint: "[show | tidy]"
---

# Project memory: `project_context.md`

`project_context.md` at the project root is the project's shared memory, for you (Claude), for future
Claude sessions, and for the people on the team. The core plugin loads its "Current state" into every new
session and asks you to add an entry whenever you change project files.

## When to READ it
- Before starting a feature, bug fix, refactor or dependency change: look for past decisions, rejected
  approaches and known issues in the area you are touching. Follow earlier decisions unless the user says otherwise.
- When the user asks "what did we do…", "why is X like this…", "where were we…", "what's next…".
- When something looks odd or inconsistent: check whether it was a deliberate decision before "fixing" it.
Search it with Grep for the feature, file or keyword. Don't read the whole file every time.

## When to WRITE it
After any work that changed project files: when the Stop hook asks, or before you finish.
Answering questions or reading code without changes does not need an entry.

## Format (create the file with exactly this structure if it doesn't exist)

```markdown
# Project context

> Project memory kept by Claude Code (agentic-shipgate). Newest log entries first.
> Read "Current state" first. Never put secrets, keys or personal data here.

## Current state
- **Project:** <one line: what it is, stack>
- **Done:** <main features that work>
- **In progress:** <what is half-done, or "nothing">
- **Next:** <the next planned steps>
- **Key decisions:** <the decisions that still matter, each with a short reason>
- **Known issues:** <bugs, limits, tech debt>

## Log

### YYYY-MM-DD: <short title of the work>
- **What:** <what changed, 1-2 lines>
- **Why:** <the reason or request>
- **Files:** <main files, comma-separated>
- **Decisions:** <choices made and why, or "none">
- **Next:** <follow-ups, or "none">
```

## Rules
- New entries go at the **top** of `## Log`. One entry per task, not per file.
- Keep entries short (5 bullets, about one line each). Write facts, not marketing.
- Refresh `## Current state` whenever it is no longer true. It must always describe the project as it is now.
- If a later change reverses an earlier decision, say so in the new entry ("replaces the 2026-11-02 decision…").
- **Tidy** when `## Log` has more than about 30 entries: merge the oldest entries into one
  `### Earlier history (summary)` entry at the bottom. Keep every decision that still matters.
- Never include secrets, tokens, passwords, customer data or personal data.

## `/core:context` arguments
- `show` or no argument: summarise the Current state and the last 5 entries for the user.
- `tidy`: apply the tidy rule now and show what was merged.
