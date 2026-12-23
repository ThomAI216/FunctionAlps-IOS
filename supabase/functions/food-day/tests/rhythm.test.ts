// The rhythm rules. node:assert is built into Deno, so these run without a download.
import assert from "node:assert/strict"
import { addDays, clock, type DayChange, type Life, type LifeDay, type LifeMeal, minutes, TRAINING_FOODS, validLife } from "../life.ts"
import { type Amounts, buildDays, type FoodDay, longDayExtra, momentOf, reasonFor, split, weekCarbs } from "../rhythm.ts"
import { BASE, day, life, MONDAY, training } from "./fixtures.ts"
import { check, times } from "./invariants.ts"

const build = (l: Life, more: { base?: Amounts | null; adult?: boolean; change?: DayChange; date?: string } = {}) => {
  const date = more.date ?? MONDAY
  return buildDays({ life: l, base: more.base === undefined ? BASE : more.base, adult: more.adult ?? true, dates: [date], changes: new Map(more.change ? [[date, more.change]] : []) })
}
const monday = (d: Partial<LifeDay>, more: Partial<Life> = {}, rest: Parameters<typeof build>[1] = {}) => build(life({ 1: d }, more), rest).days[0]
const codes = (d: FoodDay) => d.notes.map((n) => n.code)
const note = (d: FoodDay, code: string) => d.notes.find((n) => n.code === code)
const FOUR: LifeMeal[] = [{ slot: "breakfast", at: "08:00" }, { slot: "lunch", at: "12:30" }, { slot: "snack", at: "16:30" }, { slot: "dinner", at: "19:30" }]

Deno.test("split: whole parts that add up, whatever the weights", () => {
  for (let total = 0; total < 60; total++) for (const w of [[1], [1, 1, 1], [0.25, 0.3, 0.1, 0.35], [0, 0], [5, 0, 1]]) assert.equal(split(total, w).reduce((a, b) => a + b, 0), total)
  assert.deepEqual(split(10, []), [])
})

Deno.test("the mockup's four meals and a 45 minute session: sums, order, roles, for every hour and preference", () => {
  for (const pref of TRAINING_FOODS) {
    for (let start = 390; start <= 1230; start += 15) {
      const d = monday({ meals: FOUR, training: [training(clock(start))] }, { training_food: pref }), label = `${pref} ${clock(start)}`
      check(d, label)
      if (pref !== "after" && start > 435) assert.ok(d.meals.some((m) => m.role === "before"), `${label} ${times(d)}`)
      if (pref !== "before") assert.ok(d.meals.some((m) => m.role === "after"), `${label} ${times(d)}`)
      if (pref === "after") assert.ok(!d.meals.some((m) => m.role === "before"), label)
    }
  }
  // The approved boards: 18:00, noon, 7:00.
  assert.deepEqual(times(monday({ meals: FOUR, training: [training("18:00")] })), ["breakfast 08:00", "lunch 12:30", "snack 16:30 before", "dinner 19:30 after"])
  assert.deepEqual(times(monday({ meals: FOUR, training: [training("12:00")] })), ["breakfast 08:00", "snack 10:30 before", "lunch 13:00 after", "dinner 19:30"])
  assert.deepEqual(times(monday({ wake: "06:15", meals: FOUR, training: [training("07:00")] })), ["snack 06:30 before", "breakfast 08:00 after", "lunch 12:30", "dinner 19:30"])
})

Deno.test("carbs go before, protein after, compared with the plain split", () => {
  const plain = monday({ meals: FOUR }).meals, d = monday({ meals: FOUR, training: [training("18:00")] })
  const share = (meals: FoodDay["meals"], slot: string, key: "carbs_g" | "protein_g" | "fat_g") =>
    meals.find((m) => m.slot === slot)!.amounts![key] / meals.reduce((a, m) => a + m.amounts![key], 0)
  assert.ok(share(d.meals, "snack", "carbs_g") > share(plain, "snack", "carbs_g"))
  assert.ok(share(d.meals, "snack", "fat_g") < share(plain, "snack", "fat_g"))
  assert.ok(share(d.meals, "dinner", "protein_g") > share(plain, "dinner", "protein_g"))
})

