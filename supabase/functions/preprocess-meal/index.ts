// preprocess-meal — serves ./preprocess.ts (the request and the parse live there, unit-tested).
// verify_jwt is OFF in production (listed in NO_JWT in .github/workflows/deploy-edge-functions.yml),
// so the caller is checked here: a signed-in user and a bounded body, before the model is called.
import { preprocessTranscript, type PreprocessInput } from "./preprocess.ts"
import { readJsonCapped, verifiedUserId } from "../_shared/auth.ts"

// A spoken meal is a few hundred characters; the transcript itself is cut in preprocess.ts.
const MAX_BODY_BYTES = 64 * 1024

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
}
const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } })

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS })
  if (!(await verifiedUserId(req))) return json({ error: "unauthorized" }, 401)
  const read = await readJsonCapped(req, MAX_BODY_BYTES)
  if (!read.ok) return json({ error: read.error }, read.status)
  try {
    const { status, body } = await preprocessTranscript((read.value ?? {}) as PreprocessInput)
    return json(body, status)
  } catch (err) {
    console.error("[preprocess-meal]", err)
    return json({ error: "Preprocessing failed", details: String(err) }, 500)
  }
})
