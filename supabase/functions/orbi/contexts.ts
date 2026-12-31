// orbi — what he knows of the person: a day, a week, a month, and in general (the owner, 2026-12-24: "very important to me"). Table `orbi_contexts`, the member's own: read and written with
// THEIR session, never a service key. FACTS are counted here from what is stored: how many days, how often, at what hour, and nothing that a person would have to interpret. A day is counted from
// its rows, a week is the sum of its days, a month of its weeks, the general one of its months. NOTES are what they said (notes.ts).
// Never counted: the hours of a night and anything a watch measured, a weight, a calorie, a workout's title, a lab value.
import { addDays, weekdayOf } from "../food-day/life.ts"
import { must } from "../food-day/member.ts"
import { within } from "../nutrition-coach/cards.ts"
import { clockOf, dayOf, num } from "../nutrition-coach/food.ts"
import { isObject, type Raw } from "./input.ts"
import type { Night } from "./night.ts"
import { type Done, type Habit, habitText, learn, type Logs, readHabits } from "./habits.ts"
import { KINDS, LASTS, type NewNote, type Note, type Scope, SCOPES } from "./notes.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"
import type { Speech } from "./tongues.ts"

/** How many days said it, how many of them low, how many good. */
type Share = [number, number, number]
/** How many, and their sum: minutes of the day. */
type Mean = [number, number]
export type Tally = {
  days: number
  rested?: Share; energy?: Share; mood?: Share; calm?: Share; digestion?: Share
  meals?: [days: number, count: number]; breakfast?: number; dinner?: Mean
  coffee?: [days: number, cups: number]; last_coffee?: Mean
  moved?: [days: number, minutes: number]; actions?: [days: number, count: number]; supplements?: number
}
/** A day also keeps what the questions need: the last hours, an action left aside, and the hours of the night as they TOLD them. The check-in's own columns are not read for it: a watch may have filled them. */
export type DayFacts = Tally & { missed?: { name: string; days: number }; night?: Night }
export type Context = { scope: Scope | "habits"; from: string; facts: Raw; notes: Note[] }

export const GENERAL = "1970-01-01"
const STALE_MS = 10 * 60_000
const WEEKS = 5, DAYS_KEPT = 14
const ASKED = [["rested", "sleep_refreshed"], ["energy", "energy_overall"], ["mood", "mood_score"], ["calm", "stress_score"], ["digestion", "gut_overall"]] as const
const monday = (day: string) => addDays(day, 1 - weekdayOf(day))
/** A week belongs to the month of its Thursday, once and not twice. */
const monthOf = (week: string) => `${addDays(week, 3).slice(0, 7)}-01`
const minuteOf = (clock: string) => Number(clock.slice(0, 2)) * 60 + Number(clock.slice(3, 5))
const clockFrom = ([n, sum]: Mean) => { const at = Math.round(sum / n / 5) * 5; return `${String(Math.floor(at / 60)).padStart(2, "0")}:${String(at % 60).padStart(2, "0")}` }

/** The sum of several; what none of them holds stays absent. */
export function sum(all: Tally[]): Tally {
  const out: Record<string, number | number[]> = {}
  for (const t of all) for (const [key, value] of Object.entries(t)) {
    if (key === "missed") continue
    const before = out[key]
    if (Array.isArray(value)) out[key] = Array.isArray(before) ? value.map((v, i) => v + (before[i] ?? 0)) : [...value]
    else if (typeof value === "number") out[key] = (typeof before === "number" ? before : 0) + value
  }
  return { days: 0, ...out } as Tally
}

