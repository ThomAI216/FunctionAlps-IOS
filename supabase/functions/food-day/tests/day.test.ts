// food-day end to end on a fake database: what it reads, as whom, and what it refuses.
import assert from "node:assert/strict"
import { runFoodDay } from "../day.ts"
import { localNow, weekdayOf } from "../life.ts"
import { ageOn, baseAmounts, isAdult, type Profile } from "../member.ts"
import type { FoodDays } from "../rhythm.ts"
import { fakeDb, life, MONDAY, NOW, PROFILE, training, type World, world } from "./fixtures.ts"

async function run(input: unknown, more: Partial<World> = {}) {
  const { db, log } = fakeDb(world(more))
  const { status, body } = await runFoodDay(input, db, NOW)
  return { status, body: body as FoodDays & { error?: string }, log }
}
const profile = (more: Record<string, unknown>) => ({ tables: { nb_patient_app_profiles: [{ patient_id: "p1", ...PROFILE, ...more }] } })

Deno.test("answers the days from today in the member's own time zone, every required field present", async () => {
  const { status, body, log } = await run({ days: 7, time_zone: "Europe/Zurich" })
  assert.equal(status, 200)
  assert.deepEqual(body.days.map((d) => d.date), [21, 22, 23, 24, 25, 26, 27].map((n) => `2026-12-${n}`))
  assert.deepEqual(Object.keys(body.days[0]).sort(), ["base", "change", "date", "limits", "meals", "notes", "sleep", "target", "training", "wake", "weekday", "work"])
  assert.deepEqual(Object.keys(body.days[0].meals[0]).sort(), ["amounts", "at", "moved_from", "place", "role", "slot"])
  assert.deepEqual(body.days[0].base, { kcal: 1850, protein_g: 95, carbs_g: 210, fat_g: 70 })
  assert.deepEqual(log.sort(), ["current_member_patient_id", "member_day_changes", "member_food_life", "member_scheduled_workouts", "nb_patient_app_profiles", "patients"])
})

Deno.test("dates: late in Zurich is still the evening before in New York; the month and the leap year turn", async () => {
  assert.deepEqual(localNow(new Date("2026-12-21T02:30:00Z"), "America/New_York"), { date: "2026-12-20", minute: 1290 })
  assert.deepEqual(localNow(new Date("2026-12-20T23:05:00Z"), "Europe/Zurich"), { date: "2026-12-21", minute: 5 })
  assert.equal(weekdayOf("2026-12-27"), 7)
  assert.deepEqual((await run({ from: "2028-02-28", days: 3, time_zone: "x" })).body.days.map((d) => d.date), ["2028-02-28", "2028-02-29", "2028-03-01"])
})

Deno.test("refuses what is not a request before reading anything", async () => {
  for (const bad of [
    null, 3, { days: 0 }, { days: 15 }, { days: 1.5 }, { days: "7" }, { from: "2026-02-30", days: 1 }, { from: "tomorrow", days: 1 }, { days: 1, preview: { days: "x" } },
    { days: 1, preview: { ...life(), last_coffee: "late" } },
  ]) {
    const { status, body, log } = await run(bad)
    assert.deepEqual([status, body.error, log], [400, "bad_request", []], JSON.stringify(bad))
  }
})

Deno.test("no member: 403; a read that fails or a life we cannot read: thrown, never half an answer", async () => {
  assert.deepEqual([(await run({ days: 1 }, { patient: null })).status, (await run({ days: 1 }, { patient: null })).body.error], [403, "no_member"])
  await assert.rejects(run({ days: 1 }, { life: { days: 3 } }))
  for (const table of ["nb_patient_app_profiles", "patients", "member_day_changes"]) await assert.rejects(run({ days: 1 }, { tables: { [table]: new Error("secret detail") } }), /database read failed/)
})

Deno.test("a preview replaces the saved life and is never saved", async () => {
  const preview = life({ 1: { wake: "05:15", training: [training("18:00")] } })
  const { body, log } = await run({ days: 1, preview: { ...preview, extra: "gone" } })
  assert.equal(body.days[0].wake, "05:15")
  assert.ok(!log.includes("member_food_life") && !JSON.stringify(body).includes("gone"))
  // Without the rhythm in the preview the amounts stay.
  assert.equal((await run({ days: 1, preview: { ...preview, follow_rhythm: false } })).body.reason, "rhythm_off")
})

Deno.test("the day's change is applied on its date only, the member's own row only; a broken one is ignored", async () => {
  const row = (day: string, change: unknown, patient_id = "p1") => ({ patient_id, day, change })
  const { body } = await run({ from: MONDAY, days: 3 }, { tables: { member_day_changes: [
    row(MONDAY, { kind: "guests", people: 5 }), row("2026-12-22", { kind: "exploded" }), row("2026-12-23", { kind: "no_time" }, "somebody else"),
  ] } })
  assert.deepEqual(body.days.map((d) => d.change?.kind ?? null), ["guests", null, null])
  const custom = await run({ from: MONDAY, days: 1 }, { tables: { member_day_changes: [row(MONDAY, { kind: "custom", day: { ...life().days[4], wake: "06:00" } })] } })
  assert.deepEqual([custom.body.days[0].wake, custom.body.days[0].weekday, custom.body.days[0].change?.day?.weekday], ["06:00", 1, 1])
})

Deno.test("targets: whole numbers, kcal from the macros when it is missing, none without all three", async () => {
  assert.deepEqual(baseAmounts({ ...PROFILE, target_protein_g: 95.4, target_calories: null } as Profile), { kcal: 1850, protein_g: 95, carbs_g: 210, fat_g: 70 })
  for (const more of [{ target_carbs_g: null }, { target_fat_g: 0 }, { target_protein_g: NaN }]) assert.equal(baseAmounts({ ...PROFILE, ...more } as Profile), null)
  const none = await run({ days: 1 }, { tables: { nb_patient_app_profiles: [] } })
  assert.deepEqual([none.body.reason, none.body.amounts_move, none.body.days[0].target], ["no_targets", false, null])
})

Deno.test("adult: the birth date or the age, the younger one wins; nothing known is not an adult", async () => {
  assert.equal(ageOn("2008-12-22", MONDAY), 17)
  assert.equal(ageOn("2008-12-21", MONDAY), 18)
  assert.equal(ageOn("1900-01-01", MONDAY), null)
  assert.equal(ageOn("nonsense", MONDAY), null)
  const p = (more: Partial<Profile>) => ({ ...PROFILE, ...more }) as Profile
  assert.equal(isAdult(p({ app_age: 16 }), "1985-01-01", MONDAY), false)
  assert.equal(isAdult(p({ app_age: 30 }), "2010-01-01", MONDAY), false)
  assert.equal(isAdult(p({ app_age: null }), null, MONDAY), true)
  assert.equal(isAdult(p({ app_age: null, adult_confirmed_at: null }), null, MONDAY), false)
  assert.equal(isAdult(null, null, MONDAY), false)
  assert.equal((await run({ days: 1 }, profile({ app_age: 17 }))).body.reason, "under_18")
})