const FIVE: LifeMeal[] = [{ slot: "breakfast", at: "08:00" }, { slot: "snack", at: "10:30" }, { slot: "lunch", at: "12:30" }, { slot: "snack", at: "16:30" }, { slot: "dinner", at: "19:30" }]
const THREE = FIVE.filter((m) => m.slot !== "snack")
const daily = (d: Partial<LifeDay>, base: Amounts, more: Partial<Life> = {}) => build(life(Object.fromEntries([1, 2, 3, 4, 5, 6, 7].map((n) => [n, d])), more), { base }).days[0]
const grams = (d: FoodDay, key: "protein_g" | "carbs_g") => d.meals.map((m) => m.amounts![key])

Deno.test("no meal is huge: three meals and two snacks share the day, a snack is half a meal", () => {
  const base = { kcal: 2820, protein_g: 180, carbs_g: 300, fat_g: 100 }
  const quiet = daily({ meals: FIVE }, base)
  assert.deepEqual(grams(quiet, "protein_g"), [45, 23, 45, 22, 45])
  assert.deepEqual(grams(quiet, "carbs_g"), [75, 38, 75, 37, 75])
  // The evening session: a bit more protein after it, more carbs in the snack before.
  const evening = daily({ meals: FIVE, training: [training("18:00", 60)] }, base)
  assert.deepEqual(times(evening).slice(3), ["snack 16:30 before", "dinner 19:30 after"])
  assert.deepEqual(grams(evening, "protein_g"), [45, 22, 44, 22, 47])
  assert.deepEqual(grams(evening, "carbs_g"), [69, 34, 69, 51, 77])
  // The owner's own day: 200 g of protein, 300 g of carbs. Dinner was 73 g and 85 g before.
  assert.deepEqual(grams(daily({ meals: FIVE, training: [training("18:00", 60)] }, { ...base, protein_g: 200 }), "protein_g"), [49, 25, 49, 25, 52])
  // Without a snack: even.
  assert.deepEqual(grams(daily({ meals: THREE }, base), "protein_g"), [60, 60, 60])
  assert.deepEqual(grams(daily({ meals: THREE, training: [training("18:00", 60)] }, base, { training_food: null }), "protein_g"), [59, 59, 62])
})

Deno.test("the bite before an early session stays small", () => {
  const d = daily({ wake: "06:15", meals: FIVE, training: [training("07:00", 60)] }, { kcal: 2820, protein_g: 180, carbs_g: 300, fat_g: 100 })
  const bite = d.meals.find((m) => m.role === "before")!
  assert.equal(bite.at, "06:30")
  assert.ok(bite.amounts!.kcal < 170 && bite.amounts!.protein_g <= 5 && bite.amounts!.carbs_g <= 30, JSON.stringify(bite.amounts))
})

Deno.test("up to four snacks: sums, order, and never more in a snack than in a meal of a quiet day", () => {
  const seven = [...FIVE, { slot: "snack" as const, at: "14:30" }, { slot: "snack" as const, at: "21:15" }]
  const quiet = daily({ meals: seven }, BASE)
  check(quiet, "seven")
  assert.equal(quiet.meals.length, 7)
  assert.ok(Math.max(...quiet.meals.filter((m) => m.slot === "snack").map((m) => m.amounts!.protein_g)) < Math.min(...quiet.meals.filter((m) => m.slot !== "snack").map((m) => m.amounts!.protein_g)))
  for (let start = 420; start <= 1230; start += 30) check(daily({ meals: seven, training: [training(clock(start), 60)] }, BASE), clock(start))
})

