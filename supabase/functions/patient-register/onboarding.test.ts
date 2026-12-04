// patient-register writes the member's first profile row with the service role, so it must copy only
// the onboarding fields a member may set on their own row. Entitlement and lifecycle columns stay
// server-controlled, and unknown keys are dropped without failing the registration.
import { assert, assertEquals } from "jsr:@std/assert@1"

const SUPABASE_URL = "https://example-project.supabase.co"
Deno.env.set("SUPABASE_URL", SUPABASE_URL)
Deno.env.set("SUPABASE_ANON_KEY", "anon-key")
Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "service-key")

type Handler = (req: Request) => Promise<Response>
let handler: Handler | null = null
const realServe = Deno.serve
;(Deno as unknown as { serve: unknown }).serve = (h: Handler) => {
  handler = h
  return {} as unknown
}
await import("./index.ts")
;(Deno as unknown as { serve: unknown }).serve = realServe

const ONBOARDING = {
  app_sex: "female",
  app_age: 41,
  locale: "fr",
  health_goals: ["energy"],
  tier: "patient_tier_3",
  trial_started_at: "2099-01-01T00:00:00Z",
  trial_extended_at: "2099-01-01T00:00:00Z",
  funnel_status: "converted",
  invite_token: "x",
  visibility_class: "patient_visible",
  patient_id: "someone-else",
  not_a_column: 1,
}

async function register(path: "create" | "link") {
  const profileWrites: Record<string, unknown>[] = []
  const realFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const req = input instanceof Request ? input : new Request(String(input), init)
    const url = new URL(req.url)
    const text = req.body ? await req.text() : ""
    const ok = (v: unknown, status = 200) => new Response(JSON.stringify(v), { status, headers: { "Content-Type": "application/json" } })
    if (url.pathname === "/auth/v1/user") return ok({ id: "00000000-0000-4000-8000-000000000001", aud: "authenticated", email: "member@example.com", email_confirmed_at: "2026-01-01T00:00:00Z" })
    if (url.pathname.startsWith("/auth/v1/admin/users/")) return ok({ id: "00000000-0000-4000-8000-000000000001", aud: "authenticated" })
    if (url.pathname === "/rest/v1/rpc/canonical_email_hash") return ok(path === "link" ? "hash-1" : null)
    if (url.pathname === "/rest/v1/patients" && req.method === "GET") {
      if (url.searchParams.get("auth_user_id")) return ok({ code: "PGRST116", message: "no rows" }, 406)
      return ok(path === "link" ? { id: "00000000-0000-4000-8000-0000000000a1", auth_user_id: null } : null)
    }
    if (url.pathname === "/rest/v1/patients" && req.method === "POST") return ok({ id: "00000000-0000-4000-8000-0000000000a2" }, 201)
    if (url.pathname === "/rest/v1/nb_patient_app_profiles" && req.method === "POST") {
      const parsed = JSON.parse(text)
      profileWrites.push(Array.isArray(parsed) ? parsed[0] : parsed)
      return ok(null, 201)
    }
    return ok(null)
  }) as typeof fetch
  try {
    const res = await handler!(new Request(`${SUPABASE_URL}/functions/v1/patient-register`, {
      method: "POST",
      headers: { Authorization: "Bearer member-token", "Content-Type": "application/json" },
      body: JSON.stringify({ firstName: "Test", lastName: "Member", email: "member@example.com", onboardingData: ONBOARDING }),
    }))
    return { status: res.status, profileWrites }
  } finally {
    globalThis.fetch = realFetch
  }
}

for (const path of ["create", "link"] as const) {
  Deno.test(`${path} path: only member-settable onboarding fields reach the profile row`, async () => {
    const { status, profileWrites } = await register(path)
    assert(status === 200 || status === 201, `status ${status}`)
    assertEquals(profileWrites.length, 1)
    const row = profileWrites[0]
    for (const k of ["tier", "trial_started_at", "trial_extended_at", "funnel_status", "invite_token", "visibility_class", "not_a_column"]) {
      assert(!(k in row), `${k} was written`)
    }
    assertEquals(row.patient_id, path === "link" ? "00000000-0000-4000-8000-0000000000a1" : "00000000-0000-4000-8000-0000000000a2")
    assertEquals(row.app_sex, "female")
    assertEquals(row.app_age, 41)
    assertEquals(row.locale, "fr")
    assertEquals(row.health_goals, ["energy"])
  })
}