/** Everything stored since `from`. Null = nothing could be read, and then nothing is written over. */
async function readLogs(reads: Reads, from: string) {
  const start = `${addDays(from, -1)}T00:00:00Z`
  const [checkins, meals, drinks, pills, done, habits, own, runs, changes] = await Promise.all([
    reads.since("patient_daily_checkins", "checkin_date,sleep_refreshed,energy_overall,mood_score,stress_score,gut_overall", "checkin_date", from),
    reads.since("nb_meal_logs", "logged_at,meal_type,name", "logged_at", start), reads.since("member_drinks", "day,taken_at,key,ml,caffeine_mg", "day", from),
    reads.since("nb_supplement_logs", "supplement_name,taken,taken_at", "taken_at", start), reads.since("habit_completions", "habit_id,completion_date", "completion_date", from),
    reads.since("habits", "id,title,status"), reads.since("member_workouts", "day,start_time,kind,minutes", "day", from), reads.since("training_session_runs", "started_at,completed_at", "started_at", start), reads.since("member_day_changes", "day,change", "day", from),
  ])
  return [checkins, meals, drinks, pills, done, own, runs, changes].every((r) => r === null) ? null : { checkins, meals, drinks, pills, done, habits, own, runs, changes }
}
type Read = NonNullable<Awaited<ReturnType<typeof readLogs>>>
const momentIn = (zone: string) => (at: unknown) => (typeof at === "string" ? { day: dayOf(at, zone), minute: minuteOf(clockOf(new Date(at), zone)) } : null)
/** The training they put in a day themselves. */
const toldMoves = (changes: Raw[]) => changes.flatMap((c) => { const day = isObject(c.change) && isObject(c.change.day) ? c.change.day : null; return rows(day?.training).map((t) => ({ day: c.day, kind: t.kind, at: t.at, minutes: num(t.minutes) ?? 0 })) })

/** What the habits are learnt from (habits.ts). */
function habitLogs({ drinks, meals, pills, own, changes }: Read, zone: string, today: string): Logs {
  const moment = momentIn(zone), clock = (v: unknown) => (typeof v === "string" && /^\d\d:\d\d/.test(v) ? minuteOf(v) : null), ok = (d: Done) => typeof d.day === "string" && d.day <= today
  const done = (own ?? []).map((w): Done => ({ day: String(w.day), minute: clock(w.start_time), what: String(w.kind), minutes: num(w.minutes) ?? undefined }))
  // A workout told with its exercises stands in the day too: once.
  const told = toldMoves(changes ?? []).filter((t) => !done.some((d) => d.day === t.day && d.what === t.kind)).map((t): Done => ({ day: String(t.day), minute: clock(t.at), what: String(t.kind), minutes: t.minutes || undefined }))
  return {
    drinks: (drinks ?? []).map((d): Done => ({ day: String(d.day), minute: moment(d.taken_at)?.minute ?? null, what: typeof d.key === "string" ? d.key : "", ml: num(d.ml) ?? undefined })).filter(ok), moves: [...done, ...told].filter(ok),
    meals: (meals ?? []).map((m): Done => { const at = moment(m.logged_at); return { day: at?.day ?? "9999", minute: at?.minute ?? null, what: String(m.meal_type), name: label(m.name, 80) || undefined } }).filter(ok),
    pills: (pills ?? []).filter((s) => s.taken === true).map((s): Done => { const at = moment(s.taken_at); return { day: at?.day ?? "9999", minute: at?.minute ?? null, what: "pill", name: label(s.supplement_name, 80) || undefined } }).filter(ok),
  }
}

