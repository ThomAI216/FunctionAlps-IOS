// The workouts the practice put on the member's calendar (`member_scheduled_workouts`, CLINICAL migration 385), laid over
// the usual week by date. Pure: the read is in member.ts. The saved week itself never changes. Rules: docs/FOOD_LIFE.md.
import { BOUNDS, bounded, type LifeDay, type LifeTraining, minutes, oneOf, validDate } from "./life.ts"

/** One entry that counts. `at` null = no set time that day. */
export type Scheduled = { at: string | null; minutes: number; kind: LifeTraining["kind"]; title: string | null }
/** A training of one date. The two extra fields stand on the practice's own only, and are never saved (life.ts drops them). */
export type DayTraining = LifeTraining & { title?: string; by_practice?: true }

export const CALENDAR = { title: 80, minutes: 45, at: "18:00", near: 120 } as const
/** A skipped or cancelled workout, or a status added later, is no training. */
const COUNTED = ["sent", "scheduled", "done"] as const

/** What the title says it is. No word we know: strength, which never promises more food and never talks of fuel. */
export function kindOf(title: string): LifeTraining["kind"] {
  if (/interval|hiit|sprint/i.test(title)) return "intervals"
  if (/yoga|mobilit|stretch|pilates/i.test(title)) return "yoga"
  if (/walk|marche|hike/i.test(title)) return "walk"
  if (/\brun|bike|cycl|swim|endurance|cardio|zone 2|course|vélo/i.test(title)) return "endurance"
  return "strength"
}

/** The rows of the RPC that count, per date; a row we cannot read is left out. */
export function readScheduled(rows: unknown[]): Map<string, Scheduled[]> {
  const byDate = new Map<string, Scheduled[]>()
  for (const raw of rows) {
    const r = (raw ?? {}) as Record<string, unknown>
    const date = validDate(r.scheduled_on)
    if (!date || !oneOf(COUNTED, r.status)) continue
    const at = typeof r.start_time === "string" ? r.start_time.slice(0, 5) : null
    // Whole characters, so an emoji at the end is never cut in two.
    const title = typeof r.title === "string" ? [...r.title.trim()].slice(0, CALENDAR.title).join("").trim() : ""
    const entry = { at: minutes(at) === null ? null : at, minutes: bounded(r.est_minutes, BOUNDS.minutes) ?? CALENDAR.minutes, kind: kindOf(title), title: title || null }
    byDate.set(date, [...(byDate.get(date) ?? []), entry])
  }
  return byDate
}

/**
 * The usual day with that date's workouts in it. Each takes the place of one typed training (the same kind, or one that
 * starts within two hours of it) or stands beside them; four at most, the practice's first.
 */
export function overlay(day: LifeDay, entries: Scheduled[]): LifeDay & { training: DayTraining[] } {
  if (entries.length === 0) return day
  const asked = [...entries].sort((a, b) => (a.at ?? "99").localeCompare(b.at ?? "99")).slice(0, BOUNDS.training)
  const usualAt = day.training[0]?.at ?? CALENDAR.at
  const apart = (e: Scheduled, t: LifeTraining) => Math.abs(minutes(e.at ?? usualAt)! - minutes(t.at)!)
  const near = (e: Scheduled, t: LifeTraining) => apart(e, t) <= CALENDAR.near
  const same = (e: Scheduled, t: LifeTraining) => e.kind === t.kind

  // The surest pairs first, so the order of the entries does not decide who replaces what.
  const left = new Set(day.training), instead = new Map<Scheduled, LifeTraining>()
  for (const fits of [(e: Scheduled, t: LifeTraining) => same(e, t) && (e.at === null || near(e, t)), near, same]) {
    for (const e of asked) {
      if (instead.has(e)) continue
      const typed = [...left].filter((t) => fits(e, t)).sort((a, b) => apart(e, a) - apart(e, b))[0]
      if (typed) { instead.set(e, typed); left.delete(typed) }
    }
  }
  const practice = asked.map((e): DayTraining => {
    const typed = instead.get(e)
    return { kind: e.kind, at: e.at ?? typed?.at ?? usualAt, minutes: e.minutes, effort: typed?.effort ?? "medium", ...(e.title ? { title: e.title } : {}), by_practice: true }
  })
  return { ...day, training: [...practice, ...[...left].slice(0, BOUNDS.training - practice.length)].sort((a, b) => a.at.localeCompare(b.at)) }
}
