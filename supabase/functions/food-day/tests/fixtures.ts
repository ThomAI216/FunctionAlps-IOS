// A member for the food tests, and a database that answers like PostgREST under their session. Nobody's real data.
import { type Life, type LifeDay, type LifeTraining, standardDay } from "../life.ts"
import type { Db } from "../member.ts"

export const training = (at: string, minutes = 45, more: Partial<LifeTraining> = {}): LifeTraining => ({ kind: "strength", at, minutes, effort: "medium", ...more })
export const day = (weekday: number, more: Partial<LifeDay> = {}): LifeDay => ({ ...standardDay(weekday), ...more })
/** A life with the rhythm on; `days` replaces the weekdays given. */
export function life(days: Record<number, Partial<LifeDay>> = {}, more: Partial<Life> = {}): Life {
  return {
    household: null, days: [1, 2, 3, 4, 5, 6, 7].map((n) => day(n, days[n])), kitchen: null, cooking: null, training_food: "both", budget: null,
    last_coffee: null, follow_rhythm: true, safety: "ok", ...more,
  }
}
export const BASE = { kcal: 1850, protein_g: 95, carbs_g: 210, fat_g: 70 }
/** A row of `member_scheduled_workouts` (CLINICAL migration 385). */
export const workout = (scheduled_on: string, title: string, start_time: string | null = null, est_minutes: number | null = null, status = "sent") => ({
  id: "e1", session_id: "s1", scheduled_on, start_time, status, note: "for your knee", title, est_minutes, has_video: false, block_count: 3,
})
/** 2026-12-21 is a Monday. */
export const MONDAY = "2026-12-21"
export const NOW = new Date("2026-12-21T09:00:00Z")

export const PROFILE = {
  target_calories: 1850, target_protein_g: 95, target_carbs_g: 210, target_fat_g: 70, app_age: 41, adult_confirmed_at: "2026-01-01T00:00:00Z",
  ai_processing_opted_out_at: null, dietary_pattern: null,
}
export type World = {
  patient: string | null
  consents: { consent_key: string; accepted: boolean }[]
  /** `member_ai_take` */
  take: boolean | (() => boolean)
  life: unknown
  /** `member_menu_avoid`; an Error makes it fail. */
  avoid: unknown
  /** `member_scheduled_workouts`, rows as the RPC answers them; an Error makes it fail. */
  calendar: unknown
  /** Any other RPC by name: its answer, or a function of its arguments; an Error makes it fail. */
  rpcs?: Record<string, unknown>
  /** Rows per table; an Error makes the read fail. */
  tables: Record<string, Record<string, unknown>[] | Error>
}
export function world(more: Partial<World> = {}): World {
  return {
    patient: "p1", consents: [{ consent_key: "health_data_processing", accepted: true }], take: true, life: life(), avoid: [], calendar: [], ...more,
    tables: { nb_patient_app_profiles: [{ patient_id: "p1", ...PROFILE }], patients: [{ id: "p1", date_of_birth: "1985-04-02" }], member_day_changes: [], ...more.tables },
  }
}