Deno.test("property: any sleep, any meals, any trainings: exact sums, no meal inside a session, in order, no NaN", () => {
  const nights = [["07:00", "23:00"], ["05:30", "21:30"], ["09:30", "00:30"], ["10:00", "02:00"], ["15:00", "07:00"]]
  const menus: LifeMeal[][] = [
    FOUR, FOUR.slice(0, 1), FOUR.slice(1, 4), [{ slot: "lunch", at: "12:00" }, { slot: "dinner", at: "21:45" }],
    [{ slot: "breakfast", at: "06:30" }, { slot: "snack", at: "10:00" }, { slot: "lunch", at: "12:30" }, { slot: "snack", at: "15:30" }, { slot: "dinner", at: "18:30" }, { slot: "snack", at: "21:00" }],
  ]
  const kinds = ["strength", "endurance", "match", "yoga"] as const
  let count = 0
  for (const [wake, sleep] of nights) for (const meals of menus) for (const pref of [null, ...TRAINING_FOODS]) {
    for (let a = 330; a < 1380; a += 45) for (const length of [30, 75, 90, 180, 400]) {
      const first = training(clock(a), length, { kind: kinds[count % 4], effort: (["easy", "medium", "hard"] as const)[count % 3] })
      const second = training(clock(a + (count * 37) % 600), 20 + (count % 5) * 25)
      const d = monday({ wake, sleep, meals, training: count % 2 ? [first] : [first, second] }, { training_food: pref })
      check(d, JSON.stringify({ wake, sleep, meals: meals.map((m) => m.at), pref, t: d.training }))
      count++
    }
  }
  assert.ok(count > 10_000)
})

Deno.test("week: training days more, rest days less, the seven days unchanged to the gram, never under 80 %", () => {
  for (let mask = 0; mask < 128; mask++) for (const base of [20, 97, 210, 333]) for (const effort of ["easy", "medium", "hard"] as const) {
    const days = [1, 2, 3, 4, 5, 6, 7].map((n) => day(n, { training: mask & (1 << (n - 1)) ? [training("18:00", 30 + n * 15, { effort })] : [] }))
    const week = weekCarbs(days, base)
    assert.equal(week.reduce((a, b) => a + b, 0), base * 7)
    week.forEach((carbs, i) => {
      if (days[i].training.length > 0) assert.ok(carbs >= base)
      else assert.ok(carbs <= base && carbs >= base * 0.8 - 1e-9, `${carbs} of ${base}`)
    })
    if (mask === 0 || mask === 127) assert.deepEqual(week, days.map(() => base))
  }
  // Three sessions of 45 minutes: the mockup's week, within a gram.
  assert.deepEqual(weekCarbs([1, 0, 1, 0, 1, 0, 0].map((t, i) => day(i + 1, { training: t ? [training("18:00")] : [] })), 210), [239, 188, 239, 188, 239, 188, 189])
})

Deno.test("seven dates of an ordinary week: carbs and kcal add up to the saved targets, protein and fat never move", () => {
  const l = life({ 1: { training: [training("18:00")] }, 4: { training: [training("07:00", 60, { effort: "hard" })] } })
  const { days, amounts_move, reason } = buildDays({ life: l, base: BASE, adult: true, dates: Array.from({ length: 7 }, (_, i) => addDays(MONDAY, i + 3)), changes: new Map() })
  assert.equal(amounts_move, true)
  assert.equal(reason, null)
  assert.equal(days.reduce((a, d) => a + d.target!.carbs_g, 0), 7 * 210)
  assert.equal(days.reduce((a, d) => a + d.target!.kcal, 0), 7 * 1850)
  for (const d of days) {
    assert.equal(d.target!.protein_g, 95)
    assert.equal(d.target!.fat_g, 70)
    assert.equal(d.target!.kcal - d.base!.kcal, 4 * (d.target!.carbs_g - d.base!.carbs_g))
    check(d, d.date)
  }
  assert.deepEqual(days.map((d) => d.weekday), [4, 5, 6, 7, 1, 2, 3])
})

