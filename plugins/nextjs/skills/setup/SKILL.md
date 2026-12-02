---
name: setup
description: One-time agentic setup for a Next.js project (new or existing). Analyze, add Prettier/ESLint/Vitest/Playwright, scripts, CLAUDE.md, permissions, gates.conf, and a smoke e2e spec. Usage /nextjs:setup
disable-model-invocation: true
---

# Next.js agentic setup

The hooks (format on edit; tsc + eslint + related tests gate; Playwright gate) come from this plugin. This
skill prepares the **project**. Work in phases and stop at each ✋ checkpoint. Use the project's package
manager everywhere (detect it from the lockfile).

## Phase 1: Analyze (read-only)
Report: Next/React/TS/Node versions, package manager, monorepo (turbo/nx; if so, set `NEXT_APP_DIR`),
App vs Pages Router, Server Components/Actions, route handlers, middleware, styling, data fetching, auth,
ORM/codegen, tests (Jest/Vitest/Playwright/Cypress counts), ESLint/Prettier/Biome config, tsconfig
strictness, CI, deploy target, env files (names only, never values) and which vars are `NEXT_PUBLIC_`, risks.
✋ Propose the changes and wait for approval.

## Phase 2: Tooling
1. Prettier (+ `prettier-plugin-tailwindcss`), or keep Biome if it's already used.
2. ESLint flat config (`next/core-web-vitals` + typescript). Use the `eslint` CLI, not `next lint`.
3. `"strict": true` in tsconfig. If it breaks a lot, report the error count and ask first.
4. Vitest + @testing-library/react + jest-dom + jsdom + @vitejs/plugin-react; aliases match tsconfig;
   one sample component test. (If Jest already exists, keep it; the gate supports both.)
5. Playwright: projects `chromium`, `webkit`, `Mobile Chrome` (Pixel 7), `Mobile Safari` (iPhone 14);
   `webServer` starts the app itself; `e2e/smoke.spec.ts` (page loads, no console errors, heading visible);
   `@axe-core/playwright` with one a11y check. Ask before `playwright install --with-deps` (it may need sudo).
6. package.json scripts: `format`, `format:check`, `lint`, `typecheck`, `test`, `test:coverage`, `e2e`,
   `check` (format:check + lint + typecheck + test), `build`.
Ask before formatting the whole codebase. Run every script once.

## Phase 3: Project files
1. **CLAUDE.md** (under ~80 lines): stack summary; exact commands; rules: plan first · bug fix = failing test
   first (Vitest for logic, Playwright for flows) · new utils/hooks/server actions/route handlers need unit
   tests, new user flows need a Playwright spec · Server Components by default, `"use client"` at the leaves ·
   server-only code imports `"server-only"`, and no secrets in `NEXT_PUBLIC_` · every Server Action and route
   handler validates input (Zod) and checks authN **and** authZ · after a schema change run codegen · after
   a feature/bug fix use the `nextjs:e2e-verify` skill · at the end of a phase use `/core:phase-complete` · never read
   `.env*` except `.env.example`. Conventions: describe the REAL patterns found in the code.
2. **`.claude/settings.json`**: merge, don't overwrite (shown with pnpm; adapt to the real package manager):
   - allow: `Bash(pnpm run *)`, `Bash(pnpm exec *)`, `Bash(pnpm vitest *)`, `Bash(pnpm playwright *)`,
     `Bash(pnpm tsc *)`, `Bash(pnpm eslint *)`, `Bash(pnpm prettier *)`, `Bash(pnpm prisma generate)`,
     `Bash(pnpm audit *)`, `Bash(git status)`, `Bash(git diff *)`, `Bash(git log *)`
   - ask: `Bash(pnpm add *)`, `Bash(pnpm remove *)`, `Bash(pnpm prisma migrate *)`, `Bash(pnpm prisma db *)`
   - deny: `Read(./.env)`, `Read(./.env.local)`, `Read(./.env.production)`, `Read(./.env.*.local)`,
     `Bash(git push *)`, `Bash(vercel *)`, `Bash(pnpm publish *)`
   - `enabledPlugins`: `"nextjs@agentic-shipgate": true`, `"core@agentic-shipgate": true`
   - `extraKnownMarketplaces`: `{"agentic-shipgate": {"source": {"source": "github", "repo": "DineshWayaman/agentic-shipgate"}}}`
     (so teammates are prompted to install the same plugins)
3. **`.claude/gates.conf`**: only the needed overrides (`NEXT_APP_DIR`, `NEXT_E2E_CMD`, `NEXT_CODEGEN_CMD` for
   Drizzle/GraphQL codegen).
4. **`.gitignore`**: `.claude/settings.local.json`, `.claude/e2e-gate-on`, `.claude/gates-off`, `test-results/`,
   `playwright-report/`, `coverage/`.
5. Optional (ask first): Playwright MCP so Claude can click through the app:
   `claude mcp add --scope project playwright -- npx @playwright/mcp@latest`

## Phase 4: Verify
1. Introduce a type error in a util → finish → confirm the gate blocks → revert → confirm "✅ Next.js gates passed".
2. Run `nextjs:e2e-verify` once on the smoke spec.
3. Run `nextjs-security-auditor` for a baseline → `docs/phase-reports/baseline-security.md`.
4. Summary: what runs automatically, what the user triggers (`/core:gate e2e-on`, `/core:phase-complete`,
   `/core:new-feature`, `/core:fix-issue`).