/** By day. */
function countDays({ checkins, meals, drinks, pills, done, habits, own, runs, changes }: Read, from: string, today: string, zone: string): Map<string, DayFacts> {
  const out = new Map<string, DayFacts>()
  const on = (day: unknown): DayFacts | null => {
    if (typeof day !== "string" || day < from || day > today) return null
    return out.get(day) ?? out.set(day, { days: 1 }).get(day)!
  }
  const moment = momentIn(zone)
  for (const c of checkins ?? []) for (const [key, column] of ASKED) {
    const v = num(c[column]), day = v === null ? null : on(c.checkin_date)
    if (day && v !== null) day[key] = [1, v < 40 ? 1 : 0, v > 60 ? 1 : 0]
  }
  for (const m of meals ?? []) {
    const at = moment(m.logged_at), day = on(at?.day)
    if (!day || !at) continue
    day.meals = [1, (day.meals?.[1] ?? 0) + 1]
    if (m.meal_type === "breakfast") day.breakfast = 1
    if (m.meal_type === "dinner") day.dinner = [1, at.minute]
  }
  for (const d of drinks ?? []) {
    const at = moment(d.taken_at), day = (num(d.caffeine_mg) ?? 0) >= 20 ? on(d.day) : null
    if (!day || !at) continue
    day.coffee = [1, (day.coffee?.[1] ?? 0) + 1]
    day.last_coffee = [1, Math.max(day.last_coffee?.[1] ?? 0, at.minute)]
  }
  for (const s of pills ?? []) { const day = s.taken === true ? on(moment(s.taken_at)?.day) : null; if (day) day.supplements = 1 }
  for (const a of done ?? []) { const day = on(a.completion_date); if (day) day.actions = [1, (day.actions?.[1] ?? 0) + 1] }
  // What was done, else the training they put in that day themselves: the longer of the two, never both.
  const minutes = new Map<string, number>(), told = new Map<string, number>()
  const add = (to: Map<string, number>, day: unknown, n: number) => { if (typeof day === "string" && n > 0) to.set(day, (to.get(day) ?? 0) + n) }
  for (const w of own ?? []) add(minutes, w.day, num(w.minutes) ?? 1)
  for (const r of runs ?? []) if (typeof r.completed_at === "string" && typeof r.started_at === "string") add(minutes, dayOf(r.started_at, zone), Math.min(240, Math.round((Date.parse(r.completed_at) - Date.parse(r.started_at)) / 60_000)))
  for (const t of toldMoves(changes ?? [])) add(told, t.day, t.minutes)
  for (const date of new Set([...minutes.keys(), ...told.keys()])) { const day = on(date); if (day) day.moved = [1, Math.max(minutes.get(date) ?? 0, told.get(date) ?? 0)] }
  const left = leftAside(habits ?? [], done ?? [], today)
  if (left) { const day = on(today); if (day) day.missed = left }
  return out
}

/** An action done several times, then not for some days, longer than its own rhythm explains. */
export function leftAside(habits: Raw[], done: Raw[], today: string): { name: string; days: number } | null {
  const gap = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000)
  const found = habits.filter((h) => h.status === "active").flatMap((h) => {
    const days = [...new Set(done.filter((d) => d.habit_id === h.id && typeof d.completion_date === "string").map((d) => d.completion_date as string))].sort()
    if (days.length < 3) return []
    const gaps = days.slice(1).map((d, i) => gap(days[i], d)).sort((a, b) => a - b), usual = gaps[Math.floor(gaps.length / 2)], since = gap(days.at(-1)!, today)
    return since > 3 && since > usual * 2 && since <= 21 && label(h.title) ? [{ name: label(h.title), days: since - 1 }] : []
  })
  return found.sort((a, b) => a.days - b.days)[0] ?? null
}

const note = (v: unknown): Note[] => rows(v).flatMap((n) => { const kind = KINDS.find((k) => k === n.kind), id = uuid(n.id), text = label(n.text, 160); return kind && id && text && typeof n.on === "string" ? [{ id, kind, text, on: n.on.slice(0, 10) }] : [] })

/** Everything he knows of one member, for one request. */
export class Knowledge {
  private constructor(private readonly reads: Reads, public all: Context[], private readonly readable: boolean, private readonly counted: number | null) {}

  /** What is stored. Counted anew by `refresh` the first time today, then every ten minutes of a conversation, beside the answer. */
  static async load(reads: Reads): Promise<Knowledge> {
    const found = await reads.contexts(), today = rows(found).find((r) => r.scope === "day" && r.period_start === reads.now.date), at = Date.parse(String(today?.updated_at))
    return new Knowledge(reads, rows(found).flatMap((r) => {
      const scope = ([...SCOPES, "habits"] as const).find((s) => s === r.scope)
      return scope && typeof r.period_start === "string" ? [{ scope, from: r.period_start, facts: isObject(r.facts) ? r.facts : {}, notes: note(r.notes) }] : []
    }), Array.isArray(found), Number.isNaN(at) ? null : at)
  }
  /** Nothing is written over what could not be read. */
  get due(): boolean { return this.readable && (!this.of("day", this.reads.now.date) || (this.counted !== null && this.reads.at.getTime() - this.counted > STALE_MS)) }
  get empty(): boolean { return this.all.length === 0 }
  of(scope: Context["scope"], from: string): Context | undefined { return this.all.find((c) => c.scope === scope && c.from === from) }

