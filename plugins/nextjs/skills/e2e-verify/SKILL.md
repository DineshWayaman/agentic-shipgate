---
name: e2e-verify
description: Run/write Playwright e2e tests (desktop, mobile, a11y) and diagnose from traces. Use after a Next.js feature or bug fix.
---

# Next.js browser verification

1. **Scope:** list the routes/components changed (`git diff --name-only`) and find the specs that cover them.
2. **Run** the related specs: `playwright test <specs> --project=chromium --project="Mobile Chrome"`
   (Playwright's `webServer` starts the app; don't start it separately unless the config lacks webServer).
3. **Missing coverage:** for a new user-facing flow, write `e2e/<feature>.spec.ts`:
   - Locators: `getByRole` / `getByLabel` / `getByText`; `data-testid` only as a last resort.
   - No `waitForTimeout`. Use web-first assertions (`await expect(locator).toBeVisible()`).
   - Main path + at least one error/edge case (validation error, unauthorized, empty state).
   - Mock third-party network calls with `page.route` when needed; never hit production services.
4. **Accessibility:** run axe (`@axe-core/playwright`) on new/changed pages and report serious/critical violations.
5. **Visual check (optional):** if the Playwright MCP or Claude in Chrome is available, open the page, screenshot
   desktop and mobile widths, and look for layout problems.
6. **On failure:** read the error, `test-results/**/error-context.md`, screenshots, and the dev-server output.
   Classify the failure as product bug / test bug / flaky / environment, fix it, and re-run. Max 3 attempts.
7. **Report** (short): specs run/added · pass/fail per project · a11y violations · fixes.
