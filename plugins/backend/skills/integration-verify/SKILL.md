---
name: integration-verify
description: Verify backend changes against real dependencies. Runs integration + contract tests, smoke-tests the running service, checks migrations, and writes missing endpoint tests (incl. authorization cases). Use after completing any backend feature or bug fix.
---

# Backend integration verification

1. **Deps:** `make up` (or `docker compose up -d`) if they aren't running. Run `make migrate` against the
   LOCAL/test database only. Refuse any non-localhost target.
2. **Tests:** run the integration tests for the changed modules, then `make test-contract` if it exists.
3. **Missing coverage:** every new/changed endpoint needs integration tests for:
   success · validation error (400/422) · unauthenticated (401) · **another user's / tenant's resource (403/404)** ·
   plus pagination, idempotency or concurrency cases where relevant. Write the missing ones.
4. **Smoke test:** start the service (`make run` in the background), curl the health endpoint and each changed
   endpoint with realistic payloads, and check the status codes + response shape. Stop the service afterwards.
5. **Migrations:** check new migrations are additive/backward compatible, and test up → down → up if supported.
   Flag operations that lock large tables.
6. **On failure:** test output + `docker compose logs --tail 100 <service|db>`. Classify the failure as product bug /
   test bug / flaky / environment, fix it, and retry (max 3).
7. **Report** (short): integration pass/fail · contract result · tests added · endpoints smoke-tested ·
   migration notes · fixes.
