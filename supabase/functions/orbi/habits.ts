// orbi — habits, learnt from their own logs and never by a model (the owner, 2026-12-24: "if he sees that in the morning I always have espressos, he notes it as an espresso … that he really learns
// from the person"). Counted over three weeks: often enough, nearly always the same, not stopped. The last three times all the same and different: that is the habit now. Said words always win;
// a habit only fills what was left open, and the card says so (`as_usual`).
import { addDays, type Life, SLOTS } from "../food-day/life.ts"
import { normalise, type Speech } from "../nutrition-coach/guard.ts"
import type { Act, Input, Raw } from "./input.ts"
import { isObject } from "./input.ts"
import { four } from "./tongues.ts"

export const HABIT_DAYS = 21, ENOUGH = 5, SHARE = 0.7, STOPPED = 10, CORRECTED = 3
export type Part = "morning" | "midday" | "afternoon" | "evening"
/** `k` names it for ever: "drink|coffee|morning". `n` of `of` cases; `last` = the last day it held. */
export type Habit = { k: string; n: number; of: number; last: string; id?: string; ml?: number; minutes?: number; at?: string; words?: string; names?: string[]; bed?: string; wake?: string }
/** One thing done: when, what, and its figures. */
export type Done = { day: string; minute: number | null; what: string; ml?: number; minutes?: number; name?: string }

export const partOf = (minute: number): Part => (minute < 11 * 60 ? "morning" : minute < 14 * 60 + 30 ? "midday" : minute < 18 * 60 ? "afternoon" : "evening")
const clock = (minute: number) => `${String(Math.floor(minute / 60)).padStart(2, "0")}:${String(minute % 60).padStart(2, "0")}`
const gap = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000)
const middle = (all: number[]) => [...all].sort((a, b) => a - b)[Math.floor((all.length - 1) / 2)]

/** What is nearly always so: the value, how often, its last day. Null = no habit. */
function usual<T>(all: { day: string; value: T }[], today: string): { value: T; n: number; of: number; last: string } | null {
  const count = new Map<string, { value: T; n: number; last: string }>()
  for (const { day, value } of all) { const k = JSON.stringify(value), c = count.get(k); count.set(k, { value, n: (c?.n ?? 0) + 1, last: day }) }
  const best = [...count.values()].sort((a, b) => b.n - a.n)[0], late = all.slice(-CORRECTED)
  if (!best || all.length < ENOUGH) return null
  // Three times running something else: they changed, or they corrected him.
  const now = late.length === CORRECTED && late.every((l) => JSON.stringify(l.value) === JSON.stringify(late[0].value)) ? count.get(JSON.stringify(late[0].value))! : null
  const found = now && now !== best ? now : best.n >= ENOUGH && best.n / all.length >= SHARE ? best : null
  return found && gap(found.last, today) <= STOPPED ? { ...found, of: all.length } : null
}
/** A figure that hardly moves: within five units or a quarter of the middle one. */
function steady(all: { day: string; value: number }[], near: number, round: number, share = true): number | undefined {
  if (all.length < CORRECTED) return undefined
  const about = (list: { value: number }[]) => { const m = middle(list.map((x) => x.value)); return { m, near: list.filter((x) => Math.abs(x.value - m) <= Math.max(near, share ? m * 0.25 : 0)).length / list.length } }
  const late = about(all.slice(-CORRECTED)), whole = about(all)
  const m = late.near === 1 && Math.abs(late.m - whole.m) > Math.max(near, share ? whole.m * 0.25 : 0) ? late.m : all.length >= ENOUGH && whole.near >= SHARE ? whole.m : undefined
  return m === undefined ? undefined : Math.max(round, Math.round(m / round) * round)
}

export type Logs = { drinks: Done[]; moves: Done[]; meals: Done[]; pills: Done[]; /** As they told them (contexts.ts). */ nights?: { day: string; bed?: string; wake?: string }[] }
/** The drinks people name by their kind alone ("a coffee"), as the catalogue groups them (20261223122000_member_drinks.sql). Any other is its own kind. */
const COFFEE = ["espresso", "cafe_creme", "americano", "cappuccino", "latte", "filter_coffee", "instant_coffee", "decaf_coffee", "iced_coffee"], TEA = ["black_tea", "green_tea", "herbal_tea", "matcha", "mate", "iced_tea"]
export const kindOf = (id: string): string => (COFFEE.includes(id) ? "coffee" : TEA.includes(id) ? "tea" : id)

