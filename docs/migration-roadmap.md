
# Дорожная карта миграции

## Правила

- Текущий `index.html` остаётся неизменённым reference implementation до functional и visual parity.
- Каждый этап — небольшой отдельный PR; применённые DB migrations не редактируются.
- Новый UI сохраняет текущие цвета, typography, spacing, cards, tables и navigation.
- Команды ниже — целевой контракт: сейчас они ещё не работают, так как package manifest и Supabase CLI structure отсутствуют.

## Этап 0. Baseline

**Цель:** сделать текущий прототип проверяемой спецификацией.

**Изменяемые файлы:** новые `README.md`, `docs/adr/0001-migration.md`, `tests/fixtures/*`, visual screenshots; `index.html` не менять.

**Изменения базы:** нет.

**Риски:** неполные scenarios; попадание реальных данных в fixtures.

**Критерии приёмки:** inventory всех вкладок/imports/exports; обезличенные fixtures; screenshots 1440/1024/768/390 px; sample formulas и outputs зафиксированы.

**Команды проверки:**

```bash
rg --files
rg -n "const (Domain|Pipeline|Anomaly|SampleData|ControlsAI|Assertions|Ratios|Store|Auth|UI)" index.html
```

## Этап 1. Next.js shell рядом с legacy

**Цель:** добавить воспроизводимую сборку, TypeScript и CI, не заменяя legacy runtime.

**Изменяемые файлы:** новые `package.json`, lockfile, `apps/web/**`, configs, `.gitignore`, `.env.example`, `.github/workflows/ci.yml`.

**Изменения базы:** нет.

**Риски:** hosting path conflict; случайная смена UI.

**Критерии приёмки:** shell собирается; legacy доступен отдельно; CI выполняет lint/typecheck/test/build; secrets отсутствуют в Git.

**Команды проверки:**

```bash
pnpm install --frozen-lockfile
pnpm lint
pnpm typecheck
pnpm test
pnpm build
```

## Этап 2. Visual parity shell

**Цель:** перенести auth shell, appbar, navigation, panels, tables и drawers в React без редизайна.

**Изменяемые файлы:** `apps/web/app/**`, `components/legacy-ui/**`, `styles/tokens.css`, `styles/legacy.css`, visual tests.

**Изменения базы:** нет.

**Риски:** typography/spacing drift; hydration и mobile regressions.

**Критерии приёмки:** screenshots совпадают с baseline в согласованном threshold; keyboard flow не хуже legacy; drawer помещается в 390 px viewport.

**Команды проверки:**

```bash
pnpm lint
pnpm typecheck
pnpm --filter web test
pnpm --filter web exec playwright test tests/e2e/visual.spec.ts
```

## Этап 3. Расчётное ядро

**Цель:** вынести `Domain`, `Pipeline`, `Anomaly`, `Ratios`, parsers и generators в pure TypeScript.

**Изменяемые файлы:** `packages/audit-analytics/src/**`, `packages/audit-imports/src/**`, unit tests/fixtures.

**Изменения базы:** нет.

**Риски:** rounding/sign/mapping regressions; locale/date differences.

**Критерии приёмки:** одинаковые FSLI, totals, issues, material flags, anomalies и ratios; packages не используют DOM/window/localStorage.

**Команды проверки:**

```bash
pnpm --filter audit-analytics test --coverage
pnpm --filter audit-imports test --coverage
pnpm typecheck
```

## Этап 4. Полная Supabase schema

**Цель:** сделать identity, tenancy, permissions и audit trail воспроизводимыми из Git.

**Изменяемые файлы:** `supabase/config.toml`, `supabase/migrations/*`, `supabase/tests/*`, `seed.sql`, generated DB types. Старый SQL сохранить как reference.

**Изменения базы:** `profiles`, `organizations`, `organization_memberships`, roles/permissions, `audit_events`; constraints, indexes, triggers, RLS, grants. Profile создаётся DB trigger.

**Риски:** RLS lockout; privilege escalation; неверный upgrade существующей `employee_profiles`.

**Критерии приёмки:** чистая база поднимается одной командой; anon/private и cross-tenant access запрещены; non-admin не повышает роль; migrations/RLS tests зелёные.

**Команды проверки:**

```bash
supabase start
supabase db reset
supabase db lint
supabase test db
supabase gen types typescript --local > apps/web/lib/database.types.ts
```

## Этап 5. Auth SSR

**Цель:** заменить browser-only auth на server-aware protected routes с тем же внешним видом.

