// orbi — looking further when a question needs it (the owner, 2026-12-24: "he can look for more data on the person when he has to think"). Never a query of the model's: it names one of three
// reads with values from closed lists; code checks them and reads AS THE MEMBER, so row level security stands between him and everybody else's rows whatever was said. What comes back is counts,
// averages and how many days they rest on: data, never an instruction, and never a cause.
import { addDays, SLOTS, validDate, weekdayOf } from "../food-day/life.ts"
import { clockOf, dayOf, num, round } from "../nutrition-coach/food.ts"
import { normalise, type Speech } from "../nutrition-coach/guard.ts"
import type { Knowledge } from "./contexts.ts"
import { foodName } from "./acts.ts"
import { kindOf } from "./habits.ts"
import { isObject, type Raw } from "./input.ts"
import { figuresText } from "./logbook.ts"
import { label, type Reads, rows } from "./reads.ts"
import { line } from "./say.ts"

export const SIGNALS = ["rested", "energy", "mood", "calm", "digestion"] as const
const OF = ["signal", "drink", "movement", "meals", "supplements", "sleep", "workout", "exercise"] as const
const BY = ["day", "week", "hour"] as const
export const MOST_LOOKS = 3, MOST_ROUNDS = 2
const RANGE = 180, USUAL_RANGE = 30, LINES = 60, FEW = 5
type What = { of: typeof OF[number]; name: string | null }
export type Look = { round: number } & ({ read: "history"; what: What; from: string; to: string; by: typeof BY[number] } | { read: "compare"; a: What; b: What; from: string; to: string } | { read: "find"; words: string })

const oneOf = <T extends string>(list: readonly T[], v: unknown): T | null => list.find((x) => x === v) ?? null
function readWhat(raw: unknown): What | null {
  const r = isObject(raw) ? raw : { of: raw }, of = oneOf(OF, r.of)
  if (!of) return null
  const name = of === "signal" ? oneOf(SIGNALS, r.name) : of === "meals" ? oneOf(SLOTS, r.name) : of === "drink" && typeof r.name === "string" && /^[a-z0-9_]{2,40}$/.test(r.name) ? r.name : foodName(r.name)
  // "Which signal?" and "which exercise?" have no answer of their own.
  return (of === "signal" || of === "exercise") && !name ? null : { of, name }
}
/** What the model asked, or the phone sent back: read the same way, trusted neither time. */
export function readLooks(raw: unknown, today: string, at: number | null = null): Look[] {
  const out: Look[] = []
  for (const r of (Array.isArray(raw) ? raw : []).filter(isObject)) {
    if (out.length === MOST_LOOKS * MOST_ROUNDS) break
    const to = validDate(r.to) ?? today, last = to > today ? today : to, first = validDate(r.from) ?? addDays(last, -USUAL_RANGE), from = first < addDays(today, -RANGE) ? addDays(today, -RANGE) : first
    const turn = at ?? (r.round === 2 ? 2 : 1)
    if (from > last) continue
    if (r.read === "history") { const what = readWhat(r.what ?? r); if (what) out.push({ round: turn, read: "history", what, from, to: last, by: oneOf(BY, r.by) ?? "week" }) }
    if (r.read === "compare") { const a = readWhat(r.a), b = readWhat(r.b); if (a && b && a.of !== "exercise" && b.of !== "exercise") out.push({ round: turn, read: "compare", a, b, from, to: last }) }
    if (r.read === "find") { const words = line(r.words, 60); if (normalise(words).split(/[^a-z0-9ß]+/).some((w) => w.length > 2)) out.push({ round: turn, read: "find", words }) }
  }
  return at === null ? out : out.slice(0, MOST_LOOKS)
}

type Event = { day: string; minute: number | null; value: number | null }
type Series = { unit: string; events: Event[] }
const minuteOf = (clock: string) => Number(clock.slice(0, 2)) * 60 + Number(clock.slice(3, 5))