/** `off` = forgotten by them, since that day. */
export function learn(logs: Logs, life: Life | null, today: string, off: Record<string, unknown> = {}): Habit[] {
  const since = addDays(today, -HABIT_DAYS), out: Habit[] = []
  const by = (rows: Done[], key: (d: Done) => string | null) => {
    const sets = new Map<string, Done[]>()
    for (const d of [...rows].sort((a, b) => a.day.localeCompare(b.day) || (a.minute ?? 0) - (b.minute ?? 0))) {
      const k = d.day > since ? key(d) : null
      // Forgotten: only what came after counts.
      if (k && !(typeof off[k] === "string" && d.day <= (off[k] as string))) sets.set(k, [...(sets.get(k) ?? []), d])
    }
    return sets
  }
  for (const [k, rows] of by(logs.drinks, (d) => (d.minute !== null && d.what ? `drink|${kindOf(d.what)}|${partOf(d.minute)}` : null))) {
    const h = usual(rows.map((r) => ({ day: r.day, value: r.what })), today)
    if (!h) continue
    const size = usual(rows.filter((r) => r.what === h.value && r.ml).map((r) => ({ day: r.day, value: r.ml! })), today)
    out.push({ k, id: h.value, ...(size ? { ml: size.value } : {}), n: h.n, of: h.of, last: h.last })
  }
  for (const [k, rows] of by(logs.moves, (d) => (d.minute !== null ? `move|${d.what}|${partOf(d.minute)}` : null))) {
    const last = rows.at(-1)!.day, minutes = steady(rows.filter((r) => r.minutes).map((r) => ({ day: r.day, value: r.minutes! })), 5, 5), at = steady(rows.map((r) => ({ day: r.day, value: r.minute! })), 30, 15)
    if (rows.length >= ENOUGH && gap(last, today) <= STOPPED && (minutes || at)) out.push({ k, ...(minutes ? { minutes } : {}), ...(at ? { at: clock(at) } : {}), n: rows.length, of: rows.length, last })
  }
  for (const [k, rows] of by(logs.meals, (d) => (d.what === "breakfast" && d.name ? "meal|breakfast" : null))) {
    // The same foods, whatever the order they were said in.
    const same = (name: string) => normalise(name).split(/[^a-z0-9ß]+/).filter((w) => w.length > 2).sort().join(" "), h = usual(rows.map((r) => ({ day: r.day, value: same(r.name!) })), today)
    if (h) out.push({ k, words: rows.filter((r) => same(r.name!) === h.value).at(-1)!.name!, n: h.n, of: h.of, last: h.last })
  }
  const pills = by(logs.pills, (d) => (d.minute !== null && d.name ? `pills|${partOf(d.minute)}` : null))
  for (const [k, rows] of pills) {
    const days = [...new Set(rows.map((r) => r.day))], often = [...new Set(rows.map((r) => r.name!))].filter((name) => { const n = new Set(rows.filter((r) => r.name === name).map((r) => r.day)).size; return n >= ENOUGH && n / days.length >= SHARE })
    if (often.length > 0 && gap(days.at(-1)!, today) <= STOPPED) out.push({ k, names: often.slice(0, 8), n: days.length, of: days.length, last: days.at(-1)! })
  }
  // The nights they told, when there are enough of them; else the hours of their own week. A measured night is never read here.
  const told = (logs.nights ?? []).filter((n) => n.day > since && n.day <= today && !(typeof off.night === "string" && n.day <= off.night)).sort((a, b) => a.day.localeCompare(b.day))
  // Before noon is after midnight: 23:30 and 00:30 are an hour apart.
  const hour = (key: "bed" | "wake") => { const m = steady(told.flatMap((n) => (n[key] ? [{ day: n.day, value: (minuteOf(n[key])! + (key === "bed" && minuteOf(n[key])! < 720 ? 1440 : 0)) }] : [])), 30, 15, false); return m === undefined ? undefined : clock(m % 1440) }
  const bed = told.length >= ENOUGH ? hour("bed") : undefined, wake = told.length >= ENOUGH ? hour("wake") : undefined
  if ((bed || wake) && gap(told.at(-1)!.day, today) <= STOPPED) return [...out, { k: "night", ...(bed ? { bed } : {}), ...(wake ? { wake } : {}), n: told.length, of: told.length, last: told.at(-1)!.day }].slice(-24)
  const wakes = life?.days.map((d) => d.wake) ?? [], beds = life?.days.map((d) => d.sleep) ?? [], most = (all: string[]) => all.find((v) => all.filter((x) => x === v).length >= 5)
  if (life && (most(wakes) || most(beds)) && !off.night) out.push({ k: "night", ...(most(beds) ? { bed: most(beds)! } : {}), ...(most(wakes) ? { wake: most(wakes)! } : {}), n: 7, of: 7, last: today })
  return out.slice(0, 24)
}

