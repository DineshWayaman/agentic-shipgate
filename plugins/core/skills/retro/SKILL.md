---
name: retro
description: Weekly retrospective on how Claude and the agentic setup performed. Proposes edits to CLAUDE.md, gates, permissions and skills.
disable-model-invocation: true
---

# Agentic setup retro

Review the last ~7 days:
1. `git log --since="7 days ago" --stat` and any `docs/phase-reports/` written this week.
2. Ask the user (one AskUserQuestion round): what did Claude get wrong repeatedly? What took too long?
   Which permission prompts were annoying?
3. Read CLAUDE.md, `.claude/settings.json`, `.claude/gates.conf`.

Then propose (don't apply until approved):
- **CLAUDE.md:** rules to add for repeated mistakes, and rules to delete that never mattered. Keep it under
  ~100 lines and move long procedures into skills.
- **Gates:** too slow (move a step to phase-complete), or too weak (bugs escaped to review/CI)?
- **Permissions:** safe read-only/test commands to allow (or suggest `/fewer-permission-prompts`).
- **Skills:** any prompt typed 3+ times this week that should become a project skill.

Present a short table: change → why → file. Apply only what the user approves.
