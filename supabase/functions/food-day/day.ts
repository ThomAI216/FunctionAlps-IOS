// food-day — the member's coming days: when they eat, how much, and what to know. No AI, nothing written.
import { addDays, type Life, localNow, safeTimeZone, validDate, validLife } from "./life.ts"
import { baseAmounts, type Db, isAdult, patientId, type Profile, readBirthDate, readCalendar, readChanges, readLife, readProfile } from "./member.ts"
import { buildDays, type FoodDays } from "./rhythm.ts"

export type Result = { status: number; body: unknown }
export const MAX_DAYS = 14
export const BODY_CHARS = 32_000

export async function runFoodDay(raw: unknown, db: Db, now = new Date()): Promise<Result> {
  const bad: Result = { status: 400, body: { error: "bad_request" } }
  if (!raw || typeof raw !== "object") return bad
  const input = raw as { from?: unknown; days?: unknown; preview?: unknown; time_zone?: unknown }
  const today = localNow(now, safeTimeZone(input.time_zone)).date
  const from = input.from == null ? today : validDate(input.from)
  const count = input.days ?? 1
  if (!from || typeof count !== "number" || !Number.isInteger(count) || count < 1 || count > MAX_DAYS) return bad
  const preview = input.preview == null ? null : validLife(input.preview)
  if (input.preview != null && !preview) return bad

  const patient = await patientId(db)
  if (!patient) return { status: 403, body: { error: "no_member" } }
  const dates = Array.from({ length: count }, (_, i) => addDays(from, i))
  return { status: 200, body: (await memberDays(db, patient, { dates, today, preview })).answer }
}

/**
 * The member's days as they really are: the usual week, what they changed, what the practice scheduled. Shared with
 * menu-scan, so both see the same day. `profile`: when the caller has read it already.
 */
export async function memberDays(
  db: Db, patient: string, ask: { dates: string[]; today: string; preview?: Life | null; profile?: Profile | null },
): Promise<{ life: Life; answer: FoodDays }> {
  const { dates, today } = ask, from = dates[0], to = dates[dates.length - 1]
  const [life, changes, calendar, profile, birth] = await Promise.all([
    ask.preview ?? readLife(db), readChanges(db, patient, from, to), readCalendar(db, from, to),
    ask.profile === undefined ? readProfile(db, patient) : ask.profile, readBirthDate(db, patient),
  ])
  const answer = buildDays({ life, base: baseAmounts(profile), adult: isAdult(profile, birth, today), dates, changes, calendar })
  return { life, answer: calendar ? answer : { ...answer, calendar_unread: true } }
}