**Изменяемые файлы:** Supabase client/server/middleware helpers, `middleware.ts`, `(auth)/**`, protected layout, auth e2e tests.

**Изменения базы:** invite/domain/MFA policies при необходимости; browser profile upsert отключается.

**Риски:** redirect loop; cookie mismatch; неверная email redirect allowlist.

**Критерии приёмки:** invite/register, confirm, login, refresh, logout и protected redirects работают; user без membership не читает organization data; role нельзя изменить с клиента.

**Команды проверки:**

```bash
pnpm lint
pnpm typecheck
supabase test db
pnpm --filter web exec playwright test tests/e2e/auth.spec.ts
```

## Этап 6. Server workspaces/engagement container

**Цель:** убрать `localStorage` как источник business data и перенести workspaces в минимальный engagement model.

**Изменяемые файлы:** `features/engagements/**`, repositories/server actions, explicit legacy-local import utility, tests.

**Изменения базы:** `engagements`, `engagement_members`, `engagement_periods`, `engagement_settings`; RLS, optimistic version, audit events.

**Риски:** потеря local data; duplicate imports; cross-tenant leakage.

**Критерии приёмки:** engagement виден на двух devices; другой user не видит данные; legacy import имеет preview и idempotency; logout не оставляет sensitive cache.

**Команды проверки:**

```bash
supabase db reset
supabase test db
pnpm --filter web exec playwright test tests/e2e/engagements.spec.ts
pnpm build
```

## Этап 7. Безопасные imports

**Цель:** перенести TB/mapping/account cards с validation preview и server persistence.

**Изменяемые файлы:** `features/imports/**`, `app/api/imports/**`, `packages/audit-imports/**`, Storage helpers/tests.

**Изменения базы:** import jobs/files/errors/checksums/staging; normalized TB/mapping/account-card tables; private bucket policies.

**Риски:** file attacks, volume/quota, duplicates, date/rounding regressions.

**Критерии приёмки:** type/size limits; preview/rejected rows; idempotency; immutable source checksum; sample output parity; short-lived signed URLs.

**Команды проверки:**

```bash
pnpm --filter audit-imports test --coverage
supabase test db
pnpm --filter web exec playwright test tests/e2e/imports.spec.ts
```

## Этап 8. Текущая аналитика

**Цель:** parity для Dashboard, TB, Mapping, FS, FSLI, Material, Drill-down, Ratios, Flags, Validation.

**Изменяемые файлы:** `features/analytics/**`, React pages/components, repositories, visual/e2e tests.

**Изменения базы:** analysis runs/results по необходимости; `anomaly_flags`, `anomaly_rules`, status history, indexes/RLS.

**Риски:** performance на больших sets; concurrent flag edits; cache invalidation.

**Критерии приёмки:** functional/visual parity; virtualization/pagination; actor/time для status changes; sample calculations совпадают.

**Команды проверки:**

```bash
pnpm --filter audit-analytics test --coverage
pnpm --filter web exec playwright test tests/e2e/analytics.spec.ts tests/e2e/visual.spec.ts
pnpm build
```

## Этап 9. Audit Universe и Risk Assessment

**Цель:** создать enterprise domain foundation для risk-based planning.

**Изменяемые файлы:** `features/universe/**`, `features/risk-assessment/**`, `packages/audit-domain/**`, tests.

**Изменения базы:** `audit_entities`, hierarchy, risk catalog, assessments, scores, versions/approvals; RLS/indexes/events.

**Риски:** overly generic score model; hierarchy cycles; изменение approved version.

**Критерии приёмки:** entity hierarchy; configurable impact/likelihood; draft-review-approved; approved version immutable; tenant/permission tests.

**Команды проверки:**

```bash
supabase test db
pnpm --filter audit-domain test
pnpm --filter web exec playwright test tests/e2e/universe-risk.spec.ts
```

## Этап 10. Annual Audit Plan

**Цель:** risk-based plan, capacity, assignment, approval и conversion в engagement.

**Изменяемые файлы:** `features/plans/**`, domain policies, plan export/tests.

**Изменения базы:** plans/items, resource capacity, assignments, approvals, links к entity/assessment/engagement.

**Риски:** over-allocation; timezone/calendar errors; post-approval mutation.

**Критерии приёмки:** draft/submit/approve/revise; capacity conflicts; immutable approved version; idempotent engagement creation; SoD.

**Команды проверки:**

