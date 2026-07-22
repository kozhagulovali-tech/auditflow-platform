
# Технический аудит текущего состояния

Дата: 22 июля 2026 г.

## Резюме

Текущий проект — функциональный клиентский прототип финансово-аудиторской аналитики, но ещё не многопользовательская платформа управления внутренним аудитом. В одном статическом `index.html` совмещены стили, доменная логика, Excel-import, расчёты, mock-данные, состояние, авторизация и весь UI. Supabase реально обслуживает Auth и профиль сотрудника, однако рабочие данные хранятся только в `localStorage` конкретного браузера.

Главные выводы:

- Текущий визуальный интерфейс можно сохранить при миграции: CSS-токены и повторяемые элементы уже выражены достаточно последовательно.
- Реально работают import Excel, финансовый pipeline, materiality, anomalies, ratios, генерация controls/assertions, комментарии, exports и локальные workspaces.
- Модулей Audit Universe, Risk Assessment, Annual Audit Plan, полноценных Engagements, RCM, Workpapers, Review Notes, Findings, Reporting и Follow-up в backend/domain model пока нет.
- Критический риск: audit data не привязаны к user/tenant и остаются после logout; другой пользователь того же browser origin увидит те же локальные базы.
- Высокий риск: xAI/Groq key хранится в `localStorage`, а audit data отправляются внешнему AI напрямую из браузера.
- Репозиторий не содержит полной схемы Supabase. Имеющийся SQL предполагает, что `employee_profiles` и базовые RLS policies уже существуют.

## Область и ограничения

Проверены все файлы рабочей папки: `index.html` (~350 КБ, 6 432 строки) и `supabase_rbac_hardening.sql` (72 строки). Других исходников, конфигураций, migrations, tests, `.env` или package manifest нет.

Live Supabase Dashboard недоступен, поэтому фактические таблицы, constraints, grants, RLS, Storage и Auth settings не подтверждены. Локальная команда `git` также недоступна, поэтому GitHub history/remote не проверены. Реальные email и AI network flows не запускались; их статус определён статическим анализом.

## 1. Структура файлов

| Файл | Назначение | Оценка |
|---|---|---|
| `index.html` | HTML shell, ~500 строк CSS и весь JavaScript | Монолит без build/type/test boundary |
| `supabase_rbac_hardening.sql` | Patch для RBAC `employee_profiles` | Не полная воспроизводимая migration |

JavaScript логически разделён на IIFE-модули `Domain`, `Pipeline`, `Anomaly`, `SampleData`, `ControlsAI`, `Assertions`, `Ratios`, `Store`, `Auth`, `UI`. Это хорошая стартовая граница для извлечения, но физического разделения файлов и типов нет.

Отсутствуют `package.json`, lockfile, `src/`, Supabase CLI structure, `.env.example`, ignore rules, tests, lint/typecheck, CI, run/deploy docs и monitoring.

## 2. Технологии и зависимости

Vanilla HTML/CSS/JavaScript без сборки загружает:

- Google Fonts: Inter и JetBrains Mono;
- SheetJS `xlsx@0.18.5`;
- `pako@2.1.0`;
- `@supabase/supabase-js@2` без фиксированной minor/patch версии.

Зависимости приходят с CDN без SRI и CSP. Нет lockfile, dependency audit, tree shaking и воспроизводимой сборки. Приложение зависит от доступности внешних CDN; плавающий `@2` способен измениться без коммита проекта.

## 3. Архитектура интерфейса

Это ручной SPA renderer. `Store.notify()` сохраняет состояние и перерисовывает shell через `innerHTML`; `bind*()` заново навешивает события. Активная вкладка находится в memory/localStorage, URL routing и deep links отсутствуют.

Сильные стороны:

- единые CSS variables и повторяемые cards/buttons/badges/panels/tables;
- развитые auth/loading/empty states;
- большинство динамических значений экранируется `esc`/`escAttr`;
- расчётные модули логически отделены от UI;
- текущие class names и DOM geometry позволяют сохранить вид в React.