Deno.test("a long endurance or match day gets more on top, bounded; strength, short or easy yoga days do not", () => {
  assert.equal(longDayExtra([training("10:00", 89, { kind: "endurance" })]), 0)
  assert.equal(longDayExtra([training("10:00", 90, { kind: "endurance" })]), 60)
  assert.equal(longDayExtra([training("10:00", 600, { kind: "match" })]), 90)
  assert.equal(longDayExtra([training("10:00", 120)]), 0)
  assert.equal(longDayExtra([training("10:00", 120, { kind: "yoga" })]), 0)
  const l = life({ 6: { training: [training("10:00", 120, { kind: "endurance" })] } })
  const { days } = buildDays({ life: l, base: BASE, adult: true, dates: Array.from({ length: 7 }, (_, i) => addDays(MONDAY, i)), changes: new Map() })
  assert.equal(days.reduce((a, d) => a + d.target!.carbs_g, 0), 7 * 210 + 70)
  assert.equal(note(days[5], "long_day_more")?.value, 70)
})

Deno.test("amounts stay where they are: the reasons, the plain split, and nothing added", () => {
  const rows: [Partial<Life>, Parameters<typeof build>[1], string][] = [
    [{ follow_rhythm: false }, {}, "rhythm_off"], [{ safety: null }, {}, "rhythm_off"], [{ safety: "practitioner" }, {}, "practitioner"],
    [{ safety: "practitioner", follow_rhythm: false }, {}, "practitioner"], [{}, { adult: false }, "under_18"], [{}, { base: null }, "no_targets"],
  ]
  for (const [more, options, reason] of rows) {
    const l = life({ 1: { training: [training("16:30", 120, { kind: "endurance" })] } }, more)
    const all = build(l, options), d = all.days[0]
    assert.deepEqual([all.amounts_move, all.reason], [false, reason])
    assert.equal(codes(d).includes("long_day_more"), false)
    if (reason === "no_targets") {
      assert.equal(d.target, null)
      assert.equal(d.base, null)
      assert.ok(d.meals.every((m) => m.amounts === null))
      assert.equal(d.meals.length, 4)
    } else {
      assert.deepEqual(d.target, BASE)
      assert.equal(d.meals.length, 3)
      const usual = build(life({}, { follow_rhythm: false })).days[0]
      assert.deepEqual(d.meals.map((m) => m.amounts), usual.meals.map((m) => m.amounts))
      check(d, reason)
    }
    if (reason === "practitioner" || reason === "under_18") assert.deepEqual(codes(d).filter((c) => /fuel|water|carbs|protein|light/.test(c)), [])
  }
  assert.equal(reasonFor(life(), BASE, true), null)
})

Deno.test("yoga and walks change nothing", () => {
  const still = monday({ meals: FOUR }), yoga = monday({ meals: FOUR, training: [training("12:15", 60, { kind: "yoga" }), training("19:00", 200, { kind: "walk" })] })
  assert.deepEqual(yoga.meals, still.meals)
  assert.deepEqual(yoga.target, still.target)
  assert.deepEqual(yoga.notes, still.notes)
})

Deno.test("several trainings: the hardest decides the food around it, the other one still keeps its hour free", () => {
  const d = monday({ meals: FOUR, training: [training("07:00", 30, { effort: "easy", kind: "endurance" }), training("18:00", 60, { effort: "hard" })] })
  assert.equal(d.meals.find((m) => m.role === "before")?.slot, "snack")
  assert.equal(d.meals.find((m) => m.role === "after")?.at, "19:30")
  assert.deepEqual(d.notes.filter((n) => n.code === "water_only").map((n) => n.at), ["18:00", "07:00"])
})