```bash
supabase test db
pnpm --filter audit-domain test
pnpm --filter web exec playwright test tests/e2e/annual-plan.spec.ts
```

## Этап 11. Engagements, RCM, Procedures

**Цель:** planning/execution backbone и production replacement локальных controls/assertions.

**Изменяемые файлы:** engagement/RCM/procedure features, adapters, state-machine tests.

**Изменения базы:** scopes/milestones/team; RCM risks/controls/links; procedures/runs/results/assignments/signoffs/versions.

**Риски:** потеря many-to-many traceability; edit after sign-off; AI draft принят за approved.

**Критерии приёмки:** risk→control→procedure traceability; preparer/reviewer sign-off; signed version immutable; reopen audited; legacy controls import as draft.

**Команды проверки:**

```bash
supabase test db
pnpm --filter audit-domain test
pnpm --filter web exec playwright test tests/e2e/rcm-procedures.spec.ts
```

## Этап 12. Workpapers и Review Notes

**Цель:** controlled evidence repository и formal review workflow.

**Изменяемые файлы:** `features/workpapers/**`, `features/review-notes/**`, Storage/server actions/tests.

**Изменения базы:** workpapers/versions/links/signoffs; review notes/comments/status history; attachments и private policies.

**Риски:** unauthorized download; version overwrite; retention/legal hold errors.

**Критерии приёмки:** upload/preview/version/sign-off; signed content immutable; note open/respond/clear/reopen; short signed URLs; полные audit events.

**Команды проверки:**

```bash
supabase test db
pnpm --filter web exec playwright test tests/e2e/workpapers-review.spec.ts
pnpm build
```

## Этап 13. Findings, Reporting, Follow-up

**Цель:** lifecycle от observation до validated remediation и final report.

**Изменяемые файлы:** finding/reporting/follow-up features, report renderer, notification adapters/tests.

**Изменения базы:** findings/components/recommendations; management actions/evidence/validation; report sections/versions/approvals/artifacts; reminders.

**Риски:** mutation final report; inconsistent statuses; due-date/timezone и PDF regressions.

**Критерии приёмки:** finding approval/response; owner/due date; follow-up validation; report finalize; immutable checksumed artifact; traceability до evidence.

**Команды проверки:**

```bash
supabase test db
pnpm --filter audit-reports test
pnpm --filter web exec playwright test tests/e2e/findings-report-followup.spec.ts
```

## Этап 14. Server AI gateway

**Цель:** сохранить AI drafts без browser secrets и неконтролируемой передачи данных.

**Изменяемые файлы:** `app/api/ai/**`, `lib/ai/**`, prompt registry, redaction/policy, admin settings/tests.

**Изменения базы:** AI policies/request metadata/usage/consent flags; secrets не хранить в application tables.

**Риски:** sensitive disclosure, prompt injection, vendor retention, uncontrolled cost.

**Критерии приёмки:** key отсутствует в client bundle/storage; allowlist; tenant opt-in; limits/redaction; human approval; external AI можно полностью выключить.

**Команды проверки:**

```bash
pnpm test --filter ai
pnpm --filter web exec playwright test tests/e2e/ai-policy.spec.ts
rg -n "xai-|gsk_|service_role" apps/web/.next/static apps/web --glob '!**/*.test.*'
```

## Этап 15. Production hardening и cutover

**Цель:** подтвердить readiness, провести pilot и переключить primary runtime без удаления legacy artifact.

**Изменяемые файлы:** CSP/security headers, monitoring, runbooks, load/a11y tests, hosting routes, rollback/migration guide.

**Изменения базы:** performance indexes по plans; retention/archive jobs; backup/PITR settings; reconciliation reports. Только versioned migrations.

**Риски:** hidden legacy scenarios; CSP breakage; load bottlenecks; rollback на несовместимую schema.

**Критерии приёмки:** threat model и pentest triage; RLS suite; restore/rollback rehearsal; WCAG AA critical flows; agreed p95; 100% reconciliation; pilot sign-off; legacy только rollback artifact.

**Команды проверки:**

```bash
pnpm lint
pnpm typecheck
pnpm test --coverage
supabase db lint
supabase test db
pnpm --filter web exec playwright test
pnpm audit --prod
pnpm build
```

## Последовательность релизов

- Foundation: этапы 0–5.
- Безопасный перенос текущего продукта: этапы 6–8.
- TeamMate-like core: этапы 9–13.
- AI, hardening и cutover: этапы 14–15.
