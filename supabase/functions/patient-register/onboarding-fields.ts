// The onboarding fields a registration may copy into the member's first `nb_patient_app_profiles` row.
//
// The row is written with the service role, which ignores column grants, so the list here is the
// grant: exactly the columns a member may INSERT on their own row (migrations 20260819e in MEMBERS and
// 20261016_app_profile_onboarding_source_grant here), minus the ones the server sets itself (id,
// patient_id, created_at, updated_at). Entitlement and lifecycle columns are never on it. Any other
// key is dropped silently, so an older app that sends extra keys still registers.
// PURE LEAF: no imports.

export const ONBOARDING_FIELDS: readonly string[] = [
  "activity_level",
  "adult_check_last_failed_at",
  "adult_confirmation_source",
  "adult_confirmed_at",
  "app_age",
  "app_height_cm",
  "app_sex",
  "app_weight_kg",
  "avg_steps_per_day",
  "consent_marketing",
  "current_complaints",
  "custom_calorie_offset_kcal",
  "custom_supplements",
  "dietary_pattern",
  "estimated_body_fat_percent",
  "goal_mode",
  "health_goals",
  "locale",
  "macros_customized",
  "meals_per_day",
  "onboarding_completed_at",
  "onboarding_source",
  "self_reported_supplements",
  "session_duration_min",
  "snacks_per_day",
  "target_calories",
  "target_carbs_g",
  "target_fat_g",
  "target_protein_g",
  "tdee_kcal",
  "timezone",
  "timezone_source",
  "weekly_workout_frequency",
  "workout_type",
]

const ALLOWED = new Set(ONBOARDING_FIELDS)

export function pickOnboardingFields(input: unknown): Record<string, unknown> {
  const out: Record<string, unknown> = {}
  if (!input || typeof input !== "object" || Array.isArray(input)) return out
  for (const [key, value] of Object.entries(input as Record<string, unknown>)) {
    if (ALLOWED.has(key)) out[key] = value
  }
  return out
}