Проблемы:

- global `window.Store`/`window.UI`, inline `onclick`, ручная event binding;
- полная перерисовка DOM при каждом изменении;
- business rules, persistence и network calls смешаны;
- большие таблицы без pagination/virtualization;
- drawer без focus trap/dialog semantics, accessibility частичная;
- строки захардкожены на английском, i18n отсутствует.

## 4. Supabase и авторизация

Подтверждено кодом:

- client использует `persistSession`, `autoRefreshToken`, `detectSessionInUrl`;
- реализованы sign-up, email redirect/resend, password login, session/user loading, auth listener и logout;
- после подтверждения выполняется select/upsert `public.employee_profiles`;
- ожидаются поля `id`, `email`, `role`, `position`, `company`, `email_verified`;
- роли `Admin`, `Manager`, `Auditor`, `Viewer`; новый user получает `Viewer`;
- publishable Supabase key находится в HTML. Это допустимо только при корректных RLS и не является service secret.

Риски:

- `upsertProfile` требует policies, которых нет в repo; clean deployment не воспроизводится;
- frontend RBAC не является security boundary и обходится через DevTools;
- роль имеет fallback на user metadata; trigger закрывает self-promotion лишь если SQL действительно применён;
- нет tenant/membership, engagement-level access и segregation of duties;
- нет MFA enforcement, SSO, password reset UI, invite/domain restriction и device/session management;
- user session не связана с `localStorage` workspaces;
- ошибка Supabase init поглощается и не имеет отдельного operational screen.

## 5. Таблицы и SQL

Единственная доказуемо используемая таблица — `public.employee_profiles`. В repo нет её `CREATE TABLE`, FK на `auth.users`, constraints, indexes, enable RLS и базовых self policies.

`supabase_rbac_hardening.sql` создаёт:

- `is_current_user_admin()` как `SECURITY DEFINER` с фиксированным `search_path`;
- admin select/update policies;
- `prevent_role_escalation()` и trigger, оставляющий новым обычным users роль `Viewer` и запрещающий менять свою роль.

Trigger закрывает очевидную эскалацию роли, но файл зависит от внешнего состояния, не имеет transaction/schema version, verification queries и review grants. Таблиц для domain-модулей и audit trail нет.

## 6. Mock-данные

`SampleData` содержит детерминированные TB, mapping и account cards. Встроены также `DEFAULT_MAPPING`, catalogs assertions/ratios и keyword heuristics. `Load sample` доступен Admin/Manager/Auditor и заменяет данные текущего локального workspace.

Для production mock data следует вынести в dev seed/fixtures, исключить из production bundle либо разрешать только sandbox tenant, запретить смешение demo/real data и использовать sample как regression test.

## 7. Безопасность ключей, данных и окружения

| Риск | Уровень | Наблюдение |
|---|---|---|
| Утечка между users одного браузера | Критический | Общие `optro.*` keys, logout не очищает workspaces |
| AI key в `localStorage` | Высокий | Доступен любому script на origin и сохраняется бессрочно |
| Передача данных внешнему AI | Высокий | Flowchart/raw HTML и client digest уходят напрямую; нет DLP/consent/audit log |
| Произвольный AI base URL | Высокий | Пользователь может отправить key/data на любой endpoint |
| Неподтверждённый RLS | Высокий | Полная schema/policies отсутствуют в repo |
| CDN без SRI/CSP | Высокий | Внешний script получает session, local data и AI key |
| Audit data в localStorage | Высокий | Нет encryption, backup, versioning, retention, concurrency, audit trail |
| File ingestion | Средний | Нет size limits, antivirus и worker isolation |
| Excel export | Средний | Нет явной защиты от spreadsheet formula injection |

