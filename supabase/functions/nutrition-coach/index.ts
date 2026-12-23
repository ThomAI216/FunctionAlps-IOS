// nutrition-coach — serves ./coach.ts (validation, barriers, context, prompt and parse live there and in ./guard.ts,
// unit-tested). verify_jwt stays ON (not in NO_JWT), and the caller must also be a signed-in member: the anon key is
// a valid JWT too. Every read below runs as that member (row level security), never with a service key.
// NOT LIVE: see docs/nutrition-coach.md. Without the NUTRITION_COACH_ENABLED secret and the limit (member_ai_take) it refuses.
import { createUserScopedClient } from "../_shared/supabase.ts"
import { claudeFor, orbiOpen } from "../_shared/orbi-anthropic.ts"
import { runCoach } from "./coach.ts"
import { LIMITS } from "./food.ts"
import { memberStore } from "./store.ts"

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
}
const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } })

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
    const enabled = Deno.env.get("NUTRITION_COACH_ENABLED") === "true"
    // The app asks whether to show the way in. Nothing is read or counted.
    // `choice`: Orbi is there for them once they say yes to Claude.
    const claude = await claudeFor(db, user.id)
    if (body && typeof body === "object" && (body as { probe?: unknown }).probe === true) return json({ open: enabled || claude, choice: !claude && orbiOpen() })
    const result = await runCoach(body, memberStore(db), { enabled, claude })
    return json(result.body, result.status)
  } catch (err) {
    // Database and network errors only: no message text passes through here.
    console.error("[nutrition-coach]", String(err).slice(0, 200))
    return json({ error: "unavailable" }, 503)
  }
})
