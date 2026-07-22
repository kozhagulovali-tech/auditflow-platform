
# Рекомендуемая архитектура

## Принципы

- Сохранить текущий visual language, но разделить UI, workflows, domain, persistence и integrations.
- Multi-tenant by default: каждая business row имеет `organization_id`, доступ проверяется RLS.
- UI скрывает недоступное, но authorization выполняют server/RLS.
- Значимые изменения, approvals и sign-offs пишутся в immutable audit trail.
- RCM, procedures, workpapers, findings и reports имеют versions и state machines.
- Files находятся в private Supabase Storage; metadata — в Postgres.
- Расчётное ядро детерминировано и не зависит от DOM/database.
- AI вызывается только через server gateway с allowlist, redaction, policy и журналом.

## Стек

- Next.js App Router, React, TypeScript strict.
- Существующие CSS variables/classes как первый design-system layer; без смены UI library на этапе parity.
- Supabase Auth, PostgreSQL, RLS, private Storage; Realtime только для нужных collaborative screens.
- `@supabase/ssr`, Zod, React Hook Form, TanStack Table/virtualization.
- Vitest, Testing Library, Playwright и visual regression.
- Supabase CLI migrations и generated TypeScript DB types.
- GitHub Actions: lint, typecheck, unit, DB/RLS tests, build, e2e smoke, security scan.

## Логическая схема

```mermaid
flowchart LR
  U["Browser / Next.js UI"] --> M["Middleware + server session"]
  U --> C["Supabase client: разрешённый CRUD"]
  M --> S["Server actions / route handlers"]
  C --> D["Postgres + RLS"]
  S --> D
  S --> F["Private Storage"]
  S --> J["Import/report jobs"]
  S --> A["Server AI gateway"]
  A --> X["Approved provider"]
  D --> L["Immutable audit_events"]
```

Обычный CRUD допустим через user-scoped Supabase client под RLS. Role changes, approvals, issue closure, report finalization, signed URLs, imports и AI должны идти через server boundary с повторной permission check и audit event.

## Структура репозитория

```text
apps/web/
  app/
    (auth)/
    (protected)/organizations/[organizationId]/
      universe/
      risk-assessments/
      plans/
      engagements/[engagementId]/
        rcm/
        procedures/
        workpapers/
        review-notes/
        findings/
        reporting/
        follow-up/
    api/ai/
    api/imports/
  components/legacy-ui/
  components/audit/
  lib/auth/
  lib/supabase/
  lib/permissions/
  styles/tokens.css
  styles/legacy.css
packages/
  audit-domain/
  audit-analytics/
  audit-imports/
  audit-reports/
supabase/
  migrations/
  tests/
  seed.sql
tests/e2e/
legacy/index.html
```

Monorepo не обязателен: те же boundaries можно сначала реализовать в `src/domain`, `src/features`, `src/lib`. Важны зависимости слоёв, а не workspace tool.

## Доменная модель

### Identity и tenancy

- `organizations`, `profiles`, `organization_memberships`;
- `roles`, `permissions`, `membership_roles`;
- при необходимости `teams`, `team_members`, `entity_access`.

Роли должны быть presets granular permissions, а не hardcoded `ROLE_TABS`. Нужны permissions на universe, risks, plan approval, engagement management, prepare/review/approve workpapers, findings, report finalization и member administration.

### Audit Universe и Risk Assessment

- `audit_entities`: иерархия processes/systems/locations/legal entities;
- `risk_catalog`, `entity_risks`, `risk_assessments`, `risk_assessment_scores`;
- version, period, owner, status и approval обязательны.

### Annual Audit Plan

- `audit_plans`, `audit_plan_items`, `resource_capacity`, `plan_assignments`, `plan_approvals`;
- plan item связан с entity, approved risk assessment и будущим engagement.

### Engagement execution

- `engagements`, `engagement_members`, `engagement_milestones`, `engagement_scopes`;
- `rcm_risks`, `rcm_controls`, `rcm_links` для many-to-many risk/control;
- `audit_procedures`, `procedure_runs`, `procedure_assignments`, `procedure_signoffs`;
- `workpapers`, `workpaper_versions`, `workpaper_links`, `workpaper_signoffs`;
- `review_notes`, comments и state machine open/responded/cleared/reopened.

