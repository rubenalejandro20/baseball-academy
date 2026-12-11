-- ============================================================
-- Milestone 7 — Coach Routine Editor: RLS access
-- ============================================================
-- Run AFTER 0008_coach_physician_rls_cutover.sql. Grants a plain coach
-- the access the Coach Portal's new Routine Editor (/coach/routines)
-- needs, without touching anything 0008 locked down for athletes,
-- weekly_plans, or assigned_exercises.
--
-- DO NOT RUN AGAINST PRODUCTION YET. Local-repo/local-test-only pending
-- review, same posture as 0004/0007/0008/0009-0012.
--
-- WHY THIS IS NEEDED: 0008 deliberately dropped a plain coach's access to
-- every physician/trainer-domain table, including activity_routines and
-- exercises (verified in the test suite — "POST-0008: plain coach's
-- activity_routines access drops to ZERO"). That was correct at the time
-- (Milestone 4 had no coach-facing training-content feature yet to
-- justify restoring it). This migration is the deliberate, scoped
-- re-opening for exactly one feature: the coach routine editor.
--
-- SECTION 1 — activity_routines: coach gets the SAME org-scoped full
-- CRUD administrator/physician already have. This table carries no
-- athlete_id (it's an org-wide template keyed by activity + session
-- type, not a per-athlete assignment — see 0004), so there is no
-- per-athlete access question here: a coach managing their academy's
-- routines is exactly the feature being built.
--
-- SECTION 2 — exercises: coach gets READ-ONLY access (own org's
-- exercises plus global/shared ones with organization_id IS NULL), so
-- the routine editor's "add exercise" picker has something to list.
-- Deliberately added as a SEPARATE, SELECT-only policy rather than by
-- editing the existing "Staff org access - exercises" FOR ALL policy:
-- a FOR ALL policy's USING clause alone governs DELETE eligibility (only
-- WITH CHECK is additionally consulted for INSERT/UPDATE), so folding
-- coach into that policy's USING side would have silently also granted
-- coach the ability to DELETE exercises. Keeping this as its own
-- SELECT-only policy makes "coach can read, never write, the exercise
-- library" true by construction, not by hoping USING/WITH CHECK stay in
-- sync. Exercise library management (create/edit/delete) remains
-- administrator/physician-only, unchanged.
--
-- NOT TOUCHED, BY DESIGN: athletes, weekly_plans, assigned_exercises —
-- none of them are read by the routine editor, and 0008's lockdown on
-- them stands exactly as-is. The booking/scheduling domain (0009-0012)
-- and the existing admin/athlete-PIN flows are untouched by this file.
-- ============================================================

BEGIN;

-- ─────────────────────────────────────────────
-- SECTION 1 — activity_routines
-- Expected end state: administrator, physician, and coach all get full
-- org-scoped CRUD; Super User unchanged; everyone else, unchanged (none).
-- ─────────────────────────────────────────────
drop policy if exists "Staff org access - activity_routines" on activity_routines;

create policy "Staff org access - activity_routines"
  on activity_routines for all to authenticated
  using ((organization_id = current_org_id() and (is_org_administrator() or is_org_physician() or is_org_coach())) or is_super_user())
  with check ((organization_id = current_org_id() and (is_org_administrator() or is_org_physician() or is_org_coach())) or is_super_user());

-- ROLLBACK for this section only, if needed:
--   drop policy if exists "Staff org access - activity_routines" on activity_routines;
--   create policy "Staff org access - activity_routines" on activity_routines for all to authenticated
--     using ((organization_id = current_org_id() and (is_org_administrator() or is_org_physician())) or is_super_user())
--     with check ((organization_id = current_org_id() and (is_org_administrator() or is_org_physician())) or is_super_user());


-- ─────────────────────────────────────────────
-- SECTION 2 — exercises (additive read-only policy for coach)
-- Expected end state: coach can SELECT own-org + global exercises; coach
-- still cannot INSERT/UPDATE/DELETE (no coach-write policy exists at
-- all, on any command). The pre-existing "Staff org access - exercises"
-- policy is completely untouched.
-- ─────────────────────────────────────────────
drop policy if exists "Coach read access - exercises" on exercises;

create policy "Coach read access - exercises"
  on exercises for select to authenticated
  using ((organization_id = current_org_id() or organization_id is null) and is_org_coach());

-- ROLLBACK for this section only, if needed:
--   drop policy if exists "Coach read access - exercises" on exercises;

COMMIT;
