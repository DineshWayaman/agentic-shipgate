---
name: new-feature
description: Spec-first feature workflow. Interview, written spec, plan, test-first implementation, verification on device/browser. Usage /core:new-feature <short description>
argument-hint: "<feature description>"
disable-model-invocation: true
---

# New feature: $ARGUMENTS

Work through these stages in order. Stop at the marked checkpoints for the user.

1. **Understand.** Read CLAUDE.md and the code areas this feature touches. Find similar existing
   features and follow their patterns.
2. **Interview.** Ask the user the questions needed to make the spec unambiguous (use the
   AskUserQuestion tool, at most 4 questions per round, 2 rounds max): edge cases, error states,
   empty/loading states, permissions/auth, offline behaviour, analytics, acceptance criteria.
   Skip questions the code already answers.
3. **Spec.** Write `docs/specs/<kebab-name>.md`: goal, user stories, acceptance criteria (testable),
   UI states, API/data changes, out of scope.
4. **Plan.** List the files to create or modify, the tests to write (unit + device/e2e/integration), and
   the risks. ✋ **Checkpoint: show the plan and wait for approval.**
5. **Implement test-first.** For each acceptance criterion: write the failing test, implement, and make
   it pass. Keep commits logical (but don't commit unless the user asks).
6. **Verify.** Run the stack's verify skill (`android:device-verify`, `flutter:device-verify`,
   `nextjs:e2e-verify` or `backend:integration-verify`), or delegate to the stack's test-runner agent.
   Add the E2E flow or spec for this feature if one doesn't exist.
7. **Summarize.** Acceptance criteria → test that proves each one, what was verified on
   device/browser, and anything left open. Suggest `/ship` if the user wants a PR.
