---
name: setup
description: One-time agentic setup for a backend service (Python, Go, Node, JVM, Rust). Analyze, add format/lint/test tooling, real-dependency integration tests, a Makefile, CLAUDE.md, permissions, gates.conf. Usage /backend:setup
disable-model-invocation: true
---

# Backend agentic setup

The hooks (format on edit; typecheck + lint + unit + migration-drift gate; Docker integration gate) come
from this plugin. The gate prefers **Makefile targets**, so this skill makes every stack expose the same
targets. Work in phases and stop at each ✋ checkpoint.

## Phase 1: Analyze (read-only)
Report: language/runtime/framework/build tool, service layout, API style + spec location (OpenAPI/proto),
DB/ORM/migration tool, cache/queues, auth mechanism + where authZ is enforced, tests (unit vs integration
counts, how the DB is handled in tests), format/lint/typecheck tools, Dockerfile/compose, CI, deploy target,
config/secret loading (file names only, never values), risks (committed secrets, prod URLs in config).
Check `docker info`, `make`, `jq`, and the stack's tools.
✋ Propose tooling using the standard tools for THIS stack and wait for approval.

## Phase 2: Tooling
1. Formatter + linter + type checker (e.g. Python: ruff + mypy/pyright · Go: gofmt/goimports + golangci-lint ·
   Node: prettier/biome + eslint + tsc · JVM: spotless/detekt · Rust: rustfmt + clippy).
2. Unit tests with coverage, clearly separated from integration tests (directory, pytest marker
   `integration`, Go `-short`/build tag, JUnit tag).
3. Integration tests against REAL dependencies: Testcontainers (preferred) or `docker-compose.test.yml`. Use a
   shared fixture: start deps → run migrations → isolate each test (rollback/truncate). Add one sample
   test that calls a real endpoint over HTTP and checks the DB state.
4. API contract: a test that the live app's OpenAPI matches the committed spec. Optionally add Schemathesis
   (`make test-contract`).
5. **Makefile** with exactly these targets: `fmt`, `lint`, `typecheck`, `test-unit`, `test-integration`,
   `test-contract`, `coverage`, `check`, `up`, `down`, `migrate`, `migration-check` (model vs migrations
   drift: `alembic check`, `makemigrations --check --dry-run`, `prisma migrate diff --exit-code`, …),
   `generate` (if codegen exists), `run`.
Ask before formatting the whole codebase. Run every target once.

## Phase 3: Project files
1. **CLAUDE.md** (under ~90 lines): stack summary; commands (Make targets + single unit/integration test);
   architecture/layers; rules: plan first, and state the API contract first for API changes · bug fix = failing test
   first · every new/changed endpoint gets integration tests for success, validation error, 401, and
   403/404 for another user's resource · validate input at the boundary · authorize on resource ownership ·
   DB changes only via NEW migrations, backward compatible (expand → migrate → contract) · never log
   secrets/tokens/PII · parameterized queries only · update the OpenAPI spec · after a feature/bug fix use
   the `backend:integration-verify` skill · at the end of a phase use `/core:phase-complete` · never read real `.env`
   files and never connect to non-local environments. Conventions: describe the REAL patterns found in the code.
2. **`.claude/settings.json`**: merge, don't overwrite:
   - allow: `Bash(make *)`, the stack's test/lint/format commands, `Bash(docker compose *)`, `Bash(docker ps *)`,
     `Bash(docker logs *)`, `Bash(curl http://localhost*)`, `Bash(git status)`, `Bash(git diff *)`, `Bash(git log *)`
   - ask: dependency add/remove, `Bash(make migrate*)`, migration create/apply commands
   - deny: `Read(./.env)`, `Read(./.env.*)`, `Read(./**/*.pem)`, `Read(./**/*.key)`, `Read(./**/credentials*)`,
     `Read(./secrets/**)`, `Bash(git push *)`, `Bash(kubectl *)`, `Bash(helm *)`, `Bash(terraform apply*)`,
     `Bash(terraform destroy*)`, `Bash(docker push *)`, `Bash(aws *)`, `Bash(gcloud *)`, `Bash(az *)`
   - `enabledPlugins`: `"backend@agentic-shipgate": true`, `"core@agentic-shipgate": true`
   - `extraKnownMarketplaces`: `{"agentic-shipgate": {"source": {"source": "github", "repo": "DineshWayaman/agentic-shipgate"}}}`
     (so teammates are prompted to install the same plugins)
3. **`.claude/gates.conf`**: only the needed overrides (`BACKEND_MIGRATION_CHECK_CMD` if there's no Make target,
   `BACKEND_INTEGRATION_CMD`, `BACKEND_CODEGEN_CMD`).
4. **`.gitignore`**: `.claude/settings.local.json`, `.claude/e2e-gate-on`, `.claude/gates-off`.

## Phase 4: Verify
1. A type error + a failing unit test → confirm the gate blocks → revert → "✅ Backend gates passed".
2. Change a model without a migration → confirm `migration-check` blocks → revert.
3. `/core:gate e2e-on`, change an endpoint's response → confirm the integration/contract tests catch it → revert
   → `/core:gate e2e-off`.
4. Temporarily remove an ownership check → confirm the 403/404 test fails → revert.
5. Run `backend-security-auditor` for a baseline → `docs/phase-reports/baseline-security.md`.
6. Summary of automatic vs manual steps, plus missing tools with install commands.