Deno.test("a snack is added only when wanted and nothing was eaten: 17:00 after a 12:30 lunch, not after a 15:00 one", () => {
  const d = monday({ training: [training("17:00")] })
  const snack = d.meals.find((m) => m.slot === "snack")!
  assert.deepEqual([snack.at, snack.moved_from, snack.role], ["15:30", null, "before"])
  assert.equal(monday({ meals: [{ slot: "lunch", at: "15:00" }, { slot: "dinner", at: "19:30" }], training: [training("17:00")] }).meals.length, 2)
  // Not answered: nothing is added.
  assert.equal(monday({ training: [training("17:00")] }, { training_food: null }).meals.length, 3)
  // Only after, and dinner follows within two hours.
  assert.equal(monday({ training: [training("17:00", 60)] }, { training_food: "after" }).meals.length, 3)
})

Deno.test("a meal inside a session moves after it; a long morning out keeps breakfast before", () => {
  const lunch = monday({ training: [training("12:15", 60)] }).meals.find((m) => m.slot === "lunch")!
  assert.deepEqual([lunch.at, lunch.moved_from], ["13:30", "12:30"])
  const tour = monday({ training: [training("08:30", 300, { kind: "endurance" })] })
  assert.deepEqual(tour.meals.filter((m) => m.slot !== "snack").map((m) => [m.at, m.moved_from]), [["07:30", "08:00"], ["13:45", "12:30"], ["19:30", null]])
  check(tour, "tour")
})

Deno.test("short nights that end after midnight: limits, coffee and late meals stay on the right side", () => {
  const d = monday({ wake: "08:00", sleep: "00:30", meals: [{ slot: "lunch", at: "13:00" }, { slot: "dinner", at: "21:00" }, { slot: "snack", at: "00:15" }] })
  assert.deepEqual(d.limits, { last_coffee: "15:30", dinner_by: "22:00", lights_low: "23:30" })
  assert.deepEqual(d.meals.map((m) => m.at), ["13:00", "21:00", "00:15"])
})

Deno.test("coffee: nine hours before bed, the member's own hour when it is earlier", () => {
  assert.equal(monday({}).limits.last_coffee, "14:00")
  const early = monday({}, { last_coffee: "10:00" })
  assert.equal(early.limits.last_coffee, "10:00")
  assert.equal(codes(early).includes("coffee_early"), false)
  const late = monday({}, { last_coffee: "16:00" })
  assert.equal(late.limits.last_coffee, "14:00")
  assert.deepEqual(note(late, "coffee_early"), { code: "coffee_early", value: null, at: "14:00" })
})

Deno.test("dinner after a late session: moved, lighter, and the rest of the day carries what it leaves", () => {
  const d = monday({ meals: FOUR, training: [training("20:00", 60)] })
  const dinner = d.meals.find((m) => m.slot === "dinner")!
  assert.deepEqual([dinner.at, dinner.moved_from], ["21:15", "19:30"])
  assert.ok(codes(d).includes("dinner_late_light") && codes(d).includes("dinner_moved"))
  assert.ok(dinner.amounts!.fat_g < monday({ meals: FOUR }).meals.at(-1)!.amounts!.fat_g)
  check(d, "late session")
  // A member who simply eats late is not told off.
  assert.deepEqual(codes(monday({ meals: [{ slot: "lunch", at: "13:00" }, { slot: "dinner", at: "21:00" }] })), [])
})

Deno.test("fuel during: only from 76 minutes, never for strength; water up to 75", () => {
  const during = (minutes: number, more = {}) => monday({ training: [training("10:00", minutes, { kind: "endurance", ...more })] }).notes.filter((n) => /fuel|water/.test(n.code))
  assert.deepEqual(during(75), [{ code: "water_only", value: 75, at: "10:00" }])
  assert.deepEqual(during(76), [{ code: "fuel_during", value: 60, at: "10:00" }])
  assert.equal(during(100, { effort: "easy" })[0].value, 30)
  assert.deepEqual(during(120, { kind: "strength" }), [])
})

