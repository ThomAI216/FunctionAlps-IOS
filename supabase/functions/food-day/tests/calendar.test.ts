// The practice's workouts laid over the member's usual week, one date at a time.
import assert from "node:assert/strict"
import { kindOf, overlay, readScheduled, type Scheduled } from "../calendar.ts"
import { runFoodDay } from "../day.ts"
import { addDays, clock, type DayChange, EFFORTS, type Life, type LifeTraining, TRAINING_FOODS, TRAINING_KINDS, validChange, validLife } from "../life.ts"
import { buildDays, type FoodDays } from "../rhythm.ts"
import { BASE, day, fakeDb, life, MONDAY, NOW, training, workout, type World, world } from "./fixtures.ts"
import { check } from "./invariants.ts"

const entry = (at: string | null, more: Partial<Scheduled> = {}): Scheduled => ({ at, minutes: 45, kind: "strength", title: "Upper body", ...more })
const short = (list: LifeTraining[]) => list.map((t) => `${t.kind} ${t.at} ${t.minutes} ${t.effort}${"by_practice" in t ? " practice" : ""}`)
const laid = (typed: LifeTraining[], ...entries: Scheduled[]) => short(overlay(day(1, { training: typed }), entries).training)

async function run(more: Partial<World>, input: Record<string, unknown> = { days: 7 }) {
  const { db, log } = fakeDb(world(more))
  const { status, body } = await runFoodDay(input, db, NOW)
  return { status, body: body as FoodDays, log }
}
/** Runs quietly and returns what was said on the console. */
async function heard(work: () => Promise<void>): Promise<string[]> {
  const said: string[] = [], real = console.error
  console.error = (...parts: unknown[]) => { said.push(parts.join(" ")) }
  try {
    await work()
  } finally {
    console.error = real
  }
  return said
}

Deno.test("the rows: only what was sent or done counts, times and minutes are checked, the title is trimmed", () => {
  const read = readScheduled([
    workout(MONDAY, "Upper body", "07:00", 40), workout(MONDAY, "x", "18:00", 30, "skipped"), workout(MONDAY, "x", null, null, "cancelled"), workout(MONDAY, "x", null, null, "new status"),
    { ...workout(MONDAY, "x"), status: undefined }, workout("2026-12-22", "Easy run", "18:30:00", 9999, "done"), workout("2026-12-23", `  ${"a".repeat(79)}🙂b  `, "25:00", null, "scheduled"),
    workout("2026-12-24", "   "), workout("2026-02-30", "x"), null, 4, {},
  ])
  assert.deepEqual([...read], [
    [MONDAY, [{ at: "07:00", minutes: 40, kind: "strength", title: "Upper body" }]],
    ["2026-12-22", [{ at: "18:30", minutes: 600, kind: "endurance", title: "Easy run" }]],
    ["2026-12-23", [{ at: null, minutes: 45, kind: "strength", title: `${"a".repeat(79)}🙂` }]],
    ["2026-12-24", [{ at: null, minutes: 45, kind: "strength", title: null }]],
  ])
})

Deno.test("the kind comes from the title, with the words the database used; anything else is strength", () => {
  const rows: [string, string][] = [
    ["HIIT 20", "intervals"], ["Sprint run", "intervals"], ["Hip mobility", "yoga"], ["Pilates", "yoga"], ["Marche rapide", "walk"], ["Easy run", "endurance"], ["Vélo zone 2", "endurance"],
    ["Course à pied", "endurance"], ["Crunches", "strength"], ["Upper body", "strength"], ["", "strength"],
  ]
  for (const [title, kind] of rows) assert.equal(kindOf(title), kind, title)
})

Deno.test("an entry replaces the same kind, or what starts within two hours; otherwise it stands beside", () => {
  const evening = training("18:00", 60, { effort: "hard" })
  assert.deepEqual(laid([evening], entry("07:00", { minutes: 30 })), ["strength 07:00 30 hard practice"])
  assert.deepEqual(laid([evening], entry("16:00", { kind: "yoga" })), ["yoga 16:00 45 hard practice"])
  assert.deepEqual(laid([evening], entry("15:59", { kind: "yoga" })), ["yoga 15:59 45 medium practice", "strength 18:00 60 hard"])
  // One entry, one training: the evening's twin in the morning stays.
  assert.deepEqual(laid([training("07:00"), evening], entry("18:30")), ["strength 07:00 45 medium", "strength 18:30 45 hard practice"])
  // The same kind is found first, whatever the order of the entries.
  for (const list of [[entry("17:00", { kind: "yoga" }), entry("18:00")], [entry("18:00"), entry("17:00", { kind: "yoga" })]]) {
    assert.deepEqual(laid([evening], ...list), ["yoga 17:00 45 medium practice", "strength 18:00 45 hard practice"])
  }
})

