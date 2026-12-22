// What the three food functions read about the member, all under the member's own session (row level security), never
// with a service key. A read that fails throws: the request is then refused, never answered on half the facts
// (the workout calendar excepted, see readCalendar).
import { readScheduled, type Scheduled } from "./calendar.ts"
import { type DayChange, type Life, validChange, validLife, weekdayOf } from "./life.ts"
import type { Amounts } from "./rhythm.ts"

type Answer = PromiseLike<{ data: unknown; error: { message: string } | null }>
interface Query extends Answer {
  eq(column: string, value: unknown): Query
  gte(column: string, value: unknown): Query
  lte(column: string, value: unknown): Query
  in(column: string, values: unknown[]): Query
  maybeSingle(): Answer
}
/** The part of the Supabase client these functions use; tests give their own. */
export interface Db {
  rpc(name: string, args?: Record<string, unknown>): Answer
  from(table: string): { select(columns: string): Query }
}

export async function must(answer: Answer): Promise<unknown> {
  const { data, error } = await answer
  // The code of the failure is enough; a message could carry a value.
  if (error) throw new Error("database read failed")
  return data
}

export async function patientId(db: Db): Promise<string | null> {
  const id = await must(db.rpc("current_member_patient_id"))
  return typeof id === "string" && id ? id : null
}

export type Profile = {
  target_calories: number | null
  target_protein_g: number | null
  target_carbs_g: number | null
  target_fat_g: number | null
  app_age: number | null
  adult_confirmed_at: string | null
  ai_processing_opted_out_at: string | null
  dietary_pattern: string | null
}
const PROFILE = "target_calories,target_protein_g,target_carbs_g,target_fat_g,app_age,adult_confirmed_at,ai_processing_opted_out_at,dietary_pattern"

export async function readProfile(db: Db, patient: string): Promise<Profile | null> {
  return (await must(db.from("nb_patient_app_profiles").select(PROFILE).eq("patient_id", patient).maybeSingle())) as Profile | null
}

export async function readBirthDate(db: Db, patient: string): Promise<string | null> {
  const row = (await must(db.from("patients").select("date_of_birth").eq("id", patient).maybeSingle())) as { date_of_birth?: string | null } | null
  return row?.date_of_birth ?? null
}

export async function readLife(db: Db): Promise<Life> {
  const life = validLife((await must(db.rpc("member_food_life")) as { life?: unknown } | null)?.life)
  if (!life) throw new Error("member_food_life: unknown shape")
  return life
}

export async function readChanges(db: Db, patient: string, from: string, to: string): Promise<Map<string, DayChange>> {
  const rows = (await must(db.from("member_day_changes").select("day,change").eq("patient_id", patient).gte("day", from).lte("day", to))) as
    | { day: string; change: unknown }[]
    | null
  const changes = new Map<string, DayChange>()
  for (const row of rows ?? []) {
    const change = validChange(row.change, weekdayOf(row.day))
    if (change) changes.set(row.day, change)
  }
  return changes
}

/** The practice's workouts per date; null when they cannot be read. The one read the day can do without: it never throws. */
export async function readCalendar(db: Db, from: string, to: string): Promise<Map<string, Scheduled[]> | null> {
  try {
    const rows = await must(db.rpc("member_scheduled_workouts", { p_from: from, p_to: to }))
    if (rows === null || Array.isArray(rows)) return readScheduled(rows ?? [])
  } catch {
    // Said below: a fixed message, never the failure's own words.
  }
  console.error("[food-day] workout calendar not read")
  return null
}

/** The saved targets as whole numbers, or null when protein, carbs or fat is missing. */
export function baseAmounts(p: Profile | null): Amounts | null {
  const whole = (v: number | null | undefined) => (typeof v === "number" && Number.isFinite(v) && v > 0 ? Math.round(v) : 0)
  const protein_g = whole(p?.target_protein_g), carbs_g = whole(p?.target_carbs_g), fat_g = whole(p?.target_fat_g)
  if (!protein_g || !carbs_g || !fat_g) return null
  return { kcal: whole(p?.target_calories) || protein_g * 4 + carbs_g * 4 + fat_g * 9, protein_g, carbs_g, fat_g }
}

/** Full years on `today` ("yyyy-MM-dd"); null for a missing or impossible date (1900-01-01 is a placeholder). */
export function ageOn(birth: string | null, today: string): number | null {
  const m = birth?.slice(0, 10).match(/^(\d{4})-(\d{2})-(\d{2})$/)
  if (!m) return null
  const age = Number(today.slice(0, 4)) - Number(m[1]) - (today.slice(5) < `${m[2]}-${m[3]}` ? 1 : 0)
  return age >= 0 && age <= 110 ? age : null
}

/** 18 or more. Any sign of a younger member wins; with no sign at all the answer is no. */
export function isAdult(profile: Profile | null, birth: string | null, today: string): boolean {
  const ages = [ageOn(birth, today), typeof profile?.app_age === "number" ? profile.app_age : null].filter((a): a is number => a !== null)
  if (ages.some((a) => a < 18)) return false
  return ages.length > 0 || Boolean(profile?.adult_confirmed_at)
}