Deno.test("lunch at the office: canteen, box, or no fridge; nothing at home", () => {
  const at = (kitchen: Life["kitchen"], place: LifeMeal["place"] = null, kind: "office" | "home" = "office") =>
    codes(monday({ work: { kind, start: "08:30", end: "17:30" }, meals: FOUR.map((m) => (m.slot === "lunch" ? { ...m, place } : m)) }, { kitchen })).filter((c) => c.startsWith("lunch"))
  const none = { fridge: false, microwave: false, canteen: false, restaurants: false }
  assert.deepEqual(at({ ...none, fridge: true }), ["lunch_box"])
  assert.deepEqual(at(none), ["lunch_no_fridge"])
  assert.deepEqual(at({ ...none, canteen: true, fridge: true }), ["lunch_canteen"])
  assert.deepEqual(at({ ...none, canteen: true, fridge: true }, "lunchbox"), ["lunch_box"])
  assert.deepEqual(at({ ...none, restaurants: true }), [])
  assert.deepEqual(at(null), [])
  assert.deepEqual(at(none, null, "home"), [])
})

// ---- "today is different" ----------------------------------------------------------------------------------------

const TRAINS = { meals: FOUR, training: [training("18:00")] }

Deno.test("slept badly: the same food, an earlier coffee", () => {
  for (const d of [TRAINS, { meals: FOUR }]) {
    const usual = monday(d), after = monday(d, {}, { change: { kind: "slept_badly" } })
    assert.deepEqual(after.target, usual.target)
    assert.deepEqual(after.meals, usual.meals)
    assert.equal(after.limits.last_coffee, "13:00")
    assert.equal(after.notes[0].code, "slept_badly")
    assert.ok(codes(after).includes("coffee_early"))
  }
})

Deno.test("late meeting: dinner moves after it, lighter when it gets late, and stays put when bed is next", () => {
  const until = (at: string) => { const d = monday({ meals: FOUR }, {}, { change: { kind: "late_meeting", at } }); check(d, at); return d }
  assert.deepEqual([until("19:45").meals.at(-1)!.at, codes(until("19:45"))], ["20:00", ["late_meeting", "dinner_moved"]])
  assert.deepEqual([until("21:00").meals.at(-1)!.at, codes(until("21:00"))], ["21:15", ["late_meeting", "dinner_late_light", "dinner_moved"]])
  assert.equal(until("22:45").meals.at(-1)!.at, "19:30")
  assert.equal(until("18:00").meals.at(-1)!.at, "19:30")
  assert.equal(until("21:00").target!.carbs_g, monday({ meals: FOUR }).target!.carbs_g)
})

Deno.test("eating out: that meal is at the restaurant, every meal keeps its amounts", () => {
  const usual = monday(TRAINS)
  for (const at of ["21:30", "20:00", undefined]) {
    const d = monday(TRAINS, {}, { change: { kind: "eating_out", at } })
    assert.deepEqual(d.meals.map((m) => m.amounts), usual.meals.map((m) => m.amounts))
    assert.deepEqual(d.meals.filter((m) => m.place === "restaurant").map((m) => m.slot), ["dinner"])
    assert.equal(d.meals.at(-1)!.at, at ?? "19:30")
    assert.equal(d.notes[0].code, "eating_out")
  }
  assert.equal(monday(TRAINS, {}, { change: { kind: "eating_out", at: "12:45" } }).meals.find((m) => m.place === "restaurant")?.slot, "lunch")
})