  /** The figures again, from the last five weeks. Soft: a failure leaves what was there. */
  async refresh(): Promise<void> {
    const today = this.reads.now.date, first = addDays(monday(today), -7 * (WEEKS - 1)), [read, life] = await Promise.all([readLogs(this.reads, first), this.reads.life()])
    if (!read) return
    const days = countDays(read, first, today, this.reads.timeZone), off = this.of("habits", GENERAL)?.facts.off
    const put = new Map<string, { scope: Context["scope"]; from: string; facts: Tally | Raw }>()
    const set = (scope: Context["scope"], from: string, facts: Tally | Raw) => put.set(`${scope} ${from}`, { scope, from, facts })
    for (const [date, facts] of days) if (date > addDays(today, -DAYS_KEPT)) set("day", date, facts)
    if (!days.has(today)) set("day", today, { days: 0 })
    // Told, not counted: it stays.
    for (const c of this.all) { const day = c.scope === "day" ? put.get(`day ${c.from}`) : undefined; if (day) day.facts = { ...day.facts, ...(isObject(c.facts.night) ? { night: c.facts.night } : {}), ...(isObject(c.facts.coach) ? { coach: c.facts.coach } : {}) } }
    const weeks = new Map<string, Tally>()
    for (let i = 0; i < WEEKS; i++) {
      const week = addDays(first, 7 * i), own = [...days].filter(([d]) => monday(d) === week).map(([, t]) => t)
      if (own.length > 0) { weeks.set(week, sum(own)); set("week", week, weeks.get(week)!) }
    }
    // Only a month whose weeks are all here is counted again: an older one stays as it was.
    const months = new Map(this.all.filter((c) => c.scope === "month").map((c) => [c.from, c.facts as Tally]))
    for (const month of new Set([...weeks.keys()].map(monthOf))) {
      const whole = monthOf(addDays(first, -7)) !== month
      if (whole || !months.has(month)) { months.set(month, sum([...weeks].filter(([w]) => monthOf(w) === month).map(([, t]) => t))); set("month", month, months.get(month)!) }
    }
    set("general", GENERAL, sum([...months.values()]))
    set("habits", GENERAL, { list: learn({ ...habitLogs(read, this.reads.timeZone, today), nights: this.nights }, life?.saved ? life.life : null, today, isObject(off) ? off : {}), ...(isObject(off) ? { off } : {}) })
    const fresh = [...put.values()]
    this.all = [...fresh.map((f) => ({ scope: f.scope, from: f.from, facts: f.facts as Raw, notes: this.of(f.scope, f.from)?.notes ?? [] })), ...this.all.filter((c) => !put.has(`${c.scope} ${c.from}`))]
    await this.write("facts", this.reads.db.rpc("member_orbi_facts_put", { p_rows: fresh.map((f) => ({ scope: f.scope, period_start: f.from, facts: f.facts })) }))
  }

  private get nights(): { day: string; bed?: string; wake?: string }[] {
    return this.all.filter((c) => c.scope === "day" && isObject(c.facts.night)).map((c) => ({ day: c.from, ...(c.facts.night as Night) }))
  }
  /** The hours of a night they just told, kept with its day: for the questions, the package and the habit. */
  async tellNight(night: Night, day: string): Promise<void> {
    const old = this.of("day", day), facts = { days: 0, ...(old?.facts ?? {}), night }
    this.all = [{ scope: "day", from: day, facts, notes: old?.notes ?? [] }, ...this.all.filter((c) => c !== old)]
    await this.write("night", this.reads.db.rpc("member_orbi_facts_put", { p_rows: [{ scope: "day", period_start: day, facts }] }))
  }

