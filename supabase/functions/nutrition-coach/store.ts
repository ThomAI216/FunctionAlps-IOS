// The member's own data for the coach: every read and call runs as the signed-in member (row level security, or an RPC
// that answers their own rows only), never with a service key.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2"
import type { CoachStore } from "./coach.ts"
import type { MealRow } from "./food.ts"

export function memberStore(db: SupabaseClient): CoachStore {
  const must = <T>(result: { data: T; error: { message: string } | null }): T => {
    if (result.error) throw new Error(result.error.message)
    return result.data
  }
  const call = async (name: string, args?: Record<string, unknown>): Promise<unknown> => must(await db.rpc(name, args))
  return {
    async patientId() {
      return (await call("current_member_patient_id") as string | null) ?? null
    },
    async hasHealthConsent(lang) {
      const rows = await call("member_pending_consents", { p_locale: lang, p_include_drafts: false }) as { consent_key: string; accepted: boolean }[] | null
      return (rows ?? []).some((r) => r.consent_key === "health_data_processing" && r.accepted === true)
    },
    async profile(patientId) {
      return must(
        await db.from("nb_patient_app_profiles")
          .select("target_calories,target_protein_g,target_carbs_g,target_fat_g,ai_processing_opted_out_at")
          .eq("patient_id", patientId)
          .maybeSingle(),
      )
    },
    async takeQuestion() {
      // Fails (and so refuses) until the migration that counts the questions is applied.
      return await call("member_ai_take", { p_feature: "coach" }) === true
    },
    async meals(patientId, sinceISO) {
      return (must(
        await db.from("nb_meal_logs")
          .select("logged_at,meal_type,analysis_status,total_calories,total_protein_g,total_carbs_g,total_fat_g,total_fiber_g,micronutrient_totals")
          .eq("patient_id", patientId)
          .gte("logged_at", sinceISO)
          .order("logged_at", { ascending: false })
          .limit(100),
      ) ?? []) as MealRow[]
    },
    cards: {
      recipes: (r, limit) =>
        call("member_recipes", {
          p_query: r.query, p_meal: r.meal, p_tags: r.tags.length > 0 ? r.tags : null, p_max_minutes: r.max_minutes, p_nutrient: r.nutrient,
          p_pantry_first: r.pantry_first, p_limit: limit,
        }),
      pantry: () => call("member_pantry"),
      plan: () => call("member_meal_plan", { p_from: null, p_to: null }),
      swapCandidates: (slotId, date) => call("member_swap_candidates", { p_slot: slotId, p_plan_date: date, p_any_meal: false, p_limit: 6 }),
      groceries: () => call("member_home_groceries"),
      foodLife: () => call("member_food_life"),
      async foodDays(timeZone) {
        const { data, error } = await db.functions.invoke("food-day", { body: { days: 7, time_zone: timeZone } })
        if (error) throw new Error("food-day failed")
        return data
      },
      supplements: (day) => call("member_supplement_nutrients", { p_from: day, p_to: day }),
      budget: () => call("member_food_budget"),
      prep: () => call("member_prep_plan"),
    },
  }
}
