# PGMS Repository Guidelines for AI Agents & Contributors

This is the **single source of truth** for engineering rules across all coding agents and tools working in `pgms`. Tool-specific instruction files (`CLAUDE.md`, `.cursor/rules/pgms.mdc`, `.github/copilot-instructions.md`) defer directly to this document.

---

## 1. Repository Architecture & Package Boundaries

```text
pgms/
├── backend/              FastAPI + SQLAlchemy + Alembic API (`uv`, `pytest`)
├── packages/pgms_core/   Shared Dart/Flutter core (ApiClient, models, repos, Figma theme, widgets)
├── apps/admin_app/       PGMS Console (Flutter owner/manager/staff app)
├── apps/tenant_app/      PGMS Resident (Flutter resident self-service app)
├── scripts/              Developer scripts (`start-backend.sh`, `check.sh`)
├── docs/                 Architecture, API, feature inventory, user journeys, production checklist
└── CHANGELOG.md          Platform-wide changelog
```

Follow strict layer ownership—**never duplicate logic across layers**:
1. **`backend/`** owns database models, validation, RBAC/scoping, business rules, and API responses.
   - Multi-tenancy (`org_id` / `scoped_org_id()`) and role/permission guards must always be enforced server-side.
   - **Important dev schema note:** `backend/app/main.py` currently uses `Base.metadata.create_all()` on startup and `scripts/start-backend.sh --reset` for seeded dev data. The two revisions in `backend/alembic/versions/` are legacy; **do not** run `alembic upgrade head` against a dev DB until Alembic reconciliation (P0 #4 in `docs/production-readiness-checklist.md`) is completed.
2. **`packages/pgms_core/`** owns `ApiClient`, `TokenStore`, DTO models, domain repositories, `AppTheme`, `AppColors` / `AppSemanticColors` / `AppTypography` / `AppSpacing` / `AppShapes`, and shared widgets.
   - **Never** add raw `Dio` calls, duplicated model classes, or duplicated repositories inside `apps/admin_app/` or `apps/tenant_app/`. Put them in `pgms_core` first.
3. **`apps/admin_app/` & `apps/tenant_app/`** follow **Clean Architecture with strict BLoC state management**:
   - **Data layer:** Lives in `packages/pgms_core/` repositories (`PropertyRepository`, `DashboardRepository`, `AccessRepository`, etc.), injected via `RepositoryProvider` / `MultiRepositoryProvider` and passed into BLoCs through constructor injection (Dependency Inversion).
   - **State / Application layer (`lib/blocs/`):** **Always use BLoC (`Bloc` / `Cubit`) for all feature, async, filter, pagination, and mutation state.** Never call repositories (`ServicesScope.of(context)`) or use `FutureBuilder` / `AsyncView` inside UI widgets.
   - **Presentation layer (`lib/screens/`, `lib/widgets/`):** Render state declaratively via `BlocBuilder`, `BlocSelector`, and `BlocListener` / `BlocConsumer` (`SnackBar` side effects, navigation). Use `StatefulWidget` only for purely ephemeral UI mechanics (`TextEditingController`, `TabController`, `GlobalKey<FormState>`, password visibility toggle).
   - *(Migration note: Existing legacy `FutureBuilder`/`AsyncView` screens in `admin_app` are being migrated incrementally to dedicated BLoCs; any new or refactored module must use BLoC exclusively.)*

### Cross-Layer Change Order
For features spanning API + mobile UI, work in this sequence (or across separate branches/worktrees per step):
1. Update `backend/` router, schemas, and `tests/` → verify `uv run pytest`.
2. Update `packages/pgms_core/` models, repositories, and tests → verify `dart analyze` & `flutter test`.
3. Update `apps/admin_app/` and/or `apps/tenant_app/` UI & tests → verify `flutter analyze` & `flutter test`.

---

## 2. Design System & UI Rules

- Source of truth for UI tokens is `packages/pgms_core/lib/src/theme/design_tokens.dart` and `app_theme.dart` (derived from the PGMS Figma Design System: Foundation `62:1904`, Core Interaction States `64:1167`, `Outfit` typography).
- Always use `Theme.of(context).colorScheme`, `AppSemanticColors.of(context)`, `AppSpacing`, `AppShapes`, and `AppTypography` rather than introducing new raw `Color(0x...)` literals or ad-hoc text styles.
- Verify both light and dark modes (`ThemeMode.system`) and avoid breaking Material 3 contrast.

---

## 3. Git & Multi-Agent Concurrency Rules

- Work on a dedicated feature/fix branch or `git worktree` per task (`feat/<slug>`, `fix/<slug>`, `docs/<slug>`).
- Never commit `backend/.env`, `backend/pgms.db`, `backend/uploads/`, `.dart_tool/`, `build/`, or `.venv/`.
- Keep edits tightly scoped to the assigned task. Do not revert or overwrite changes made by another active branch unless resolving a merge conflict explicitly.

---

## 4. Required Verification Commands

Before completing a task, run the checks covering everything you touched (or run `./scripts/check.sh` for the full monorepo):

```bash
# Full monorepo check
./scripts/check.sh

# Individual suites
cd backend && uv run pytest
cd packages/pgms_core && dart analyze && flutter test
cd apps/admin_app && flutter analyze && flutter test
cd apps/tenant_app && flutter analyze && flutter test
```

Run the backend locally for manual/Patrol verification with:

```bash
./scripts/start-backend.sh          # or --reset to recreate & re-seed pgms.db
```

---

## 5. Cross-Agent Memory & Documentation Sync

Because different agents start with no memory of prior sessions, keep repository documentation synchronized in the same PR/commit:
1. **`CHANGELOG.md`:** Add a concise bullet under `## [Unreleased]` (`Added`, `Changed`, `Fixed`, `Removed`) for any user-visible, API, or architectural change.
2. **`docs/production-readiness-checklist.md`:** When completing an item from the checklist, mark `- [x]` and cite the PR/change or updated file.
3. **Reference docs (`docs/`):**
   - Endpoint/schema changes → update `docs/api.md` (and `docs/backend-architecture.md` if adding models/routers).
   - App screen/flow changes → update `docs/user-journeys.md` and `docs/features.md`.
4. Never fabricate test counts, command outputs, or unverified behaviors in handoffs or docs.
