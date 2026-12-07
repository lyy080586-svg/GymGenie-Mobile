# Mobile Backend Compatibility

Date: 2026-11-02

## Verified from local backend source

No live project was queried. Table, column, policy, and Edge Function references below were inspected in the sibling `GymGenie-Supabase` schema, migrations, and documentation.

| Mobile capability | Backend contract used | Status |
|---|---|---|
| Role and active-account resolution | `profiles`: `id`, `email`, `full_name`, `role`, `avatar_url`, `is_active` | Wired through authenticated Supabase client; RLS applies |
| Owner member directories | `profiles`, role-filtered and paginated to 50 rows | Wired; reads only identity/contact/activation fields |
| Trainer assigned trainees | `trainer_assignments` filtered by current `trainer_id` and `is_active`, then `profiles` filtered to returned trainee IDs | Wired; no unassigned IDs are requested |
| Language and theme preferences | `user_preferences`: `id`, `language`, `theme` | Wired; local Hive value applies immediately, remote read/write follows the authenticated user under RLS |
| Trainer account creation | Edge Function `create-staff-account`; request includes `email`, `password`, `full_name`, `role: trainer`, optional `phone`; success contract is `success: true` with `trainer` object | Wired; requires the function to be deployed and owner authorization to succeed |
| Member activation/deactivation | Edge Function `toggle-account-status`; request includes `profile_id`, `is_active`; UI accepts only an HTTP success response with `success: true` | Wired without a direct-write fallback; ambiguous responses require refresh/verification |
| Owner trainee account creation | Isolated Supabase Auth client using the configured anon key, Auth profile trigger, then `profiles`, optional assignment RPC, and Owner-RLS subscription insert/history insert | Wired to contracts found in local web/schema source; existing accounts are rejected; partial setup is surfaced so remaining setup can continue from trainee details; not exercised against staging |
| Owner assignment/reassignment | RPC `assign_trainer_to_trainee(p_trainer_id UUID, p_trainee_id UUID) RETURNS UUID`; removal via `terminate_trainer_assignment(p_trainee_id UUID) RETURNS VOID` | Wired using inspected local signatures; not live-verified |
| Owner subscription management | `subscriptions` and `subscription_history`; direct RLS status/end-date writes with selected-row confirmation; status changes call `toggle-account-status` for cancel/renew | Create, pause, resume, cancel, renew, history, and remaining-days UI wired; not live-verified |
| Owner trainee details/edit | `profiles` identity/contact fields, active assignment, subscriptions/history | Does not query `trainee_profiles`, progress photos, or meal logs; freeform history notes are not selected |
| Exercise library (existing feature) | `exercises` columns include `muscle_group`, `reps`, `thumbnail_url`; `exercise_images` includes `image_url`, `step_number` | Existing mobile query fields match local schema |
| Progress photos (existing trainee feature) | `progress_photos` and private `progress-photos` bucket | Existing service scopes access to the signed-in trainee's own folder; trainer viewing is not yet wired in this rebuild |
| Profile pictures | `profiles.avatar_url`, public `avatars` bucket; JPEG/PNG/WebP/GIF up to 5 MiB | Mobile uploads under the authenticated user's UUID-prefixed path, updates `avatar_url`, then best-effort removes the prior owned object; locally verified only |

## Documented but not yet integrated in the rebuilt mobile experience

The local backend reference documents subscription/history tables; workout plan, day, exercise, session, and log tables; food, diet plan, meal, and summary tables; conversations, members, messages, notifications, device tokens; and related RLS. These are not currently used by the role shell's product screens.

Messaging RPCs, workout plans/sessions/logs, nutrition plans/meals, and notifications remain outside the Owner Phase 2 screens. Assignment RPCs are now used from the Owner trainee management flow, based on their local definitions.

## Phase 3 contract audit (local source only)

The sibling Web services and Supabase migrations document `workout_plans`, `workout_days`, and `workout_plan_exercises`, plus `diet_plans`, `diet_plan_meals`, `diet_meal_items`, and `foods`. Trainer policies in local migrations constrain plan writes with `is_trainer_of(auth.uid(), trainee_id)` and child writes through the parent plan. This is evidence of intended authorization only; it does not verify the deployed policies.

