// patient-register writes the member's profile with the service key: what a new user may put in it.
import { assertEquals } from "jsr:@std/assert@1"
import { load, member } from "./door.ts"

const register = await load("../../patient-register/index.ts")
const WISHES = {
  tier: "full_access", trial_started_at: "2020-01-01", trial_extended_at: "2099-01-01", funnel_status: "x", role: "admin", dashboard_visible: true, visibility_class: "x", warmed_at: "x", invite_token: "x",
  patient_id: "somebody-else", id: "x", adult_confirmed_at: "2020-01-01", ai_processing_opted_out_at: null, app_age: 40,
}

/** The profile written for a new member, or for one whose record the practice had already made (`linked`). */
async function profile(onboardingData: unknown, linked = false) {
  const written: Record<string, unknown>[] = []
  const json = (d: unknown, status = 200) => new Response(JSON.stringify(d), { status, headers: { "content-type": "application/json" } })
  const r = await register({ firstName: "A", lastName: "B", email: "a@example.test", ...(onboardingData === undefined ? {} : { onboardingData }) }, member({ answer: (method, url, sent) => {
    const table = url.pathname.replace("/rest/v1/", "")
    if (url.pathname === "/auth/v1/user") return json({ id: "11111111-1111-4111-8111-111111111111", aud: "authenticated", email: "a@example.test", email_confirmed_at: "2026-01-01" })
    if (url.pathname.startsWith("/auth/v1/admin/")) return json({ id: "11111111-1111-4111-8111-111111111111" })
    if (table === "rpc/canonical_email_hash") return json("hash")
    if (table === "patients" && method === "GET") return url.searchParams.has("email_canonical_hash") && linked ? json([{ id: "p1", auth_user_id: null }]) : url.searchParams.has("auth_user_id") ? json({ code: "PGRST116" }, 406) : json([])
    if (table === "patients" && method === "POST") return json({ id: "p1" }, 201)
    if (table === "nb_patient_app_profiles" && method === "POST") { written.push(sent); return json([], 201) }
    return undefined
  } }))
  return { status: r.status, written }
}

Deno.test("as the apps call it (no onboardingData): the profile holds the patient and nothing else", async () => {
  assertEquals(await profile(undefined), { status: 201, written: [{ patient_id: "p1" }] })
  assertEquals(await profile(undefined, true), { status: 200, written: [{ patient_id: "p1" }] })
})

Deno.test("no tier, trial, role, dashboard field or other patient by asking, for a new member or a linked one", async () => {
  for (const linked of [false, true]) assertEquals((await profile({ ...WISHES, locale: "fr-CH" }, linked)).written, [{ locale: "fr", patient_id: "p1" }])
})

Deno.test("the language is one of ours or absent", async () => {
  for (const [sent, kept] of [["en", { locale: "en" }], ["FR", { locale: "fr" }], ["de", {}], ["french", {}], [{ a: 1 }, {}], ["", {}]] as const) assertEquals((await profile({ locale: sent })).written, [{ ...kept, patient_id: "p1" }])
  for (const raw of [null, "tier", [WISHES], 3]) assertEquals((await profile(raw)).written, [{ patient_id: "p1" }])
})
