# Milestone 7 (Coach Routine Editor) — Status

**Read this alongside [MILESTONE4_STATUS.md](MILESTONE4_STATUS.md)** (the coach/physician role split and RLS this builds on) **and [MILESTONE2_STATUS.md](MILESTONE2_STATUS.md)** (the `activity_routines` system this edits). Milestone 4 gave the coach role a real identity and a `/coach` shell but deliberately locked coaches OUT of every physician/trainer-domain table, including `activity_routines` — verified by the test suite at the time ("POST-0008: plain coach's activity_routines access drops to ZERO"). This milestone is the deliberate, scoped re-opening of exactly one of those tables, for exactly one feature.

Last updated: 2026-12-11 (local implementation only — see "Production rollout status" below).

---

## 0. Scope decision: `activity_routines`, not `weekly_plans`

The original ask for this sprint described a coach "weekly training plan" feature. Two systems in this codebase could answer to that description: the legacy `weekly_plans`/`assigned_exercises` tables (admin/physician-only, no longer read by the athlete-facing flow — see `MILESTONE2_STATUS.md`) and `activity_routines` (the system that *replaced* it for athletes in Milestone 2). This milestone builds against `activity_routines`, per explicit instruction — "Use `activity_routines` for V1." `weekly_plans`/`assigned_exercises` are untouched.

## 1. What this milestone adds

- **Migration `0013_coach_routine_editor_access.sql`**: two RLS changes, no new tables/columns/functions.
  - `activity_routines`: the existing `"Staff org access - activity_routines"` policy now also admits `is_org_coach()`, giving a coach the exact same org-scoped full CRUD administrator/physician already have. This table has no `athlete_id` — it's an org-wide template keyed by `(activity, session_type)`, not a per-athlete assignment — so there is no per-athlete access question for this table.
  - `exercises`: a **new, separate, SELECT-only** policy, `"Coach read access - exercises"`, grants coach read access to their own org's exercises plus global/shared ones (`organization_id IS NULL`). The pre-existing `"Staff org access - exercises"` policy is untouched. This was deliberately done as a second policy rather than folding `is_org_coach()` into the existing policy's `USING` clause: a `FOR ALL` policy's `USING` clause alone governs `DELETE` eligibility (`WITH CHECK` is only consulted for `INSERT`/`UPDATE`'s new-row image), so widening that single policy's `USING` would have silently also granted coaches the ability to delete exercises. The two-policy approach makes "coach can read, never write" true by construction. Exercise library management (create/edit/delete) stays administrator/physician-only, unchanged.
- **`/coach/routines`** and **`/coach/routines/[activity]/[sessionType]`** — line-for-line the same component logic as `/admin/routines` and `/admin/routines/[activity]/[sessionType]`, just pointed at the coach route tree. No role-branching code exists in either version; RLS (0013) is what scopes each viewer correctly. This mirrors how `/admin` and `/coach` already relate for every other feature in this codebase.
- **`/coach` nav**: added a "Routines" entry (between Dashboard and My Services) using the same `AppShell`/`NavItem` plumbing every other coach nav item uses.