Deno.test("no time, travelling, guests, custom", () => {
  assert.equal(monday(TRAINS, {}, { change: { kind: "no_time" } }).notes[0].code, "no_time")
  const away = monday({ meals: FOUR.map((m) => ({ ...m, place: "canteen" as const })), work: { kind: "office" } }, {}, { change: { kind: "travelling" } })
  assert.ok(away.meals.every((m) => m.place === null) && codes(away)[0] === "travelling" && !codes(away).includes("lunch_canteen"))
  assert.deepEqual(monday(TRAINS, {}, { change: { kind: "guests", people: 4 } }).notes[0], { code: "guests", value: 4, at: "19:30" })
  const moved = day(1, { meals: FOUR, training: [training("12:00")] })
  const d = monday(TRAINS, {}, { change: { kind: "custom", day: moved } })
  assert.deepEqual(d.training, moved.training)
  assert.equal(d.target!.carbs_g, monday(TRAINS).target!.carbs_g)
  // A session put on a rest day: never less than the usual amount. A session dropped: nothing is taken away.
  const l = life({ 1: TRAINS })
  assert.equal(build(l, { date: addDays(MONDAY, 1), change: { kind: "custom", day: { ...moved, weekday: 2 } } }).days[0].target!.carbs_g, 210)
  assert.equal(build(l, { change: { kind: "custom", day: day(1) } }).days[0].target!.carbs_g, build(l).days[0].target!.carbs_g)
})

Deno.test("property: every change on many days keeps the sums and the order", () => {
  for (let start = 360; start < 1320; start += 45) for (const sleep of ["22:00", "00:30"]) for (const at of [undefined, "07:30", "13:00", "19:45", "21:15", "23:30"]) {
    for (const kind of ["slept_badly", "late_meeting", "eating_out", "no_time", "travelling", "guests"] as const) {
      const d = monday({ sleep, meals: FOUR, training: [training(clock(start), 80, { kind: "endurance" })] }, {}, { change: { kind, at } })
      check(d, `${kind} ${at} ${clock(start)} ${sleep}`)
    }
  }
})

Deno.test("at most five notes, the most useful first", () => {
  const d = monday({ meals: FOUR, work: { kind: "office" }, training: [training("19:30", 100, { kind: "endurance" })] },
    { last_coffee: "18:00", kitchen: { fridge: true, microwave: true, canteen: false, restaurants: false } }, { change: { kind: "guests", people: 6 } })
  assert.deepEqual(codes(d), ["guests", "long_day_more", "dinner_late_light", "dinner_moved", "fuel_during"])
})

Deno.test("this moment: late, before training, after training", () => {
  const l = life({ 1: TRAINS }), d = build(l).days[0]
  assert.deepEqual(momentOf(l, d, minutes("12:00")!, true), { late: false, training: null })
  assert.deepEqual(momentOf(l, d, minutes("15:30")!, true), { late: false, training: "before" })
  assert.deepEqual(momentOf(l, d, minutes("19:15")!, true), { late: false, training: "after" })
  assert.deepEqual(momentOf(l, d, minutes("21:00")!, true), { late: true, training: "after" })
  assert.deepEqual(momentOf(l, d, minutes("00:20")!, false), { late: true, training: null })
})

Deno.test("a life from outside: unknown keys go, missing days are filled, wrong times and kinds are refused", () => {
  const read = validLife({ ...life(), days: [day(3, { wake: "06:00" })], diagnosis: "x", safety: "ok" })!
  assert.equal(read.days.length, 7)
  assert.equal(read.days[2].wake, "06:00")
  assert.ok(!JSON.stringify(read).includes("diagnosis"))
  assert.equal(validLife({ ...life(), household: { adults: 99, children: 1, portions: 3 } })!.household!.adults, 12)
  for (const bad of [
    null, {}, { days: "x" }, { ...life(), days: [day(1), day(1)] }, { ...life(), days: [day(1, { wake: "25:00" })] }, { ...life(), days: [day(1, { sleep: "7:00" })] },
    { ...life(), days: [day(1, { training: [training("18:00", NaN)] })] }, { ...life(), training_food: "never" }, { ...life(), safety: "pregnant" }, { ...life(), last_coffee: "noon" },
  ]) assert.equal(validLife(bad), null, JSON.stringify(bad))
})
