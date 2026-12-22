// food-day — the member's coming days: when they eat, how much, and what to know. No AI, nothing written.
import { addDays, localNow, safeTimeZone, validDate, validLife } from "./life.ts"
import { baseAmounts, type Db, isAdult, patientId, readBirthDate, readChanges, readLife, readProfile } from "./member.ts"
import { buildDays } from "./rhythm.ts"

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
  const [life, changes, profile, birth] = await Promise.all([
    preview ?? readLife(db), readChanges(db, patient, dates[0], dates[count - 1]), readProfile(db, patient), readBirthDate(db, patient),
  ])
  return { status: 200, body: buildDays({ life, base: baseAmounts(profile), adult: isAdult(profile, birth, today), dates, changes }) }
}
