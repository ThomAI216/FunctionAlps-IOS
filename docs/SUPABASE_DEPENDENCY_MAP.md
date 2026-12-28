# SUPABASE_DEPENDENCY_MAP — everything the patient app depends on in CM OS

Project: Supabase **CM OS** `ndojytvvlvlbgtodujkf` (eu-north-1, Postgres 17), shared by all five FunctionAlps apps. Raw evidence and per-file line numbers: `audit/app-backend-census.md`, `audit/app-auth-data.md`.

Legend for "belongs in": **Frontend** = client concern, **Backend** = server logic (edge fn / RPC / trigger), **API** = should sit behind the FunctionAlps API boundary, **Infra** = hosting/config.

## 1. Database queries (PostgREST from the client, RLS-scoped to the member's own `patient_id`)
41 tables. Full per-file table in the census §1. Summary by plane:

| Plane | Tables | Belongs in | iOS M1 |
|---|---|---|---|
| App profile | `nb_patient_app_profiles` (R/W; column-scoped grants, UPDATE-then-INSERT never upsert) | Frontend read / **API** for writes | read |
| Meals | `nb_meal_logs` (R/W), `nb_meal_reactions` (R/W), `nb_favorite_meals`, `nb_patient_food_aliases`, `nb_food_items`, `nb_food_products`, `nb_nutrients` + `nutrient_reference_intakes_daily` (dictionary and EFSA reference rows, authenticated-readable, read by the meal Nutrients card, 2026-11-14) | Frontend read; writes stay client-side under RLS for now | read `nb_meal_logs` |
| Check-ins | `patient_daily_checkins` (R/W, 10 files), `patient_daily_checkin_events`, `patient_checkin_moments`, `nb_checkin_events`, `nb_checkin_custom_pills` | Frontend read/write under RLS | read today |
| Reports / tips / patterns | `nb_report_content`, `nb_report_interpretations`, `nb_score_tips`, `nb_user_patterns`, `nb_reports` (RETIRED), `nb_weekly_themes` (orphan) | Backend-written, client read | — |
| Plan / habits | `care_plans`, `care_plan_items` (patient-safe columns only), `care_plan_phases`, `care_plan_goals`, `care_plan_item_gates`, `habits`, `habit_completions`, `habit_offers`, `habit_bank`, `habit_notes`, `state_responses`, `supplement_plans`, `supplement_logs` | mixed; gate logic is Backend (`evaluate-gates`) | — |
| Library | `library_tracks`, `library_track_lessons`, `member_library_access`, `member_lesson_progress`, `patient_track_priority` | via RPCs (below) | — |
| Library · the show (2026-10-03) | `member_lesson_progress` only: SELECT `content_slug, completed_at` where `track_id is null` and `content_slug like 'show:*'`; INSERT `{patient_id, track_id: null, content_slug: 'show:<slug>:day:<n>'}` (the same self-insert RLS and partial unique index the standalone-resource opens use; 23505 = already done). No new table, no RPC. The episodes themselves come from CLINICAL's web API, not CM OS | Frontend under RLS (same as the members web) | read + write |
| Access / consent | `member_entitlements` (R), `nb_app_consents` (legacy R), `consent_definitions`/`consent_audit` (via RPCs) | **Backend** — entitlement window is currently an app-side rule (3-day discovery) | — |
| Messaging | `patient_messages` (explicit column list — never `*`, AI-draft columns live in the same table), `patient_notifications` (dark), `patient_notification_preferences` | Frontend read; mark-read via RPC | unread count |
| Identity | `patients` (`id, clinic_id` by `auth_user_id`), `patient_intake_questionnaire`, `patient_resource_assignments` | — | — |
| Wearables | `wearable_daily_labeled` (view), `wearable_connections` | Backend | — |
| Legacy 057 plane | `profiles`, `meals`, `checkins`, `gut_checkins`, `consents`, `reports`, `assessment_responses`, `user_patterns` — read-only since mig 061, **not used** | — | never |

Direct browser/app → table interactions that a future API boundary should absorb first: all **writes** (`nb_meal_logs`, `nb_meal_reactions`, `patient_daily_checkins`, `patient_checkin_moments`, `habit_*`, `supplement_logs`, `nb_patient_app_profiles`) because each carries schema-shape knowledge (column grants, upsert rules, PGRST204 traps) that today lives in client comments.

## 2. Authentication
- Supabase Auth (GoTrue): password grant, sign-up with `user_metadata {first_name,last_name,phone}`, Google OAuth (web-only as written), `resetPasswordForEmail` (web redirect only). No magic link, no biometrics.
- Session storage: **AsyncStorage** (plaintext) — `expo-secure-store` installed but unused. iOS: Keychain.
- Identity convention: `patientId = public.patients.id` from `user_metadata.patient_id` → RPC `current_member_patient_id()` → edge fn `patient-register`.
- Belongs in: Frontend (token handling) + Backend (`patient-register`, metadata stamping). API-boundary candidate: `/auth/*` façade later.