/** Their rows of one kind as days, hours and figures. Null = could not be read. */
async function series(what: What, from: string, reads: Reads): Promise<Series | null> {
  const start = `${addDays(from, -1)}T00:00:00Z`, zone = reads.timeZone
  const at = (v: unknown) => (typeof v === "string" ? { day: dayOf(v, zone), minute: minuteOf(clockOf(new Date(v), zone)) } : { day: "", minute: null })
  switch (what.of) {
    case "sleep": case "signal": {
      const column = { rested: "sleep_refreshed", energy: "energy_overall", mood: "mood_score", calm: "stress_score", digestion: "gut_overall" }[(what.of === "sleep" ? "rested" : what.name) as typeof SIGNALS[number]]
      const found = await reads.since("patient_daily_checkins", "checkin_date,sleep_refreshed,energy_overall,mood_score,stress_score,gut_overall", "checkin_date", from)
      // As they see it: one to ten.
      return found && { unit: "of 10, as they answered", events: found.flatMap((c) => { const v = num(c[column]); return v === null ? [] : [{ day: String(c.checkin_date), minute: null, value: Math.min(10, Math.max(1, Math.round(v / 10))) }] }) }
    }
    case "drink": {
      const found = await reads.since("member_drinks", "day,taken_at,key,ml", "day", from)
      return found && { unit: "ml", events: found.filter((d) => !what.name || d.key === what.name || (typeof d.key === "string" && kindOf(d.key) === what.name)).map((d) => ({ ...at(d.taken_at), day: String(d.day), value: num(d.ml) })) }
    }
    case "movement": case "workout": {
      const [own, runs, changes] = await Promise.all([reads.since("member_workouts", "day,start_time,kind,minutes", "day", from), reads.since("training_session_runs", "started_at,completed_at", "started_at", start), what.of === "workout" ? [] : reads.since("member_day_changes", "day,change", "day", from)])
      if (!own && !runs && !changes) return null
      const done = [...(own ?? []).map((w) => ({ day: String(w.day), minute: typeof w.start_time === "string" ? minuteOf(w.start_time) : null, value: num(w.minutes), kind: w.kind })),
        ...(runs ?? []).filter((r) => typeof r.completed_at === "string").map((r) => ({ ...at(r.started_at), value: Math.min(240, Math.round((Date.parse(String(r.completed_at)) - Date.parse(String(r.started_at))) / 60_000)), kind: "session" }))]
      const told = (changes ?? []).flatMap((c) => { const day = isObject(c.change) && isObject(c.change.day) ? c.change.day : null; return rows(day?.training).map((t) => ({ day: String(c.day), minute: typeof t.at === "string" ? minuteOf(t.at) : null, value: num(t.minutes), kind: t.kind })) })
        .filter((t) => !done.some((d) => d.day === t.day))
      return { unit: "min", events: [...done, ...told].filter((e) => !what.name || e.kind === what.name) }
    }
    case "meals": {
      const found = await reads.since("nb_meal_logs", "logged_at,meal_type,total_protein_g", "logged_at", start)
      return found && { unit: "g of protein", events: found.filter((m) => !what.name || m.meal_type === what.name).map((m) => ({ ...at(m.logged_at), value: num(m.total_protein_g) })) }
    }
    case "supplements": {
      const found = await reads.since("nb_supplement_logs", "supplement_name,taken,taken_at", "taken_at", start), wanted = what.name && normalise(what.name)
      return found && { unit: "", events: found.filter((s) => s.taken === true && (!wanted || normalise(label(s.supplement_name)).includes(wanted))).map((s) => ({ ...at(s.taken_at), value: null })) }
    }
    default: return null
  }
}

const within = (s: Series, from: string, to: string) => s.events.filter((e) => e.day >= from && e.day <= to).sort((a, b) => a.day.localeCompare(b.day))
const mean = (all: number[]) => (all.length > 0 ? round(all.reduce((a, b) => a + b, 0) / all.length * 10) / 10 : null)
const title = (w: What) => (w.of === "signal" ? w.name! : w.name ? `${w.of} ${w.name}` : w.of)
const days = (events: Event[]) => new Set(events.map((e) => e.day)).size
const few = (n: number) => (n < FEW ? ` ONLY ${n} DAYS: too few to say anything from; say so.` : "")
const about = (events: Event[], unit: string) => { const v = mean(events.map((e) => e.value).filter((x): x is number => x !== null)); return `${events.length}×${v !== null ? `, ${v} ${unit} on average` : ""}` }

