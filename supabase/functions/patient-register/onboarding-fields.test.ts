// The allow-list itself: entitlement and lifecycle columns are never accepted, unknown keys are dropped.
import { assertEquals } from "jsr:@std/assert@1"
import { ONBOARDING_FIELDS, pickOnboardingFields } from "./onboarding-fields.ts"

const PROTECTED = ["tier", "funnel_status", "trial_started_at", "trial_extended_at", "warmed_at", "invite_token", "visibility_class", "trial_emails_opt_out_at", "patient_id", "id"]

Deno.test("no protected or server-set column is on the list", () => {
  for (const k of PROTECTED) assertEquals(ONBOARDING_FIELDS.includes(k), false, k)
})

Deno.test("member fields pass, everything else is dropped", () => {
  const input: Record<string, unknown> = { app_sex: "male", locale: "en", made_up: true }
  for (const k of PROTECTED) input[k] = "x"
  assertEquals(pickOnboardingFields(input), { app_sex: "male", locale: "en" })
})

Deno.test("a missing or malformed value is an empty profile, not an error", () => {
  assertEquals(pickOnboardingFields(undefined), {})
  assertEquals(pickOnboardingFields(null), {})
  assertEquals(pickOnboardingFields(["app_sex"]), {})
  assertEquals(pickOnboardingFields("app_sex"), {})
})