Deno.test("no set time: the training it replaces, else that weekday's usual time, else 18:00", () => {
  assert.deepEqual(laid([training("07:15"), training("12:00", 30, { kind: "yoga" })], entry(null, { kind: "yoga" })), ["strength 07:15 45 medium", "yoga 12:00 45 medium practice"])
  assert.deepEqual(laid([training("07:15", 60, { effort: "easy" })], entry(null, { kind: "endurance" })), ["endurance 07:15 45 easy practice"])
  // The usual one is taken already: the same hour.
  assert.deepEqual(laid([training("07:15")], entry("07:15"), entry(null, { kind: "yoga" })), ["strength 07:15 45 medium practice", "yoga 07:15 45 medium practice"])
  assert.deepEqual(laid([], entry(null)), ["strength 18:00 45 medium practice"])
})

Deno.test("four trainings a day at most, the practice's first; no entry leaves the day as it was", () => {
  const typed = [training("06:00", 20, { kind: "walk" }), training("09:00", 20, { kind: "yoga" }), training("20:00")]
  assert.deepEqual(laid(typed, entry("12:00", { kind: "endurance" }), entry("14:30", { kind: "intervals" })).length, 4)
  assert.deepEqual(laid(typed, ...["11:30", "13:00", "14:30", "16:00", "17:30"].map((at) => entry(at, { kind: "match" }))).map((t) => t.endsWith("practice")), [true, true, true, true])
  const usual = day(1, { training: typed })
  assert.equal(overlay(usual, []), usual)
})

Deno.test("food-day: each date gets its own workouts, marked and named; typed ones carry neither, notes and ids stay behind", async () => {
  const { body, log } = await run({
    life: life({ 1: { training: [training("18:00", 60, { effort: "hard" })] }, 3: { training: [training("12:00")] } }),
    calendar: [workout(MONDAY, "Lower body", "07:00", 50), workout("2026-12-22", "Easy run", "18:00", 40), workout("2026-12-23", "Upper body", null, null, "skipped")],
  })
  assert.deepEqual(body.days.slice(0, 3).map((d) => d.training), [
    [{ kind: "strength", at: "07:00", minutes: 50, effort: "hard", title: "Lower body", by_practice: true }],
    [{ kind: "endurance", at: "18:00", minutes: 40, effort: "medium", title: "Easy run", by_practice: true }],
    [{ kind: "strength", at: "12:00", minutes: 45, effort: "medium" }],
  ])
  assert.ok(body.days[0].meals.some((m) => m.role === "after" && m.at < "10:00"), "the food follows the new hour")
  assert.ok(!/knee|session_id|calendar_unread/.test(JSON.stringify(body)))
  assert.equal(log.filter((l) => l === "member_scheduled_workouts").length, 1)
})

Deno.test("a day the member set wins over the calendar; every other change keeps it", async () => {
  const change = (c: unknown) => ({ life: life(), calendar: [workout(MONDAY, "Easy run", "18:00")], tables: { member_day_changes: [{ patient_id: "p1", day: MONDAY, change: c }] } })
  assert.deepEqual((await run(change({ kind: "custom", day: day(1) }))).body.days[0].training, [])
  for (const kind of ["slept_badly", "travelling", "no_time"]) assert.equal((await run(change({ kind }))).body.days[0].training[0].by_practice, true, kind)
})

Deno.test("the calendar cannot be read: the days are answered without it and say so, a fixed message is logged", async () => {
  for (const calendar of [new Error("secret detail"), { rows: [] }, "[]"]) {
    const said = await heard(async () => {
      const { status, body } = await run({ calendar, life: life({ 1: { training: [training("18:00")] } }) })
      assert.deepEqual([status, body.calendar_unread, body.days.length, short(body.days[0].training)], [200, true, 7, ["strength 18:00 45 medium"]])
    })
    assert.deepEqual(said, ["[food-day] workout calendar not read"])
  }
  assert.deepEqual(await heard(async () => assert.equal("calendar_unread" in (await run({ calendar: null })).body, false)), [])
})

Deno.test("title and by_practice are dropped when they come back in a saved life, a preview or a custom day", () => {
  const back = { ...training("18:00"), title: "Lower body", by_practice: true } as LifeTraining
  const saved = validLife(life({ 1: { training: [back] } }))!, custom = validChange({ kind: "custom", day: day(1, { training: [back] }) }, 1)!
  assert.deepEqual([saved.days[0].training, custom.day!.training], [[training("18:00")], [training("18:00")]])
})

// ---- how much ------------------------------------------------------------------------------------------------------

const week = (l: Life, calendar: Map<string, Scheduled[]> | null, changes = new Map<string, DayChange>()) =>
  buildDays({ life: l, base: BASE, adult: true, dates: Array.from({ length: 7 }, (_, i) => addDays(MONDAY, i)), changes, calendar }).days

