// checkin-extract — serves ./extract.ts (the request, the menu check and the parse live there, unit-tested).
// verify_jwt stays ON (not in NO_JWT), and the caller must also be a signed-in member: the anon key is a valid
// JWT too, and this function spends AI credit on whatever it is sent.
import { claudeFor } from "../_shared/orbi-anthropic.ts"
import { createUserScopedClient } from "../_shared/supabase.ts"
import { extractFromNote, type ExtractInput } from "./extract.ts"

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
    const { status, body } = await extractFromNote((await req.json()) as ExtractInput, await claudeFor(db, user.id))
    return json(body, status)
  } catch (err) {
    console.error("[checkin-extract]", String(err).slice(0, 300))
    return json({ error: "Extraction failed" }, 500)
  }
})