`.env` отсутствует. В Next.js public URL/key должны стать `NEXT_PUBLIC_SUPABASE_URL` и `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Service-role/AI keys — только server-side и никогда не с `NEXT_PUBLIC_`.

## 8. Адаптивность

Viewport meta и breakpoints 900/980 px есть: grids становятся одноколоночными, auth layout складывается, navigation использует horizontal scroll. Базовая адаптация реализована, но production mobile readiness не подтверждена:

- tables остаются широкими и зависят от horizontal scroll;
- drawers имеют фиксированные 480/520 px без `max-width:100vw`;
- appbar actions могут создать очень высокий header;
- table columns содержат inline `min-width` до 300 px;
- нет автоматических tests touch/keyboard/screen reader/zoom/real devices.

## 9. Технический долг

P0:

- отсутствие user/tenant isolation локальных данных;
- неполная versioned DB schema и непроверяемый RLS;
- browser AI secret и неконтролируемая передача данных;
- отсутствие immutable audit trail и approvals.

P1:

- монолит без TypeScript/tests/build;
- отсутствие tenant/entity/engagement domain model;
- client-only authorization business actions;
- localStorage quota/atomicity/concurrency;
- CDN supply-chain и hardcoded role maps.

P2:

- full DOM rerender и невиртуализированные таблицы;
- route/i18n/a11y/observability отсутствуют;
- нет формальных import schemas/background jobs;
- branding/storage names `Hayat Inv` и `optro` несогласованы.

## 10. Что работает, а что только интерфейс

| Возможность | Статус | Комментарий |
|---|---|---|
| Registration/login/logout/session | Частично | Реальный Supabase API, зависит от live config/RLS |
| Email confirmation/resend | Частично | Реальный flow; Verify лишь перечитывает session |
| Employee profile/RBAC | Частично | Реальный select/upsert, UI enforcement клиентский |
| Create/open workspace | Работает локально | Browser localStorage, не Supabase |
| Upload TB/mapping/account cards | Работает локально | SheetJS, первый sheet, эвристический header |
| FS/FSLI/materiality/variance | Работает | Клиентский `Pipeline` |
| Validation/anomalies/ratios | Работает локально | Эвристики, status и results локальны |
| Excel exports | Работает | Client-side generation/download |
| Flowchart → controls | Работает | Local parser; зависит от draw.io/HTML format |
| AI controls/assistant | Частично | Прямой небезопасный browser API call |
| Assertions/procedures/comments | Работает локально | Нет assignment/review/versioning |
| Audit Universe | Нет | Нет model/API/UI |
| Risk Assessment | Нет | Anomaly score не заменяет enterprise assessment |
| Annual Audit Plan | Нет | Нет capacity/scheduling/approval |
| Engagements | Нет | Workspace — локальный container, не lifecycle |
| RCM | Прототип | Controls table без связей/version/sign-off |
| Audit Procedures | Прототип | Generated procedures без execution/sign-off |
| Workpapers | Нет | Нет storage/version/locking/retention |
| Review Notes | Нет | Comments не являются review-note workflow |
| Findings | Нет | Flags не имеют finding lifecycle/action plan |
| Reporting | Прототип | Dashboards/export без report approval/versioning |
| Follow-up | Нет | Нет actions/due dates/evidence/validation |

## 11. Возможность миграции на React/Next.js

Миграция целесообразна и выполнима постепенно. Наиболее переносимы `Domain`, `Pipeline`, `Anomaly`, `ControlsAI`, `Assertions`, `Ratios`; наименее — DOM/localStorage-зависимые `Store` и `UI`.

Рекомендуется strangler migration: сначала characterization/visual tests, затем новый Next.js shell рядом с legacy, перенос pure functions, typed Supabase repositories и замена страниц по одной. Legacy HTML остаётся executable specification до parity. Не следует одновременно менять framework, дизайн и domain model.

## Итоговая готовность

| Область | Оценка |
|---|---|
| Demo аналитики | Высокая |
| Однопользовательская локальная работа | Средняя |
| Многопользовательская система | Низкая |
| Security/compliance production readiness | Низкая |
| Воспроизводимость deployment | Низкая |
| Основа для постепенной Next.js миграции | Средняя/высокая |