## 3. Storage
One bucket, **`meal-images`** (private): `upload` (`uid/…jpg`), `createSignedUrl`, `remove`; purged by `delete-account`. Belongs in: Frontend (upload) + Backend (signed URL policy). iOS Phase D.

## 4. Realtime
Two channels: `plan-habits-${patientId}` (`habits` INSERT/UPDATE) and `meal-analysis-${mealLogId}` (`nb_meal_logs` UPDATE while analysis runs). Belongs in: Frontend. iOS Phase D (polling is an acceptable first implementation; Supabase Realtime is websockets + Phoenix protocol — not needed for M1).

## 5. RPC / Postgres functions (client-called)
`current_member_patient_id()`, `email_exists(p_email)` (**service role only since CLINICAL 276, 2026-11-03**; the iOS app no longer calls it), `member_pending_consents(p_locale,p_include_drafts)`, `record_consent(...)`, `record_consent_batch(...)`, `revoke_consent(...)`, `confirm_member_adult(...)`, `current_member_is_adult()`, `member_library_stage()`, `member_library_list()`, `member_library_get(p_slug)`, `member_mark_messages_read()`. Server-only: `canonical_email_hash`, `grant_member_entitlement`, `pii_*`, `app_daily_stats`, `match_food_items/products`, `food_lines_nutrition_cat(p_lines, p_servings)` (called by `analyze-meal` once per meal for catalogue-matched foods, 2026-11-14; `current_catalogue_version` is not called, the version comes back in the result), `compute_macro_targets` (trigger), `compute_user_patterns`. Belongs in: Backend. iOS M1 uses `current_member_patient_id`.

## 6. RLS policies
On for every table; dual pattern `service_role_bypass_*` + member self-select on `patient_id` (via `patients.auth_user_id = auth.uid()`); column-scoped grants on `nb_patient_app_profiles` (patient_id INSERT-only), `member_entitlements` read-only for clients, `patient_messages` row-scoped (hence explicit column lists), `patient_checkin_moments` writes limited to today/yesterday in the member's timezone. Belongs in: Backend/Infra. **Never trust the client**: the iOS app relies on these, adds nothing.

## 7. Edge Functions (33 in repo; 17 invoked by the app)
Client-invoked: `analyze-meal`, `preprocess-meal`, `resolve-foods`, `transcribe-audio`, `patient-register`, `q1-complete`, `member-feedback`, `evaluate-gates`, `delete-account`, `message-notify`, `generate-score-tip`, `thryve-connect`, `movement-report`, `sleep-report`, `mind-report` (+ 4 dark AI stubs). Server-only: `retry-meal-analysis`, `daily-checkin-reminder`, `send-review-digest`, `thryve-sync`, `thryve-webhook`, `wearable-ingest`, `member-pii`, `clinician-pii`, `pii-backfill`, `resolve-patient`, `generate-report` (cron), retired `generate-daily-report`/`generate-periodic-report`. AI provider: **Infomaniak** (Mistral-Small, Gemma vision, Qwen, Whisper); meal identification switchable to **OpenAI** `gpt-5.4-mini` via `MEAL_AI_PROVIDER=openai` (2026-09-27, `analyze-meal` / `retry-meal-analysis` now in this repo). Belongs in: Backend. These ARE the de-facto FunctionAlps API today; iOS calls them through `EdgeFunctionClient` (none needed in M1).
Repo-vs-prod drift flagged: `generate-score-tip` and the retired report functions are behind production; `patient-register` and `sovereign-crypto.ts` are copy-pasted across repos.

