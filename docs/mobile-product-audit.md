# GymGenie Mobile Product Audit

Date: 2026-11-02

## Current project

- Standalone Flutter application using Riverpod 2, Supabase Flutter, Hive, a custom named-route router, and a custom Material theme.
- Current feature areas are authentication, splash, exercise browsing, AI workout generation/meal parsing, settings/password management, and trainee-owned progress photos.
- Supabase initialization uses the anon key and Supabase Auth session persistence (PKCE). Environment variables are loaded from `.env`.
- Existing app theme defines a substantial light/dark semantic token set. The rebuild now exposes Light/Dark controls with local persistence and best-effort sync to `user_preferences`.
- App locale selection supports English and Arabic with persisted preferences and framework RTL direction. JSON catalogs cover the role shell, settings/auth key strings, member directory, shared error retry, exercise detail/search labels, and Owner trainee workflows. Some pre-existing AI trainer, exercise, and dialog copy is still hardcoded and needs a full screen-by-screen localization pass.
- Tests cover auth password services, exercise data/presentation, progress photo data/service, locale loading/RTL direction, theme brightness/tokens, and Owner trainee input validation. Owner backend mutations still need staging integration coverage.

## Product and security gaps

- The landing page is a muscle-group exercise catalog, not a Gym Owner, Trainer, or Trainee dashboard.
- Before this rebuild slice, the router exposed registration and guest sign-in paths. Those UI/service entry points have been removed; accounts are owner-provisioned.
- Before this rebuild slice, `AppAuthState.role` trusted Auth metadata and defaulted missing roles to `trainee`. Role selection now loads the authoritative `public.profiles` row and rejects absent, unknown, or inactive profiles.
- Role-specific navigation, Owner member directories, Trainer assigned-trainee list, Trainer and trainee creation, trainee details/edit, assignment changes, subscription workflows, and activation changes are implemented against local backend contracts. Workout/nutrition plans, messaging, notifications, and reports remain outstanding.
- Progress photo service only scopes access to the authenticated trainee's own id, so the trainer-assigned-trainee photo workflow described in the brief is not currently implemented there.
- Current UI includes local AI workout/nutrition behavior. It must not be presented as a saved plan or backend-recorded meal unless a supported persistence API exists.
- `.env` is intentionally excluded from this audit; no credential values were inspected or copied.

## Backend sources inspected

Inspected local schema and reference material in the sibling `GymGenie-Supabase` project. No live Supabase requests, SQL execution, or migration changes were made.

The documented schema includes `profiles` (role and active state), `trainer_profiles`, `trainee_profiles`, `trainer_assignments`, `user_preferences`, `subscriptions`, workout plan/session/log tables, food/diet/meal tables, monthly workout/nutrition summaries, conversations/members/messages, notifications/device tokens, and `progress_photos`. Existing app code directly uses `exercises`, `exercise_images`, `progress_photos`, `avatars`, and `progress-photos`. Local SQL includes messaging RPCs such as `create_direct_conversation` and `create_group_conversation`, plus trainer assignment functions. Existing password-change code invokes `complete-mandatory-password-change` and `admin-reset-password` Edge Functions.

The local database reference is useful evidence, but it cannot prove that the shared live project has every documented migration applied. Backend compatibility still needs a staging validation before any workflow is described as integration-tested.

## Architecture direction

- Keep the mobile app separate from the web repository and use only authenticated Supabase clients under RLS.
- Add authoritative profile loading after authentication. Unknown roles, absent profiles, and inactive accounts must fail closed rather than fall through to trainee access.
- Use a role-selected shell with Owner, Trainer, and Trainee destinations, reusing common profile/settings/chat primitives where backend support is verified.
- Add persistent local and `user_preferences` language/theme settings, with Arabic/English locale direction supplied at the application root.
- Add each business feature against the documented schema and verified RPC signatures, with explicit states for unsupported/missing backend capabilities.

## Implementation status

Phase 2 adds Owner trainee setup using an isolated Auth client (so the Owner session stays active), supported identity/contact edits, assignment and reassignment through the inspected RPC signatures, account status via the existing Edge Function, and subscription create/history/pause/resume/cancel/renew flows. Pause leaves the end date unchanged; the UI derives remaining days from the saved end date. Directories and details select only identity/contact, activation, assignment, and subscription data, and do not request trainee health profiles, progress photos, or meal logs. Complete localization across every legacy screen and staging verification of Owner writes remain outstanding.

## Verification

- `flutter test --no-pub`: passed, 88 tests after adding English/Arabic RTL and theme tests plus Owner validation tests.
- `flutter analyze`: returned exit code 1 with 44 findings (2 warnings and 42 infos); no analyzer errors. Findings include deprecated opacity APIs, unnecessary null assertions, and style/performance suggestions.
- `flutter build apk --debug`: could not run because no Android SDK is installed or configured on this machine.
- No app role journeys were exercised against staging, and no live Supabase queries or database changes were performed.