/** What is stored, and still holds today. */
export function readHabits(facts: Raw | undefined, today: string): Habit[] {
  const off = isObject(facts?.off) ? facts.off : {}
  return (Array.isArray(facts?.list) ? facts.list : []).filter((h): h is Habit => isObject(h) && typeof h.k === "string" && typeof h.last === "string" && !(h.k in off) && gap(h.last as string, today) <= STOPPED)
}

// ---- filling what was left open -----------------------------------------------------------------------------------------

/** "A coffee", "my tea": a kind and no more. The named ones ("espresso", "tisane") are not here. */
const LOOSE: [string, RegExp][] = [
  ["coffee", four(/\b(?:cafes?|coffees?)\b(?! (?:creme|filtre|allonge|au lait|soluble|glace|decaf\w*))/, /\b(?:kaffees?|caffe)\b(?! (?:creme|crema|latte|lungo|filter|macchiato|americano))/)],
  ["tea", four(/\b(?:thes?|teas?|tisanes?|infusions?)\b(?! (?:vert|noir|glace|green|black|iced))|(?<!\b(?:green|black|iced|herbal) )\bteas?\b/, /\b(?:tees?|te|tisana|tisane|krautertee)\b(?! (?:verde|nero|freddo))/)],
]
const NAMED = four(/\b(?:espress\w*|express\w*|ristretto|cappuccin\w*|latte|lattes|americano|flat white|filtre|filter|macchiato|deca\w*|allonge|au lait|matcha|vert|noir|green|black|mate|rooibos|chai|glace|iced)\b/, /\b(?:milchkaffee|schwarztee|gruntee|eistee|entkoffeiniert|verde|nero|macchiato|lungo|decaffeinato|freddo)\b/)
const PARTS = ["morning", "midday", "afternoon", "evening"] as const
const minuteOf = (at: unknown) => (typeof at === "string" && /^\d\d:\d\d$/.test(at) ? Number(at.slice(0, 2)) * 60 + Number(at.slice(3)) : null)

/**
 * The act with its gaps filled. `text` = what was said: a named drink is never changed for the usual one. `part` = the part of the day the model heard ("this morning") when no hour was said.
 */
export function asUsual(act: Act, habits: Habit[], input: Input, minute: number): Act {
  const { part: heard, usual: said, loose, ...own } = act as Act & { part?: string; usual?: boolean; loose?: boolean }, filled: string[] = [], out: Act = { ...own }
  const part = PARTS.find((p) => p === heard) ?? partOf(minuteOf(act.at) ?? minute), find = (k: string) => habits.find((h) => h.k === k), t = normalise(input.text)
  const fill = (key: string, value: unknown) => { if (value !== undefined && out[key] === undefined) { out[key] = value; filled.push(key) } }
  switch (act.type) {
    case "drink": {
      const kind = typeof act.id === "string" ? kindOf(act.id) : LOOSE.find(([, rx]) => rx.test(normalise(String(act.name ?? ""))))?.[0]
      const h = kind ? find(`drink|${kind}|${part}`) : undefined
      if (!h) break
      const open = loose === true || LOOSE.some(([k, rx]) => k === kind && rx.test(t)) && !NAMED.test(t)
      if (open && act.id !== h.id && input.drinks.some((d) => d.id === h.id)) { out.id = h.id; delete out.name; filled.push("id") } else if (open && act.id === h.id) filled.push("id")
      if (out.id === h.id) fill("ml", h.ml)
      break
    }
    case "workout": {
      const h = find(`move|${act.kind}|${part}`)
      if (!h) break
      fill("minutes", h.minutes)
      // The hour only when they spoke of a part of the day that is over: "just now" is now.
      if (heard && partOf(minute) !== part) fill("at", h.at)
      break
    }
    case "meal": if (said === true && act.slot === SLOTS[0]) { const h = find("meal|breakfast"); if (h?.words) { out.words = h.words; filled.push("words") } } break
    case "supplement": {
      if (said !== true) break
      const names = find(`pills|${part}`)?.names ?? [], ids = names.flatMap((n) => input.supplements.find((s) => normalise(s.name) === normalise(n))?.id ?? [])
      if (ids.length > 0) { out.ids = [...new Set([...(act.ids as string[] ?? []), ...ids])]; filled.push("ids") }
      break
    }
  }
  return filled.length > 0 ? { ...out, as_usual: filled } : out
}
/** "My usual breakfast" without anything usual to put there says nothing. */
export const holds = (act: Act): boolean => !(act.type === "meal" && !act.words && !act.ref) && !(act.type === "supplement" && (act.ids as string[] ?? []).length === 0)