### Findings, Reporting, Follow-up

- `findings`, criteria/cause/impact, `recommendations`;
- `management_actions`, owner, due date, evidence, status, validation result;
- `reports`, `report_sections`, `report_versions`, `report_approvals`;
- Follow-up — workflow поверх management actions, не одно поле в finding.

### Общие сущности

- `attachments` + private Storage path;
- `audit_events`: actor, organization, entity type/id, action, metadata/diff, request id, timestamp;
- notifications/mentions после стабилизации core workflow.

## Database и RLS

Каждая tenant-owned table должна иметь:

- `organization_id uuid not null` и index;
- `created_at/by`, `updated_at/by`, optimistic `version`;
- FK с `on delete restrict` для records с retention obligations;
- archive вместо hard delete для auditable records;
- enabled RLS и tested policies.

Базовая policy сначала проверяет active membership, затем permission и при необходимости engagement membership/confidentiality. Approve/finalize должен учитывать segregation of duties. `SECURITY DEFINER` functions получают fixed `search_path`, minimal grants и privilege-escalation tests. Service role используется только server-side.

Все migrations хранятся в Git и применяются CLI. Dashboard SQL не является источником истины. Чистая база должна подниматься одной командой.

## Auth и authorization

- Supabase Auth с server-readable httpOnly cookies через SSR helpers.
- Invite-only onboarding или allowlisted corporate domains.
- MFA для Admin/Manager/approvers; enterprise SSO позже.
- Profile создаёт DB trigger на `auth.users`, не browser upsert.
- Membership/role назначается server-side admin workflow.
- Middleware защищает route, server action повторяет permission check, RLS остаётся последней границей.
- Sensitive business data не хранится в persistent browser storage.

## Imports, files и workpapers

- Private buckets, path включает organization/engagement/object/version.
- Browser получает короткоживущий signed URL после authorization.
- MIME/extension/size validation, antivirus scan и quarantine.
- Большой Excel parsing — worker/background job; исходник immutable.
- Import имеет preview, schema mapping, rejected rows, checksum, idempotency и commit step.
- Signed workpaper version immutable; изменение создаёт новую version.

## AI

Client не видит provider key и не задаёт произвольный base URL. Gateway обеспечивает:

- server-only secrets и provider/model allowlist;
- tenant feature flag и data-processing approval;
- versioned prompts, redaction и payload limits;
- timeout/retry/circuit breaker и usage limits;
- audit metadata без secret/prompt-sensitive content;
- human review: AI создаёт draft, но не утверждает control/finding/report;
- полный запрет external AI для sensitive engagements.

## Сохранение интерфейса

До переноса нужны visual baselines desktop/tablet/mobile. Затем:

- перенести CSS variables без изменения значений;
- создать React primitives `Button`, `Panel`, `Badge`, `TableShell`, `AppBar`, `Drawer` с текущими class names;
- сначала добиться static parity, затем подключать data hooks;
- не вводить новый component library до завершения parity;
- mobile tables улучшать progressive enhancement, не меняя desktop layout.

## Границы слоёв

| Слой | Ответственность | Запрещено |
|---|---|---|
| UI | Render, input, accessibility | Secrets и privileged calls |
| Feature/application | Use cases, DTO validation, transitions | DOM/localStorage dependency |
| Domain | Invariants, calculations, state machines | Network/DB calls |
| Repositories | Typed DB/Storage access | UI-only authorization |
| Server boundary | AI, signed URLs, approvals, bulk jobs | Необоснованный RLS bypass |
| Database | Integrity, RLS, history | Доверие к frontend role maps |

## Нефункциональные требования

До production измеримо зафиксировать RPO/RTO, import/file limits, p95 latency, retention/legal hold, data residency, WCAG 2.1 AA, supported devices, audit-log completeness, secret rotation SLA и incident response. Перед go-live обязательны RLS test suite, restore rehearsal и external penetration test.