  /** What he opened with on the last days, and the last day words needed a person (coach.ts): in their own row, so that every phone of theirs keeps the same measure. Topics and a mark, no word. */
  get coached(): { opened: { topic: string; on: string }[]; rested: string | null } {
    const days = this.all.filter((c) => c.scope === "day" && isObject(c.facts.coach)).map((c) => ({ on: c.from, coach: c.facts.coach as Raw }))
    return { opened: days.flatMap(({ on, coach }) => (Array.isArray(coach.opened) ? coach.opened : []).filter((t): t is string => typeof t === "string").map((topic) => ({ topic: topic.slice(0, 60), on }))),
      rested: days.filter((d) => d.coach.rest === true).map((d) => d.on).sort().at(-1) ?? null }
  }
  async markCoach(mark: { opened: string } | { rest: true }, day: string): Promise<void> {
    const old = this.of("day", day), before = isObject(old?.facts.coach) ? old.facts.coach : {}, had = Array.isArray(before.opened) ? before.opened as string[] : []
    const coach = "rest" in mark ? { ...before, rest: true } : { ...before, opened: [...new Set([...had, mark.opened])].slice(-6) }, facts = { days: 0, ...(old?.facts ?? {}), coach }
    this.all = [{ scope: "day", from: day, facts, notes: old?.notes ?? [] }, ...this.all.filter((c) => c !== old)]
    await this.write("coach", this.reads.db.rpc("member_orbi_facts_put", { p_rows: [{ scope: "day", period_start: day, facts }] }))
  }

  get habits(): Habit[] { return readHabits(this.of("habits", GENERAL)?.facts, this.reads.now.date) }

  /** The notes that still hold, the newest first within each scope. */
  notes(): (Note & { scope: Scope; from: string })[] {
    const today = this.reads.now.date
    return SCOPES.flatMap((scope) => this.all.filter((c) => c.scope === scope).flatMap((c) => c.notes.map((n) => ({ ...n, scope, from: c.from }))).filter((n) => n.on >= addDays(today, -LASTS[scope])).sort((a, b) => b.on.localeCompare(a.on)))
  }
  periodOf(scope: Scope): string { const d = this.reads.now.date; return { day: d, week: monday(d), month: `${d.slice(0, 7)}-01`, general: GENERAL }[scope] }

  /** Written with the reply that was made anyway. What fails is lost, and said nowhere: it was never promised. */
  async keep(notes: NewNote[]): Promise<Note[]> {
    const kept = await Promise.all(notes.map(async (n) => (await this.write("note", this.reads.db.rpc("member_orbi_note_put", { p_scope: n.scope, p_period_start: this.periodOf(n.scope), p_note: n.note, p_replaces: n.replaces })) ? n.note : null)))
    return kept.filter((n): n is Note => n !== null)
  }
  private async write(what: string, call: Parameters<typeof must>[0]): Promise<boolean> {
    try { await within(2_500, must(call)); return true } catch { console.error("[orbi] not written:", what); return false }
  }

  /** The figures of the day before, for the questions: a night is about the evening before it. */
  before(): Raw {
    const facts = this.of("day", addDays(this.reads.now.date, -1))?.facts as Tally | undefined
    const night = this.of("day", this.reads.now.date)?.facts.night as Night | undefined
    return { ...(night?.bed ? { bed: night.bed } : {}), ...(facts?.last_coffee ? { last_coffee: clockFrom(facts.last_coffee) } : {}), ...(facts?.dinner ? { last_meal: clockFrom(facts.dinner) } : {}) }
  }
  get missed(): string | null { const m = this.of("day", this.reads.now.date)?.facts.missed; return isObject(m) ? label(m.name) || null : null }
}

// ---- in words ----------------------------------------------------------------------------------------------------------

