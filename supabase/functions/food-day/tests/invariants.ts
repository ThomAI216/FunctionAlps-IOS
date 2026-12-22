// What must hold on any day food-day answers, for the tests of the rhythm and of the practice's calendar.
import assert from "node:assert/strict"
import { clock, minutes } from "../life.ts"
import { type FoodDay, NOTE_CODES } from "../rhythm.ts"

export const times = (d: FoodDay) => d.meals.map((m) => `${m.slot} ${m.at}${m.role ? ` ${m.role}` : ""}`)

/** Minutes from the day's own midnight: past 24 h for what comes after it. */
function axis(d: { wake: string; sleep: string }, at: string): number {
  const wake = minutes(d.wake)!, bed = minutes(d.sleep)! <= wake ? minutes(d.sleep)! + 1440 : minutes(d.sleep)!, t = minutes(at)!
  return t < wake && t + 1440 <= bed ? t + 1440 : t
}

/** Everything that must hold on any day, whatever the member told us. */
export function check(d: FoodDay, label: string) {
  assert.ok(!/NaN|undefined|Infinity/.test(JSON.stringify(d)), label)
  if (d.target) {
    for (const key of ["kcal", "protein_g", "carbs_g", "fat_g"] as const) {
      assert.equal(d.meals.reduce((a, m) => a + m.amounts![key], 0), d.target[key], `${label} ${key}`)
      for (const m of d.meals) assert.ok(Number.isInteger(m.amounts![key]) && m.amounts![key] >= 0, label)
    }
  }
  const at = d.meals.map((m) => axis(d, m.at))
  for (const t of d.training.filter((x) => x.kind !== "yoga" && x.kind !== "walk")) {
    const start = axis(d, t.at)
    for (const m of at) assert.ok(m < start || m >= start + t.minutes, `${label}: a meal at ${clock(m)} inside ${t.at} + ${t.minutes}`)
  }
  assert.equal(new Set(at).size, at.length, `${label}: two meals at once ${times(d)}`)
  // In the order they are eaten, and before bed. Not asked of a day with more than five hours of training, nor
  // of a table booked or a meal the member themselves eats after bedtime.
  const bed = axis(d, d.sleep) <= minutes(d.wake)! ? axis(d, d.sleep) + 1440 : axis(d, d.sleep)
  if (d.training.reduce((a, t) => a + t.minutes, 0) <= 300) {
    d.meals.forEach((m, i) => assert.ok(i === 0 || at[i] > at[i - 1] && (at[i] < bed || m.place === "restaurant" || (m.moved_from ? axis(d, m.moved_from) >= bed : m.slot !== "snack")), `${label}: order ${times(d)}`))
  }
  assert.ok(d.notes.length <= 5 && d.notes.every((n) => NOTE_CODES.includes(n.code)), label)
  assert.ok(d.meals.filter((m) => m.role === "before").length <= 1 && d.meals.filter((m) => m.role === "after").length <= 1, label)
  for (const m of d.meals) assert.notEqual(m.moved_from, m.at, label)
}
