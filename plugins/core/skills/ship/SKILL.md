---
name: ship
description: Branch, commit, push, open a PR, fix CI failures. Never merges.
argument-hint: "[draft] [base:<branch>] [notes for the PR]"
disable-model-invocation: true
---

# Ship: from finished work to a pull request

Arguments: `$ARGUMENTS`. `draft` opens a draft PR. `base:<branch>` sets the target branch. Any other text
is extra context for the PR description.

## Hard rules
- **Never merge, approve, close or force-push.** Never push directly to the default branch.
- **Never use `--no-verify`** or skip hooks unless the user explicitly says so in this conversation.
- Never stage secrets (`.env*`, keys, `*.pem`, credentials files) or local files (`.claude/settings.local.json`,
  `.claude/.gate-state/`, build output). If one is staged already, stop and tell the user.
- Follow the repo's rules and the user's instructions (CLAUDE.md) for commit messages, authorship and
  attribution lines. They override the defaults below.
- Stop and report at any step that fails in a way you can't safely fix.

## 1. Look before acting
Run `git status`, `git branch --show-current`, `git remote -v`, `git log --oneline -10`, and find the
default branch (`git symbolic-ref refs/remotes/origin/HEAD`, else `main`/`master`).
- Nothing to ship (no changes and no unpushed commits)? Say so and stop.
- No remote? Commit on a branch, then stop and explain how to add one.
- Show the user the list of files that will be included before committing.

## 2. Branch
If you are on the default branch (or `base:` branch), create a branch named after the work:
`feat/<short-slug>`, `fix/<short-slug>`, `chore/…`, `docs/…`, `refactor/…`, `test/…`. Use the issue number when
known (`fix/42-login-crash`). On any other branch, stay on it.

## 3. Check
- The work must pass the project's checks. If the quality gate already passed for these exact changes it is
  quick; otherwise run the project's test/lint commands (from CLAUDE.md). The pre-commit hook, if installed,
  also runs on commit.
- Make sure `project_context.md` has an entry for this work (see the core:context skill). Include it in the commit.

## 4. Commit
- Stage specific paths (`git add <paths>`), not `git add -A`, and re-check `git diff --cached --stat`.
- Message: match the style in `git log`. If there is none, use Conventional Commits:
  `type(scope): summary` (≤ 72 characters, imperative), a blank line, then a short body: what and why.
  Add `Closes #N` / `Fixes #N` when the work comes from an issue.
- Split into several commits only when the changes are clearly unrelated.
- If the pre-commit hook fails: fix the cause, re-stage, commit again (never bypass it).

## 5. Push
`git push -u origin <branch>`. If it is rejected because the remote moved, `git pull --rebase` on the same
branch, re-run the checks, and push again. Never force-push.

## 6. Pull request
If the remote is on GitHub and `gh auth status` works:
- If a PR already exists for this branch (`gh pr view --json url,state`), just report its URL: the push updated it.
- Else: `gh pr create --base <base> --head <branch> --title "<commit-style title>" --body-file <tmpfile>` (add `--draft` if asked).
  Body (keep it short and factual):
  ```
  ## Summary
  <what changed and why: 2–4 lines, from the project_context.md entry>
  ## Changes
  - <main change per bullet, with key files>
  ## Testing
  - <checks and tests that ran, and their result; new tests added>
  ## Notes
  <decisions, risks, follow-ups, screenshots needed; or "None">
  Closes #N   (when applicable)
  ```
- GitLab with `glab`: use `glab mr create` the same way. Other hosts, or no CLI: print the branch name and the
  compare/merge-request URL for the user to open.

## 7. Watch CI and fix
If the repo has CI (`.github/workflows/` or the PR shows checks): `gh pr checks <pr> --watch --fail-fast`
(give up waiting after ~20 minutes and report).
- On failure: read the failing log (`gh run view <run-id> --log-failed`), find the cause, fix it, commit
  (`fix: …` or as the repo prefers), push, and watch again. At most **3** fix rounds.
- A failure that isn't caused by this change (flaky test, outage, missing secret): don't "fix" it. Report it.

## 8. Report
One short summary: branch, commit(s), PR URL (or how to open it), CI result, anything the user must do
(review, add a secret, re-run a flaky job). Remind them that merging is theirs to do.
