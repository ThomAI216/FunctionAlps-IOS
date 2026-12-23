// The door of the three food functions: POST only, a signed-in member (the anon key is a valid JWT too), a bounded body.
// Every read behind it runs as that member. Nothing the member wrote or photographed is ever logged.
import { createUserScopedClient } from "../_shared/supabase.ts"
import type { Result } from "./day.ts"
import type { Db } from "./member.ts"

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
}
const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } })

export function memberDoor(name: string, maxChars: number, run: (body: unknown, db: Db, userId: string) => Promise<Result>) {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response(null, { headers: CORS })
    if (req.method !== "POST") return json({ error: "Method not allowed" }, 405)
    try {
      const client = createUserScopedClient(req)
      const { data: { user }, error } = await client.auth.getUser()
      if (error || !user) return json({ error: "Unauthorized" }, 401)
      const text = await req.text()
      if (text.length > maxChars) return json({ error: "too_large" }, 413)
      let body: unknown = null
      try {
        body = JSON.parse(text)
      } catch {
        return json({ error: "bad_request" }, 400)
      }
      const result = await run(body, client as unknown as Db, user.id)
      return json(result.body, result.status)
    } catch (err) {
      // Our own fixed messages and network errors only: no member text passes through here.
      console.error(`[${name}]`, err instanceof Error ? `${err.name}: ${err.message}`.slice(0, 120) : "error")
      return json({ error: "unavailable" }, 503)
    }
  }
}