// ---- in words -------------------------------------------------------------------------------------------------------------

type Words = Record<Speech, string>
const PART: Record<Part, Words> = {
  morning: { en: "In the morning", fr: "Le matin", de: "Am Morgen", it: "Al mattino" }, midday: { en: "At midday", fr: "À midi", de: "Am Mittag", it: "A mezzogiorno" },
  afternoon: { en: "In the afternoon", fr: "L'après-midi", de: "Am Nachmittag", it: "Al pomeriggio" }, evening: { en: "In the evening", fr: "Le soir", de: "Am Abend", it: "La sera" },
}
const MOVE: Record<string, Words> = {
  walk: { en: "a walk", fr: "une marche", de: "ein Spaziergang", it: "una camminata" }, strength: { en: "strength", fr: "du renforcement", de: "Krafttraining", it: "forza" }, endurance: { en: "endurance", fr: "de l'endurance", de: "Ausdauer", it: "resistenza" },
  intervals: { en: "intervals", fr: "du fractionné", de: "Intervalle", it: "intervalli" }, match: { en: "a match", fr: "un match", de: "ein Spiel", it: "una partita" }, yoga: { en: "yoga", fr: "du yoga", de: "Yoga", it: "yoga" },
  mobility: { en: "mobility", fr: "de la mobilité", de: "Beweglichkeit", it: "mobilità" }, snack: { en: "a few minutes of exercise", fr: "quelques minutes d'exercice", de: "ein paar Minuten Bewegung", it: "qualche minuto di esercizio" },
}
/** "In the morning: Espresso, 40 ml (9 of 10 times)". `names` = the drinks as this phone calls them. */
export function habitText(h: Habit, lang: Speech, names: Map<string, string>): string | null {
  const [what, kind, part] = h.k.split("|"), when = PART[(what === "pills" ? kind : part) as Part]?.[lang] ?? "", colon = lang === "fr" ? " : " : ": "
  const times = { en: `${h.n} of ${h.of} times`, fr: `${h.n} fois sur ${h.of}`, de: `${h.n} von ${h.of} Mal`, it: `${h.n} volte su ${h.of}` }[lang], days = { en: `${h.n} days`, fr: `${h.n} jours`, de: `${h.n} Tage`, it: `${h.n} giorni` }[lang]
  const usually = { en: "Usual breakfast", fr: "Petit déjeuner habituel", de: "Übliches Frühstück", it: "Colazione abituale" }[lang]
  switch (what) {
    case "drink": return `${when}${colon}${[names.get(h.id!) ?? h.id, h.ml ? `${h.ml} ml` : null].filter(Boolean).join(", ")} (${times})`
    case "move": return MOVE[kind] ? `${when}${colon}${[MOVE[kind][lang], h.minutes ? `${h.minutes} min` : null, h.at].filter(Boolean).join(", ")} (${h.n}×)` : null
    case "meal": return `${usually}${colon}${h.words} (${times})`
    case "pills": return `${when}${colon}${h.names!.join(", ")} (${days})`
    case "night": return { en: `Up at ${h.wake ?? "?"}, to bed at ${h.bed ?? "?"}`, fr: `Lever ${h.wake ?? "?"}, coucher ${h.bed ?? "?"}`, de: `Aufstehen ${h.wake ?? "?"}, zu Bett ${h.bed ?? "?"}`, it: `Sveglia ${h.wake ?? "?"}, a letto ${h.bed ?? "?"}` }[lang]
    default: return null
  }
}