/** Filters really filter and unknown tables, columns or functions fail, so a wrong name breaks the test. */
export function fakeDb(w: World): { db: Db; log: string[] } {
  const log: string[] = []
  const ok = (data: unknown) => Promise.resolve({ data, error: null })
  const fail = (message: string) => Promise.resolve({ data: null, error: { message } })
  const db = {
    rpc(name: string, args: Record<string, unknown> = {}) {
      log.push(args.p_feature ? `${name}:${args.p_feature}` : name)
      switch (name) {
        case "current_member_patient_id": return ok(w.patient)
        case "member_pending_consents": return "p_locale" in args && args.p_include_drafts === false ? ok(w.consents) : fail("bad arguments")
        case "member_ai_take": return ok(typeof w.take === "function" ? w.take() : w.take)
        case "member_menu_avoid": return w.avoid instanceof Error ? fail(w.avoid.message) : ok(w.avoid)
        case "member_scheduled_workouts": {
          if (typeof args.p_from !== "string" || typeof args.p_to !== "string") return fail("bad arguments")
          if (w.calendar instanceof Error) return fail(w.calendar.message)
          const [from, to] = [args.p_from, args.p_to]
          return ok(Array.isArray(w.calendar) ? w.calendar.filter((r) => !r?.scheduled_on || r.scheduled_on >= from && r.scheduled_on <= to) : w.calendar)
        }
        case "member_food_life": return ok({ life: w.life, saved: true, from_answers: [] })
        default: {
          if (!w.rpcs || !(name in w.rpcs)) return fail(`no function ${name}`)
          const answer = typeof w.rpcs[name] === "function" ? w.rpcs[name](args) : w.rpcs[name]
          return answer instanceof Error ? fail(answer.message) : ok(answer)
        }
      }
    },
    from(table: string) {
      return {
        select(columns: string) {
          log.push(table)
          const source = w.tables[table]
          let rows = Array.isArray(source) ? [...source] : []
          const pick = (row: Record<string, unknown>) => Object.fromEntries(columns.split(",").map((c) => [c, row[c]]))
          const answer = (one: boolean) => {
            if (!source) return fail(`no table ${table}`)
            if (source instanceof Error) return fail(source.message)
            const out = rows.map(pick)
            return ok(one ? out[0] ?? null : out)
          }
          const query = {
            eq(c: string, v: unknown) { rows = rows.filter((r) => r[c] === v); return query },
            gte(c: string, v: string) { rows = rows.filter((r) => String(r[c]) >= v); return query },
            lte(c: string, v: string) { rows = rows.filter((r) => String(r[c]) <= v); return query },
            in(c: string, v: unknown[]) { rows = rows.filter((r) => v.includes(r[c])); return query },
            maybeSingle: () => answer(true),
            // deno-lint-ignore no-explicit-any
            then: (a: any, b: any) => answer(false).then(a, b),
          }
          return query
        },
      }
    },
  }
  return { db: db as unknown as Db, log }
}

export type Sent = { url: string; body: Record<string, unknown> }
/** A call that never answers, until it is aborted. */
export const HANGS = { hangs: true }
/** The model, played by a list of replies: a string is the message content, a number is an HTTP status. */
export function fakeModel(replies: (string | number | Record<string, unknown> | Error)[]): { fetch: typeof fetch; sent: Sent[]; aborted: () => number } {
  const sent: Sent[] = []
  let aborted = 0
  const fake = (input: string | URL | Request, init?: RequestInit) => {
    sent.push({ url: String(input), body: JSON.parse(String(init?.body)) })
    const reply = replies[Math.min(sent.length, replies.length) - 1]
    if (reply === HANGS) {
      const signal = init!.signal!
      return new Promise<Response>((_, reject) => signal.addEventListener("abort", () => { aborted++; reject(signal.reason) }))
    }
    if (reply instanceof Error) return Promise.reject(reply)
    if (typeof reply === "number") return Promise.resolve(new Response("the member said secret words", { status: reply }))
    if (typeof reply === "object" && "status" in reply) return Promise.resolve(new Response(String(reply.text), { status: Number(reply.status) }))
    return Promise.resolve(new Response(JSON.stringify({ choices: [{ message: typeof reply === "string" ? { content: reply } : reply }] }), { status: 200 }))
  }
  return { fetch: fake as typeof fetch, sent, aborted: () => aborted }
}

/** Sets the environment for one test and puts it back. */
export async function withEnv(values: Record<string, string | undefined>, run: () => Promise<void>): Promise<void> {
  const before = Object.keys(values).map((k) => [k, Deno.env.get(k)] as const)
  const set = (k: string, v: string | undefined) => (v === undefined ? Deno.env.delete(k) : Deno.env.set(k, v))
  for (const [k, v] of Object.entries(values)) set(k, v)
  try {
    await run()
  } finally {
    before.forEach(([k, v]) => set(k, v))
  }
}
export const AI_ON = {
  FOOD_LIFE_AI_ENABLED: "true", INFOMANIAK_AI_API_KEY: "ik", INFOMANIAK_AI_PRODUCT_ID: undefined, INFOMANIAK_PRODUCT_ID: undefined,
  SOVEREIGN_CHAT_MODEL: undefined, SOVEREIGN_VISION_MODEL: undefined,
}