**2026-11-04 — Qwen 3.8 and the Expo retirement (this repo now owns these slugs).** Infomaniak retires Qwen3.5-122B (the `qwen3` alias) on 2026-11-23; every sovereign text call here defaults to the full id `Qwen/Qwen3.8-27B-FP8` (`SOVEREIGN_CHAT_MODEL` overrides) and sends `reasoning_effort: "none"` (Qwen 3.8 thinks by default). Meal photos and words stay on OpenAI while `MEAL_AI_PROVIDER=openai`.
- `preprocess-meal` (the voice-meal parser the Swift app calls) moved here from FunctionAlps-APP and off Mistral-Small onto Qwen 3.8; the old `INFOMANIAK_TEXT_MODEL` secret is no longer read. Tests: `supabase/functions/preprocess-meal/tests/`.
- Retired as 410 stubs (no live caller — checked in the Swift app, MEMBERS, STUDIO, WEBSITE, CLINICAL and the function logs): `generate-report`, `generate-periodic-report`, `generate-daily-report`, `generate-score-tip`, `q1-complete`, `sleep-report`, `movement-report`, `mind-report`, plus the open AI pass-throughs `claude-proxy-ts` (Anthropic), `smart-responder` and `embed-text-ts` (OpenAI), and the unused `smart-action`, `search-knowledge`. The Expo web build on Vercel (`functionalps-app`) is their only remaining caller and now gets 410.
- They deploy from this repo on merge to `main` (the deploy workflow takes every touched function); FunctionAlps-APP must not redeploy them.
- **2026-12-18 — `checkin-extract`** (new, this repo; client-invoked by the daily check-in's "Tell us about your day"): the member's note + a menu of the check-in's questions → the answers the words give. Qwen 3.8 on Infomaniak (`SOVEREIGN_CHAT_MODEL`, `INFOMANIAK_AI_API_KEY`); verify_jwt ON and `auth.getUser()` required; writes nothing; never logs the note. Tests: `supabase/functions/checkin-extract/tests/`. Deploys on merge to `main` like the rest.
- **2026-12-28 — the three AI doors ask who is calling** (an authorised attack had `preprocess-meal` and `analyze-meal` answer anybody on our keys). `analyze-meal`, `preprocess-meal` and `checkin-extract` go through `food-day/http.ts › memberDoor` (`auth.getUser()`, a bounded body), then bounds on words, photos and menu, an `imageUrl` only in our own storage, and the day's count (`_shared/ai-count.ts`, features `meal` · `meal_words` · `checkin_words`; no count until migration `20261228100000_meal_words_limits.sql` is applied). `verify_jwt` stays off for the first two: to turn it on, take them out of `NO_JWT` in `deploy-edge-functions.yml` AND change the live setting in the same step, or the deploy's verify step fails. No provider text in logs or answers.
- **2026-12-28 — `retry-meal-analysis` no longer trusts the row** (a member can write their own meal rows; the worker reads with the service role): a photo is downloaded only from the owner's folder in `meal-images` (login id, or patient id for old photos, looked up from `patient_id`), else `needs_input` with `PHOTO_REFUSED`; at most 3 meals of one member a run, and 60 analysed meals in 24 h counted from the rows (`DAILY_LIMIT`; `_shared/meals/worker-guard.ts`). The daily count can be got round by somebody who rewrites their rows: a hard one needs a counter only the server writes.
- **2026-12-28 — flood limits.** `wearable-vendor-webhook`: a body limit per vendor (413), nothing stored about a user we do not know, Withings behind `WITHINGS_WEBHOOK_TOKEN` (docs/DEPLOYMENT.md). `wearable-ingest`: 8 MB and 20,000 rows a request (413), 1,000 requests a day per member (429); the raw copy is kept whole up to 1 MB and 200 a day, the rows always. `patient-register`: of `onboardingData` only `locale` reaches the profile; the copies in MEMBERS, CLINICAL and FunctionAlps-APP are still to be synced. Every call to a vendor, to Apple's push service and to the text model has a time limit (10 to 25 s).
- Still NOT here: `member-daily-insight` and `derive-activity-level` (both `qwen3`) belong to FunctionAlps-MEMBERS.

## 8. Cron / scheduled jobs
pg_cron → edge functions: `retry-meal-analysis` (every minute), `daily-checkin-reminder` (*/30), `send-review-digest` (nightly), `thryve-sync`, `generate-report` (crons 12/13/15), `message-notify` sweep (15 min). Belongs in: Infra/Backend. No iOS impact.

## 9. Webhooks
`thryve-webhook` (static `THRYVE_WEBHOOK_AUTH`). Belongs in: Backend.

## 10. SDK usage
`@supabase/supabase-js` everywhere (`lib/supabase/client.ts` singleton): `.from`, `.rpc`, `.functions.invoke`, `.storage`, `.channel`, `auth.*`. iOS: **no SDK** — `SupabaseAuthClient`, `PostgRESTClient`, `EdgeFunctionClient` over URLSession, confined to `Core/`.

## 11. Direct REST usage
None (`fetch` to `/functions/v1/` not found).

## 12. Environment variables
Client: `EXPO_PUBLIC_SUPABASE_URL`, `EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY`/`_ANON_KEY` (**hard-coded CM OS fallbacks in source**), feature flags (`ENABLE_AI_CHAT`, `ENABLE_FR`, `ENABLE_CONSENT_GATE`, `CONSENT_INCLUDE_DRAFTS`, `ENABLE_ONBOARDING_GATE`, `ONBOARDING_TARGET`, `DISABLE_ACCESS_GATE`, `ENABLE_COVERAGE_NUDGE`), `BOOKING_URL`, `MEMBERS_ONBOARDING_URL`, `MEMBERS_REQUEST_URL`. Server (Deno): Infomaniak keys/models, `REPORT_SECRET`, `RESOLVE_SECRET`, `SOVEREIGN_KEK_HEX`, `SUPABASE_SERVICE_ROLE_KEY`, SMTP, Thryve. iOS: `FA_SUPABASE_URL`, `FA_SUPABASE_PUBLISHABLE_KEY`, `FA_API_BASE_URL`, `FA_ENVIRONMENT_NAME` via xcconfig; **no server secret ever**.

## 13. Admin / service-role operations
Only inside edge functions (`resolvePatientId` uses `getUser(token)` on the service client because legacy anon JWTs are disabled on this project; writes after ownership checks). Never in any client. iOS: same rule, enforced by `CLAUDE.md` rule 4 and `.claude/settings.json` deny list.
