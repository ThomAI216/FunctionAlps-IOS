// The real index.ts of a function, served with a network that never leaves the test: our own project answers as `world` says, every other host is
// a paid provider and is written down in `paid`. Import this file before the function: it sets the environment the modules read when they load.
import { AI_ON } from "../../food-day/tests/fixtures.ts"

export const OWN = "https://own.example"
const ENV: Record<string, string | undefined> = {
  ...AI_ON, SUPABASE_URL: OWN, SUPABASE_ANON_KEY: "anon", SUPABASE_SERVICE_ROLE_KEY: "service", OPENAI_API_KEY: "ok", MEAL_AI_PROVIDER: "openai", MEAL_PRICING: "database",
  ANTHROPIC_API_KEY: undefined, ORBI_ANTHROPIC_USER_IDS: undefined, ORBI_OPEN: undefined, SOVEREIGN_VISION_FALLBACK_MODEL: undefined, SOVEREIGN_TEXT_FALLBACK_MODEL: undefined,
}
for (const [k, v] of Object.entries(ENV)) v === undefined ? Deno.env.delete(k) : Deno.env.set(k, v)

type Failure = { status: number; code: string }
export type World = {
  /** Who the auth server says holds the token; null = nobody (the anon key, a forged or an old token). */
  user: string | null
  /** member_ai_take: its answer, or the failure of PostgREST. */
  take: boolean | Failure
  consent: boolean
  aiOff: boolean
  /** What the provider answers: the message content, or a status with this text as its body. */
  model: { status: number; text: string }
  /** Our own project, for what this file does not answer itself. */
  answer?: (method: string, url: URL, body: Record<string, unknown>) => Response | undefined
}
/** What member_ai_take says before the migration: it does not know the feature. */
export const NOT_COUNTED_YET: Failure = { status: 400, code: "22023" }
export const member = (more: Partial<World> = {}): World => ({ user: "u1", take: true, consent: true, aiOff: false, model: { status: 200, text: "{}" }, ...more })

export type Answer = {
  status: number
  // deno-lint-ignore no-explicit-any
  body: any
  paid: { host: string; body: Record<string, unknown> }[]
  /** Calls to our own project: "POST /rest/v1/rpc/x", with the feature or the row's new state. */
  own: string[]
  /** Everything written to the console. */
  logged: string
}

export async function load(index: string) {
  let handler: ((req: Request) => Promise<Response>) | undefined
  const serve = Deno.serve
  // deno-lint-ignore no-explicit-any
  ;(Deno as any).serve = (h: typeof handler) => { handler = h }
  try {
    await import(index)
  } finally {
    // deno-lint-ignore no-explicit-any
    ;(Deno as any).serve = serve
  }

  return async (body: unknown, world: World | null, headers: Record<string, string> = {}, path = "x"): Promise<Answer> => {
    const paid: Answer["paid"] = [], own: string[] = [], logged: string[] = []
    const json = (d: unknown, status = 200) => new Response(JSON.stringify(d), { status, headers: { "content-type": "application/json" } })
    const w = world ?? member({ user: null })
    const network = async (input: string | URL | Request, init?: RequestInit): Promise<Response> => {
      const req = new Request(input, init), url = new URL(req.url), text = await req.text()
      if (url.origin !== OWN) {
        paid.push({ host: url.hostname, body: JSON.parse(text) })
        return w.model.status === 200 ? json({ choices: [{ message: { content: w.model.text } }] }) : new Response(w.model.text, { status: w.model.status })
      }
      const sent = text ? JSON.parse(text) : {}
      own.push([req.method, url.pathname, sent.p_feature ?? sent.analysis_status].filter(Boolean).join(" "))
      const mine = w.answer?.(req.method, url, sent)
      if (mine) return mine
      if (url.pathname === "/auth/v1/user") return w.user && req.headers.get("authorization") === "Bearer token" ? json({ id: w.user, aud: "authenticated" }) : json({ code: 403, msg: "invalid" }, 403)
      switch (url.pathname.replace("/rest/v1/", "")) {
        case "rpc/member_ai_take": return typeof w.take === "boolean" ? json(w.take) : json({ code: w.take.code, message: "feature must be one of: coach, talk" }, w.take.status)
        case "rpc/current_member_patient_id": return json("p1")
        case "rpc/member_pending_consents": return json([{ consent_key: "health_data_processing", accepted: w.consent }])
        case "nb_patient_app_profiles": return json([{ ai_processing_opted_out_at: w.aiOff ? "2026-12-01T00:00:00Z" : null }])
        default: return json([])
      }
    }
    const real = { fetch: globalThis.fetch, log: console.log, warn: console.warn, error: console.error }
    globalThis.fetch = network as typeof fetch
    console.log = console.warn = console.error = (...a: unknown[]) => { logged.push(a.map((x) => (x instanceof Error ? x.stack : String(x))).join(" ")) }
    try {
      const res = await handler!(new Request(`${OWN}/functions/v1/${path}`, {
        method: "POST", headers: { "content-type": "application/json", ...(world ? { authorization: "Bearer token" } : {}), ...headers }, body: typeof body === "string" ? body : JSON.stringify(body),
      }))
      const text = await res.text()
      let answer: unknown = text
      try { answer = JSON.parse(text) } catch { /* plain text */ }
      return { status: res.status, body: answer, paid, own, logged: logged.join("\n") }
    } finally {
      globalThis.fetch = real.fetch
      Object.assign(console, { log: real.log, warn: real.warn, error: real.error })
    }
  }
}