Deno.test("the balance stays the usual week's: a rest day with a workout gets the usual amount, no other date moves", () => {
  const l = life({ 1: { training: [training("18:00")] } }), usual = week(l, null)
  const days = week(l, new Map([[addDays(MONDAY, 1), [entry("18:00")]]]))
  assert.ok(usual[1].target!.carbs_g < BASE.carbs_g)
  assert.equal(days[1].target!.carbs_g, BASE.carbs_g)
  for (const i of [0, 2, 3, 4, 5, 6]) assert.deepEqual(days[i], usual[i])
  // Yoga changes nothing, and a bad night takes nothing away.
  assert.deepEqual(week(l, new Map([[addDays(MONDAY, 1), [entry("18:00", { kind: "yoga" })]]]))[1].target, usual[1].target)
  assert.deepEqual(week(l, new Map([[addDays(MONDAY, 1), [entry("18:00")]]]), new Map([[addDays(MONDAY, 1), { kind: "slept_badly" }]]))[1].target, days[1].target)
})

Deno.test("a long run of the practice brings its extra; a short one in the place of a long one takes nothing away", () => {
  const l = life({ 6: { training: [training("10:00", 120, { kind: "endurance" })] } }), saturday = addDays(MONDAY, 5), usual = week(l, null)
  const long = week(l, new Map([[MONDAY, [entry("10:00", { kind: "endurance", minutes: 90 })]]]))[0]
  assert.equal(long.target!.carbs_g, BASE.carbs_g + 60)
  assert.equal(long.notes.find((n) => n.code === "long_day_more")?.value, 60)
  const easy = week(l, new Map([[saturday, [entry("10:00", { kind: "endurance", minutes: 40 })]]]))[5]
  assert.deepEqual(easy.target, usual[5].target)
  // Nothing long to point at, so no line about a long day.
  assert.ok(usual[5].notes.some((n) => n.code === "long_day_more") && !easy.notes.some((n) => n.code === "long_day_more"))
})

Deno.test("property: random weeks and calendars: exact sums, order, no meal in a session, four at most, never less than the usual day", () => {
  let seed = 20261222
  const random = (n: number) => { seed = (Math.imul(seed, 1103515245) + 12345) & 0x7fffffff; return (seed >> 8) % n }
  const pick = <T>(list: readonly T[]) => list[random(list.length)]
  const time = () => clock(330 + random(68) * 15)
  const nights = [["07:00", "23:00"], ["05:30", "21:30"], ["09:30", "00:30"], ["10:00", "02:00"]]
  const slots = (["breakfast", "lunch", "snack", "dinner"] as const).map((slot, i) => ({ slot, at: ["08:00", "12:30", "16:30", "19:30"][i] }))
  let scheduled = 0
  for (let round = 0; round < 1500; round++) {
    const l = life(Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((n) => {
      const [wake, sleep] = pick(nights)
      const typed = Array.from({ length: random(3) }, () => training(time(), 15 + random(8) * 15, { kind: pick(TRAINING_KINDS), effort: pick(EFFORTS) }))
      return [n, { wake, sleep, meals: random(3) ? slots : slots.filter((_, i) => i % 2 === 1), training: typed }]
    })), { training_food: pick([null, ...TRAINING_FOODS]) })
    const calendar = new Map(Array.from({ length: 7 }, (_, i): [string, Scheduled[]] => [addDays(MONDAY, i), Array.from({ length: pick([0, 1, 1, 2, 5]) }, () =>
      entry(random(4) ? time() : null, { minutes: 5 + random(14) * 10, kind: pick(TRAINING_KINDS) }))]))
    const before = JSON.stringify(l), usual = week(l, null), days = week(l, calendar)
    assert.equal(JSON.stringify(l), before, "the saved week is never touched")
    days.forEach((d, i) => {
      const entries = calendar.get(d.date)!, label = JSON.stringify({ round, date: d.date, typed: l.days[i].training, entries })
      check(d, label)
      assert.ok(d.target!.carbs_g >= usual[i].target!.carbs_g && d.target!.kcal >= usual[i].target!.kcal, label)
      if (d.training.some((t) => t.by_practice && t.kind !== "yoga" && t.kind !== "walk")) assert.ok(d.target!.carbs_g >= BASE.carbs_g, label)
      assert.ok(d.training.length <= 4 && d.training.filter((t) => t.by_practice).length === Math.min(4, entries.length), label)
      assert.ok(d.training.every((t) => t.by_practice || l.days[i].training.includes(t)), label)
      if (entries.length === 0) assert.deepEqual(d, usual[i])
      scheduled += entries.length
    })
  }
  assert.ok(scheduled > 10_000)
})
