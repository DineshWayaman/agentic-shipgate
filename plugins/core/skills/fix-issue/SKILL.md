---
name: fix-issue
description: Bug-fix workflow. Read the issue (GitHub number/URL, Jira key, or pasted text), reproduce it with a failing test, fix the root cause, verify, summarize. Usage /core:fix-issue <issue ref or description>
argument-hint: "<#123 | PROJ-45 | URL | description>"
disable-model-invocation: true
---

# Fix issue: $ARGUMENTS

1. **Get the issue.**
   - GitHub number/URL: `gh issue view <n> --comments`
   - Jira key (e.g. PROJ-45): use the Atlassian/Jira MCP tools if connected
   - Otherwise treat the argument as the bug description
   Pull out: expected vs actual behaviour, repro steps, environment, logs/stack traces.
2. **Locate.** Find the code path. For crashes, start from the stack trace's top project frame.
3. **Reproduce with a failing test first.** This is required. Pick the lowest level that reproduces the bug
   (unit > integration > device/e2e). Run it and show that it fails for the reported reason.
   If you can't reproduce it, stop and report what you tried. Don't guess-fix.
4. **Fix the root cause**, not the symptom. Check the same pattern elsewhere in the codebase
   (`grep`) and fix sibling occurrences if they have the same bug.
5. **Verify.** The new test passes, the stop gates pass, and for UI/flow bugs run the stack's verify skill.
6. **Summarize** in this shape (ready to paste into the issue/PR):
   - Root cause (1-2 sentences)
   - Fix
   - Test that proves it (file::test name)
   - Other places checked/fixed
   Suggest `/ship` to open a PR. Don't comment on the issue unless the user asks.
