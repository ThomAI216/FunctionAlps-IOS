// nutrition-coach — serves ./coach.ts (validation, barriers, context, prompt and parse live there and in ./guard.ts,
// unit-tested). verify_jwt stays ON (not in NO_JWT), and the caller must also be a signed-in member: the anon key is
// a valid JWT too. Every read below runs as that member (row level security), never with a service key.
// NOT LIVE: see docs/nutrition-coach.md. Without the NUTRITION_COACH_ENABLED secret and the limit table it refuses.
import { createUserScopedClient } from "../_shared/supabase.ts"
import { type CoachStore, LIMITS, type MealRow, runCoach } from "./coach.ts"

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
}
const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } })

function memberStore(db: ReturnType<typeof createUserScopedClient>): CoachStore {
  const must = <T>(result: { data: T; error: { message: string } | null }): T => {
    if (result.error) throw new Error(result.error.message)
    return result.data
  }
  return {
    async patientId() {
      return (must(await db.rpc("current_member_patient_id")) as string | null) ?? null
    },
    async hasHealthConsent(lang) {
      const rows = must(await db.rpc("member_pending_consents", { p_locale: lang, p_include_drafts: false })) as
        | { consent_key: string; accepted: boolean }[]
        | null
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
      // Fails (and so refuses) until the limit migration is applied.
      return must(await db.rpc("member_coach_take")) === true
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
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS })
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405)
  try {
    const db = createUserScopedClient(req)
    const { data: { user }, error } = await db.auth.getUser()
    if (error || !user) return json({ error: "Unauthorized" }, 401)
    const text = await req.text()
    if (text.length > LIMITS.bodyChars) return json({ error: "bad_request" }, 413)
    let body: unknown = null
    try {
      body = JSON.parse(text)
    } catch {
      return json({ error: "bad_request" }, 400)
    }
    const result = await runCoach(body, memberStore(db), { enabled: Deno.env.get("NUTRITION_COACH_ENABLED") === "true" })
    return json(result.body, result.status)
  } catch (err) {
    // Database and network errors only: no message text passes through here.
    console.error("[nutrition-coach]", String(err).slice(0, 200))
    return json({ error: "unavailable" }, 503)
  }
})