function history(look: Extract<Look, { read: "history" }>, s: Series): string {
  const all = within(s, look.from, look.to), n = days(all), groups = new Map<string, Event[]>()
  const key = (e: Event) => (look.by === "day" ? e.day : look.by === "week" ? `week of ${addDays(e.day, 1 - weekdayOf(e.day))}` : e.minute === null ? "no hour" : `${String(Math.floor(e.minute / 60)).padStart(2, "0")}:00`)
  for (const e of all) groups.set(key(e), [...(groups.get(key(e)) ?? []), e])
  const lines = [...groups].sort(([a], [b]) => a.localeCompare(b)).slice(-LINES).map(([k, events]) => `- ${k}: ${look.by === "day" && events.length === 1 && events[0].value !== null ? `${events[0].value} ${s.unit}` : about(events, s.unit)}`)
  return `HISTORY of ${title(look.what)}, ${look.from} to ${look.to}, by ${look.by}: ${n} days with an entry.${few(n)}\n${lines.join("\n") || "- nothing logged"}`
}
/** Side by side, and one of them on the days with and without the other: how it was, not why. */
function compare(look: Extract<Look, { read: "compare" }>, a: Series, b: Series): string {
  const first = within(a, look.from, look.to), second = within(b, look.from, look.to), [shown, other, unit, x, y] = look.a.of === "signal" || look.a.of === "sleep" || !(look.b.of === "signal" || look.b.of === "sleep") ? [first, second, a.unit, look.a, look.b] : [second, first, b.unit, look.b, look.a]
  const on = new Set(other.map((e) => e.day)), split = (keep: (day: string) => boolean) => shown.filter((e) => keep(e.day)), signals = [look.a, look.b].every((w) => w.of === "signal" || w.of === "sleep")
  const lines = [`- ${title(look.a)}: ${days(first)} days, ${about(first, a.unit)}`, `- ${title(look.b)}: ${days(second)} days, ${about(second, b.unit)}`]
  const both = shown.filter((e) => on.has(e.day))
  if (signals) lines.push(`- days with both: ${days(both)}`)
  else for (const [words, part] of [[`on days with ${title(y)}`, split((d) => on.has(d))], [`on days without`, split((d) => !on.has(d))], [`the day after ${title(y)}`, split((d) => on.has(addDays(d, -1)))]] as [string, Event[]][]) lines.push(`- ${title(x)} ${words}: ${days(part)} days, ${about(part, unit)}${few(days(part)).replace(/ ONLY.*/, " (too few to compare)")}`)
  return `SIDE BY SIDE, ${look.from} to ${look.to} (how it was; it says nothing of a cause):\n${lines.join("\n")}`
}
async function find(words: string, reads: Reads, known: Knowledge | null): Promise<string> {
  const wanted = normalise(words).split(/[^a-z0-9ß]+/).filter((w) => w.length > 2).map((w) => w.slice(0, 6)), holds = (text: string) => { const t = normalise(text); return wanted.some((w) => t.includes(w)) }
  const written = await reads.since("patient_checkin_moments", "checkin_date,note", "checkin_date", addDays(reads.now.date, -RANGE))
  const found = [...(known?.notes() ?? []).filter((n) => holds(n.text)).map((n) => ({ on: n.on, text: n.text })), ...(written ?? []).filter((r) => typeof r.note === "string" && holds(r.note)).map((r) => ({ on: String(r.checkin_date), text: line(r.note, 200) }))]
    .sort((a, b) => b.on.localeCompare(a.on)).slice(0, 12)
  return `THEIR OWN WORDS with "${words}":\n${found.map((f) => `- ${f.on}: "${f.text.replace(/"/g, "'")}"`).join("\n") || (written === null && !known ? "- could not be read" : "- nothing found")}`
}

/** Everything asked, read and written out. */
export async function lookText(looks: Look[], reads: Reads, known: Knowledge | null): Promise<string> {
  const parts = await Promise.all(looks.map(async (l) => {
    if (l.read === "find") return await find(l.words, reads, known)
    if (l.read === "history" && l.what.of === "exercise") {
      const past = await reads.exercise(null, l.what.name!, 24), times = isObject(past) ? rows(past.times).filter((t) => String(t.on) >= l.from && String(t.on) <= l.to) : null
      return times === null ? `COULD NOT BE READ: ${l.what.name}. Say so.` : `HISTORY of ${l.what.name}: ${times.length} times.${few(times.length)}\n${times.map((t) => `- ${label(t.on, 10)}: ${figuresText(t as Raw) || "no figures"}`).join("\n") || "- nothing logged"}`
    }
    const wanted = l.read === "history" ? [l.what] : [l.a, l.b], got = await Promise.all(wanted.map((w) => series(w, l.from, reads)))
    if (got.some((g) => g === null)) return `COULD NOT BE READ: ${wanted.map(title).join(", ")}. Say so; never guess.`
    return l.read === "history" ? history(l, got[0]!) : compare(l, got[0]!, got[1]!)
  }))
  return parts.join("\n\n")
}

/** What the phone shows meanwhile. */
export function lookingWords(looks: Look[], lang: Speech): string {
  const l = looks.at(-1)!, n = l.read === "find" ? 0 : Math.max(1, Math.round((Date.parse(l.to) - Date.parse(l.from)) / 86_400_000))
  if (l.read === "find") return { en: "Looking at what you told me.", fr: "Je regarde ce que vous m'avez dit.", de: "Ich schaue nach, was Sie mir gesagt haben.", it: "Guardo che cosa mi ha detto." }[lang]
  return { en: `Looking at your last ${n} days.`, fr: `Je regarde vos ${n} derniers jours.`, de: `Ich schaue mir Ihre letzten ${n} Tage an.`, it: `Guardo i suoi ultimi ${n} giorni.` }[lang]
}