type Words = Record<Speech, string>
const NAMES: Record<typeof ASKED[number][0], Words> = {
  rested: { en: "Rested after the night", fr: "Repos après la nuit", de: "Erholt nach der Nacht", it: "Riposo dopo la notte" }, energy: { en: "Energy", fr: "Énergie", de: "Energie", it: "Energia" }, mood: { en: "Mood", fr: "Humeur", de: "Stimmung", it: "Umore" },
  calm: { en: "Calm", fr: "Calme", de: "Ruhe", it: "Calma" }, digestion: { en: "Digestion", fr: "Digestion", de: "Verdauung", it: "Digestione" },
}
const one = (n: number, single: string, several: string) => `${n} ${n === 1 ? single : several}`
const SAY = {
  days: (n: number): Words => ({ en: one(n, "day", "days"), fr: one(n, "jour", "jours"), de: one(n, "Tag", "Tagen"), it: one(n, "giorno", "giorni") }),
  share: ([n, low, good]: Share): Words => {
    const d = SAY.days(n)
    return { en: `good ${good}, low ${low}, over ${d.en}`, fr: `bon ${good}, bas ${low}, sur ${d.fr}`, de: `gut ${good}, tief ${low}, an ${d.de}`, it: `buono ${good}, basso ${low}, su ${d.it}` }
  },
}

/** Plain statements with their number and how many days, in his language. */
export function sentences(facts: Raw, lang: Speech): string[] {
  const t = facts as Partial<Tally>, out: string[] = [], add = (w: Words) => out.push(w[lang])
  const night = facts.night as Night | undefined
  if (night?.bed || night?.wake) add({ en: `To bed ${night.bed ?? "?"}, up ${night.wake ?? "?"}, as they said`, fr: `Coucher ${night.bed ?? "?"}, lever ${night.wake ?? "?"}`, de: `Ins Bett ${night.bed ?? "?"}, auf ${night.wake ?? "?"}`, it: `A letto ${night.bed ?? "?"}, sveglia ${night.wake ?? "?"}` })
  for (const [key] of ASKED) { const s = t[key]; if (s?.[0]) out.push(`${NAMES[key][lang]}${lang === "fr" ? " " : ""}: ${SAY.share(s)[lang]}`) }
  if (t.meals?.[0]) {
    const [n, count] = t.meals, d = SAY.days(n), b = t.breakfast ?? 0, at = t.dinner?.[0] ? clockFrom(t.dinner) : null
    add({
      en: `${one(count, "meal", "meals")} logged over ${d.en}, breakfast on ${b}${at ? `, dinner around ${at}` : ""}`, fr: `${count} repas notés sur ${d.fr}, dont ${b} petit${b > 1 ? "s" : ""} déjeuner${b > 1 ? "s" : ""}${at ? `, dîner vers ${at}` : ""}`,
      de: `${one(count, "Mahlzeit", "Mahlzeiten")} an ${d.de} notiert, Frühstück ${b}-mal${at ? `, Abendessen gegen ${at}` : ""}`, it: `${one(count, "pasto annotato", "pasti annotati")} su ${d.it}, colazione ${b}${at ? `, cena verso le ${at}` : ""}`,
    })
  }
  if (t.coffee?.[0]) {
    const [n, cups] = t.coffee, d = SAY.days(n), at = t.last_coffee?.[0] ? clockFrom(t.last_coffee) : null
    add({
      en: `${one(cups, "drink", "drinks")} with caffeine over ${d.en}${at ? `, the last around ${at}` : ""}`, fr: `${one(cups, "boisson", "boissons")} avec caféine sur ${d.fr}${at ? `, la dernière vers ${at}` : ""}`,
      de: `${one(cups, "Getränk", "Getränke")} mit Koffein an ${d.de}${at ? `, das letzte gegen ${at}` : ""}`, it: `${one(cups, "bevanda", "bevande")} con caffeina su ${d.it}${at ? `, l'ultima verso le ${at}` : ""}`,
    })
  }
  if (t.moved?.[0]) { const [n, min] = t.moved, d = SAY.days(n); add({ en: `Training on ${d.en}, ${min} min`, fr: `Entraînement sur ${d.fr}, ${min} min`, de: `Training an ${d.de}, ${min} Min.`, it: `Allenamento su ${d.it}, ${min} min` }) }
  if (t.actions?.[0]) { const [n, count] = t.actions, d = SAY.days(n); add({ en: `${one(count, "action", "actions")} done over ${d.en}`, fr: `${one(count, "action faite", "actions faites")} sur ${d.fr}`, de: `${one(count, "Aktion", "Aktionen")} an ${d.de} erledigt`, it: `${one(count, "azione fatta", "azioni fatte")} su ${d.it}` }) }
  if (t.supplements) { const d = SAY.days(t.supplements); add({ en: `Supplements ticked on ${d.en}`, fr: `Compléments cochés sur ${d.fr}`, de: `Ergänzungsmittel an ${d.de} abgehakt`, it: `Integratori spuntati su ${d.it}` }) }
  return out
}