**Explicitly out of scope, preserved exactly as-is**: `/admin/*` (not a single admin file was touched), the athlete PIN portal and `get_athlete_routines()` RPC (SECURITY DEFINER, untouched — proven unaffected in the test suite's acceptance-test section), `weekly_plans`/`assigned_exercises` and their admin-only access, and the entire Milestone 5/6 booking/scheduling domain (`coach_profiles`, `services`, `coach_services`, `coach_availability`, `coach_blocks` — no file under those milestones was modified).

## 2. Files changed

| File | Status | Purpose |
|---|---|---|
| `supabase/migrations/0013_coach_routine_editor_access.sql` | New | The two RLS changes described above |
| `supabase/migrations/checks/run_migration_tests.mjs` | Modified (additive) | New Milestone 7 test section (24 checks) + `0013` added to the fresh-database sequence |
| `src/app/coach/layout.tsx` | Modified | `NAV` extended with a "Routines" entry; guard-logic comment updated to mention `0013` |
| `src/app/coach/routines/page.tsx` | New | Routine grid (activity × session type), mirrors `/admin/routines` |
| `src/app/coach/routines/[activity]/[sessionType]/page.tsx` | New | Routine editor for one slot, mirrors `/admin/routines/[activity]/[sessionType]` |

## 3. Local verification

- **`npm run test:db`: 301/301 checks passed** (277 baseline + 24 new). The new section specifically proves, against real RLS (not mocked):
  - Pre-`0013`, a plain coach has zero access to `activity_routines`/`exercises` (confirms the Milestone 4 starting point, not assumed).
  - Post-`0013`, administrator/physician/Super User access on both tables is byte-for-byte unchanged (non-regression).
  - Post-`0013`, a coach's `activity_routines`/`exercises` row counts now exactly match administrator's own-org counts.
  - A coach can `INSERT`/`DELETE` their own org's `activity_routines` rows (the editor's actual write path) but is rejected inserting into another organization's rows, and cannot see another organization's rows at all.
  - A coach still cannot `INSERT` into `exercises`, and — the specific regression this design avoids — a coach's `DELETE` on an exercise row affects **zero rows**, not an error, proving the read-only grant does not also open a delete path.
  - **The acceptance test**: an org-A coach inserts a routine row through the editor's write path; `get_athlete_routines()` (the real athlete-facing RPC) immediately returns it to org A's athlete (PIN `AAA111`) and returns nothing for org B's athlete (PIN `BBB111`) for that same activity/session slot — proving the coach's edit reaches the correct athlete and cross-academy access is denied, end-to-end, not just at the RLS layer in isolation.
  - The fresh-database sequence (`0000` → … → `0013`) still builds cleanly from empty, and both new/changed policies are confirmed to exist afterward.
- **`npm run build`: succeeded.** `/coach/routines` and `/coach/routines/[activity]/[sessionType]` compile and are listed in the route output alongside every existing route; no existing route's bundle size changed.
- **`npm run lint`**: this repository has no committed ESLint config (`next lint` prompts interactively to create one) — a pre-existing gap, unrelated to this change, not addressed here.
- No browser/manual click-through was performed in this environment (no running Supabase project is connected here) — verification is the PGlite-backed test suite above, which exercises real Postgres RLS/roles/triggers/RPCs, plus a successful production build.

## 4. Known, accepted limitations (not regressions)

- `0013` is not yet applied to any real Supabase project (local/staging only — see below). Until it (and `0007`/`0008`, which it depends on) is applied, `/coach/routines` has nothing to show against live data.
- No rollback file was written for `0013`, matching this repo's existing convention for every not-yet-production migration (`0007`–`0012` also have none; `MILESTONE4_STATUS.md`/`MILESTONE5_STATUS.md` note rollback files appear once a migration is actually scheduled for production).
- The coach routine editor and the admin one are near-duplicate files, not a shared component — consistent with this codebase's existing pattern of page-specific UI (see root `CLAUDE.md`), and with how `/coach` and `/admin` already relate for every other overlapping feature.

## 5. Production rollout status

**Not applied.** `0013` was developed and tested entirely locally (`npm run test:db`), on top of `0007`/`0008`, which themselves remain **not applied to production** per `MILESTONE4_STATUS.md`. Production application of `0007`/`0008`/`0013` together is a separate, later, explicitly authorized step this milestone does not take.

## 6. Staging prerequisites

To exercise this feature end-to-end against a real (non-PGlite) Postgres, outside this local environment:

1. A Supabase project with `0000` → `0013` applied in order (a fresh project can run the full active sequence directly; an existing one must already have `0001`–`0006` applied and verified before `0007`/`0008`/`0013`).
2. At least one `organizations` row and one `staff_profiles` row with `role = 'coach'`, linked to a real Supabase Auth user (Milestone 1's bootstrap pattern — see `MILESTONE1_STATUS.md` — applies unchanged; there is still no self-serve staff-invite UI, Academy Administration remains out of scope).
3. At least one `exercises` row (org-owned or global) for the coach to pick from when building a routine.
4. `NEXT_PUBLIC_SUPABASE_URL` / `NEXT_PUBLIC_SUPABASE_ANON_KEY` / `NEXT_PUBLIC_APP_URL` set for the environment the app is deployed to (unchanged from existing setup — see root `CLAUDE.md`).

This environment has no Supabase CLI, Vercel CLI, or associated tokens, so none of the above was provisioned or run against a live project as part of this milestone — only `npm run test:db` (PGlite) and `npm run build` were run.