The local schema supports workout plan name, `weekly`/`monthly` duration, active flag and optional dates; days have weekday/name/order; prescribed exercises have exercise id, sets, repetitions, order and notes. It has no target weight or rest-duration columns. `foods` stores calories, protein and carbohydrates per 100g, with no fat field. Nutrition plans store calorie, protein and carb targets, meal weekday/order, and food quantity in grams. Mobile daily totals aggregate meals by saved `day_of_week` (0–6); meals with a null weekday remain unassigned and are excluded from per-day totals. Totals mark missing food nutrient records incomplete. Reordering writes the existing `sort_order` field within a plan, day, or meal parent. These features are client-implemented against local contracts only; deployed RLS and behavior remain unverified. Fat, target weight, and rest-duration values are not represented.

The exercise shape differs between local references: the consolidated `supabase/schema.sql` and this compatibility summary list `muscle_group`, `reps`, `tips`, `mistakes`, `thumbnail_url`, and `youtube_url`, while migration `00001_initial_schema.sql` declares `description`, `video_url`, `image_url`, and `created_by` instead. The Trainee nested read therefore selects only the shared exercise fields `id`, `name`, and `description`, alongside prescribed plan notes. Confirm the deployed exercise columns during staging before adding optional metadata to this query.

## Known backend validation dependency

Local source cannot establish whether `create-staff-account`, `toggle-account-status`, assignment RPCs, the documented migrations, or their RLS policies are currently deployed in the shared Supabase project. Validate these flows against a safe staging project. No schema mismatch was found for the profile fields, assignment fields, subscription fields, or exercise columns used by this implementation. No SQL or migration was executed or modified.

## Profile picture upload (local contract only)

The Mobile upload uses the existing public `avatars` bucket and `profiles.avatar_url`. Local storage migrations define a 5,242,880-byte ceiling, JPEG/PNG/WebP/GIF MIME allowlist, and insert/update/delete policies scoped to names prefixed by the authenticated user's UUID. The client independently checks the authenticated user ID before upload and only attempts old-object cleanup for a parsed URL in the `avatars` bucket whose path has that user's prefix. The profile update uses the authenticated Supabase client; deployed RLS behavior has not been tested.

New filenames include the user's ID and a microsecond timestamp, so the URL changes on replacement and the image cache naturally keys the new object separately. Mobile invalidates its current-profile provider after a successful update. Chat, people, Owner details, and the Owner overview load avatar URLs from their existing profile projections/queries. Local migrations publish chat tables, but do not publish `profiles` to Realtime; an already-open screen on another device may keep its prior profile projection until it fetches again. Immediate cross-device refresh and two-account authorization remain staging checks. The Web reference also uses `avatars` and `profiles.avatar_url`; this Mobile path follows that schema but uses safer upload/update/delete ordering than Web's current pre-upload deletion sequence.

## Owner and Trainer chat contract (local source only)

The mobile shell previously routed Owner and Trainer chat destinations to the generic unavailable-module screen; it had no chat repository, message model, or realtime listener. The replacement mobile chat uses the Web implementation's `conversation_members`, `conversations`, `messages`, `conversation_member_profiles`, and `discoverable_profiles` contracts. It calls `create_direct_conversation(p_user_a, p_user_b)` and `create_group_conversation(p_member_ids, p_name)` with the parameter names/signatures from the local `00017_messaging_system_repair.sql`. Message insert fields are `conversation_id`, authenticated `sender_id`, and text `content`; reads are ordered by `created_at`, and history follows the Web client's 30-day window. Realtime listens to `public.messages` INSERT events filtered to the opened conversation, and the stream is removed when the conversation or screen is left.

The local `00017` migration documents member-only conversation/message policies, sender identity validation, RPC communication eligibility, a safe identity-only member view, and discoverable contacts filtered by `can_communicate`. This is evidence of intended local authorization, not verification that the deployed project has these migrations/policies or the Realtime publication. Staging must confirm Owner/Trainer membership enforcement, RPC deployment, grants, and publication before claiming deployed security or delivery. Chat client queries select identity and chat content only; they do not request health profiles, progress photos, or meal logs. No SQL, migrations, backend code, or live Supabase operations were performed.