/** What they see when they ask: the general one first, then this month, this week, today, and what is usual. `names` = the drinks as this phone calls them. */
export function knownParts(known: Knowledge, lang: Speech, names: Map<string, string>): Raw[] {
  const notes = known.notes()
  const parts: Raw[] = SCOPES.flatMap((scope) => {
    const from = known.periodOf(scope), facts = sentences(known.of(scope, from)?.facts ?? {}, lang), own = notes.filter((n) => n.scope === scope).map(({ id, kind, text, on }) => ({ id, kind, text, on }))
    return facts.length + own.length > 0 ? [{ scope, from, facts, notes: own }] : []
  })
  const usual = known.habits.flatMap((h) => { const text = habitText(h, lang, names); return text ? [{ id: `habit:${h.k}`, kind: "habit", text, on: h.last }] : [] })
  return usual.length > 0 ? [...parts, { scope: "habits", from: GENERAL, facts: [], notes: usual }] : parts
}

/** About 900 tokens at most, counted on the safe side: JSON takes some three characters each. */
export const PACKAGE_CHARS = 2_700
const NOTES_SHOWN = 14, HABITS_SHOWN = 12
/** The notes as they are numbered in the package. */
export const shownNotes = (known: Knowledge) => known.notes().slice(0, NOTES_SHOWN)
/** The one package of a conversation: `{general, month, week, today, habits}`, always in this order, what changes least first, so that it stays in the cache. */
export function knownPackage(known: Knowledge): string {
  const facts = (scope: Scope, from = known.periodOf(scope)) => sentences(known.of(scope, from)?.facts ?? {}, "en")
  let notes = shownNotes(known).map((n, i) => ({ scope: n.scope, note: `${i + 1}. ${n.kind}: ${n.text} (said on ${n.on})` })), habits = known.habits.slice(0, HABITS_SHOWN).flatMap((h) => habitText(h, "en", new Map()) ?? [])
  const counted = { general: facts("general"), month: facts("month"), week: facts("week") }, day = { yesterday: facts("day", addDays(known.periodOf("day"), -1)), today: facts("day") }
  const write = () => {
    const said = (scope: Scope) => notes.filter((n) => n.scope === scope).map((n) => n.note), part = (scope: "general" | "month" | "week") => ({ ...(counted[scope].length > 0 ? { counted: counted[scope] } : {}), ...(said(scope).length > 0 ? { said: said(scope) } : {}) })
    return JSON.stringify({ general: part("general"), month: part("month"), week: part("week"), today: { ...(day.yesterday.length > 0 ? { yesterday: day.yesterday } : {}), ...(day.today.length > 0 ? { so_far: day.today } : {}), ...(said("day").length > 0 ? { said: said("day") } : {}) }, habits })
  }
  // The oldest notes leave first, then the figures of the longest time, then the last habits.
  while (write().length > PACKAGE_CHARS && notes.length > 6) notes = notes.slice(0, -1)
  for (const scope of ["general", "month"] as const) if (write().length > PACKAGE_CHARS) counted[scope] = []
  while (write().length > PACKAGE_CHARS && habits.length > 4) habits = habits.slice(0, -1)
  return Object.values(counted).some((c) => c.length > 0) || notes.length + habits.length + day.today.length + day.yesterday.length > 0 ? write() : ""
}
