// orbi — what the phone sends, read and bounded, and the closed lists both sides know. Contract: docs/orbi.md.
import { type Menu, validMenu } from "../checkin-extract/extract.ts"
import { lang } from "../food-day/ai.ts"
import { line } from "./say.ts"
import type { Picked } from "./shopping.ts"
import { type Speech, speechOf } from "./tongues.ts"

export const LIMITS = { textChars: 2000, bodyChars: 80_000, liveChars: 40_000, photoBodyChars: 8_700_000, acts: 12, recent: 20, cards: 30, turns: 8, turnChars: 600, list: 120, picks: 4, words: 400, message: 900, say: 220, answer: 520, why: 150, foods: 30, seen: 60, plays: 60 }

export const WORKOUTS = ["strength", "endurance", "intervals", "match", "yoga", "mobility", "walk", "snack"] as const
export const MOMENTS = ["breath", "mindful", "journal"] as const
export const PAGES = ["home", "day", "trends", "food", "library", "profile", "messages", "supplements", "workouts", "careplan", "documents", "settings", "health", "actions", "groceries", "pantry", "recipes"] as const
/** Where an ache can be said to be. The app then runs its own fixed script: no model reads the answers. */
export const AREAS = ["neck", "shoulder", "upper_back", "lower_back", "hip", "knee", "ankle", "wrist_hand", "elbow", "other"] as const
/** The small things Orbi may suggest. The words of each one are the app's, approved in advance (docs/orbi.md). */
export const TIPS = ["water", "water_between_drinks", "eat_before_going_out", "walk_after_meal", "walk_next_day", "protein_breakfast", "vegetables_next_day", "light_dinner", "early_night", "daylight", "easy_day", "breathe", "break_from_sitting", "last_coffee_earlier"] as const
export const PHOTOS = ["meal", "menu", "supplement", "fridge", "recipe"] as const
export type Photo = typeof PHOTOS[number]
export const SCOPES = ["today", "usual"] as const
/** The days that leave the usual week, as the app stores them (`DayChange`). `custom` is the dial's, never Orbi's. */
export const CHANGES = ["slept_badly", "late_meeting", "eating_out", "no_time", "travelling", "guests"] as const
export const PLACES = ["fridge", "freezer", "cupboard"] as const
/** Shopping: propose a list, say yes to it by words, and what one does with the list that is there. */
export const SHOPPING = ["make", "yes", "read", "tick", "untick", "remove", "bought"] as const

/** A card made while they talked, as the phone holds it. */
export type Card = { ref: string; act: Act; touched: boolean; /** While they still talk (live.ts). */ live?: boolean }
export type Named = { id: string; name: string }
export type Recent = { ref: string; type: string; about: string }
export type Act = { type: string; ref?: string } & Record<string, unknown>
export type Raw = Record<string, unknown>
/** What can start inside the conversation. */
export const PLAYS = ["breath", "nsdr", "video", "workout", "article", "recipe"] as const
export type Play = { id: string; name: string; kind: "breath" | "nsdr" | "video"; minutes: number | null }
export type Choice = { key: string; label: string }
/** One question, with answers to tap. */
export type Ask = { text: string; choices: Choice[]; step: number; of: number; /** The card it belongs to, or the place of a new one in `acts`. */ for_ref?: string; for_act?: number }
export type Input = {
  /** `locale` = the app's, for what comes out of the database; `lang` = the language they speak now, for his words. */
  text: string; locale: "en" | "fr"; lang: Speech; timeZone: unknown; page: string; menu: Menu | null; history: { role: "member" | "orbi"; text: string }[]
  drinks: Named[]; actions: Named[]; supplements: Named[]; workouts: Named[]; exercises: Named[]; articles: Named[]; bank: Named[]; recent: Recent[]
  /** A JPEG in base64, as it came: photo.ts checks it. `photoOf` "menu" = the member said so, and it is read. */
  image: unknown; photoOf: Photo | null
  /** The foods `kitchen-photo` read for the member on their phone: they count as being at home. Our food's id when it knows it. */
  seen: Named[]
  /** `acts_version` 2: this phone knows the acts of 2026-12-23 (kitchen, answer…). A build before them gets what it knows. */
  newer: boolean
  /** 3: it knows a question with answers to tap and the act `play`. */
  talks: boolean
  /** 4: workouts with exercises, what he knows, recaps. */
  knows: boolean
  /** The workout card that waits for a yes, as the phone holds it, and the cards a recap has shown already. */
  workout: { ref: string; draft: Raw } | null
  recapped: string[]
  /** The triggers he asked about in the last day: not again (triggers.ts). */
  asked: string[]
  plays: Play[]
  /** The exploration under way, as the phone keeps it (explore.ts). */
  thread: { topic: string; step: number; asking: boolean; said: string[]; shown: string[]; key: string | null } | null
  /** Their sentences of the last 24 hours, for what they do not like. */
  daySaid: string[]
  /** The shopping list proposed and not yet on the groceries, as the phone holds it. Read again here like everything it sends. */
  proposal: { ref: string; ask: Raw; picks: Picked[] } | null
  /** They changed that list by touch: it is only worked out again, no model is asked. */
  recount: boolean
  /** While they talk ("live") and when they have finished ("end"), docs/orbi.md; null = as always. `talk` = the paragraph, `part` = which breath of it. */
  mode: "live" | "end" | "coach" | null; talk: string; part: number; cards: Card[]
  /** 5: it shows `looking` and sends the question again; what it sends back of it (look.ts reads it again). */
  waits: boolean; look: unknown
  /** 6: it writes down the hours of a night (night.ts). */
  nights: boolean
  /** The page "What Orbi knows" asks for it: no words, no model. */
  known: boolean
  /** `mode: "coach"`: what he asked lately and how often he may (coach.ts reads it). */
  coach: Raw
}

export const isObject = (v: unknown): v is Raw => typeof v === "object" && v !== null && !Array.isArray(v)
const named = (v: unknown): Named[] =>
  (Array.isArray(v) ? v : []).filter(isObject).map((r) => ({ id: line(r.id, 60), name: line(r.name, 80) })).filter((r) => r.id && r.name).slice(0, LIMITS.list)

const texts = (v: unknown, most: number, chars: number) => (Array.isArray(v) ? v : []).map((t) => line(t, chars)).filter(Boolean).slice(-most)
const count = (v: unknown, most: number): number | null => (typeof v === "number" && v >= 1 ? Math.min(most, Math.round(v)) : null)

export function validInput(raw: unknown): Input | null {
  if (!isObject(raw) || (raw.text != null && typeof raw.text !== "string")) return null
  const said = typeof raw.text === "string" ? raw.text : "", photo = raw.image != null
  if (said.length > LIMITS.textChars) return null
  // A food may have no id of ours.
  const seen = (Array.isArray(raw.kitchen_seen) ? raw.kitchen_seen : []).filter(isObject).map((r) => ({ id: line(r.food_item_id, 60), name: line(r.name, 80) })).filter((f) => f.name).slice(0, LIMITS.seen)
  const text = said.replace(/"{3,}/g, '"').trim()
  // A photo speaks for itself.
  if (text.length < 2 && !photo && raw.recount !== true && raw.known !== true && raw.mode !== "coach") return null
  const version = typeof raw.acts_version === "number" ? Math.min(7, raw.acts_version) : 1
  const locale = lang(raw.locale), before = (Array.isArray(raw.history) ? raw.history : []).filter(isObject).filter((t) => t.role !== "orbi").slice(-LIMITS.turns).map((t) => line(t.text, LIMITS.turnChars))
  const menu = raw.menu == null ? null : validMenu(raw.menu)
  if (raw.menu != null && !menu) return null
  const open = isObject(raw.proposal) ? raw.proposal : null, ref = line(open?.ref, 40)
  const picks = (Array.isArray(open?.picks) ? open.picks : []).filter(isObject).map((p) => ({ id: line(p.id, 60), date: line(p.date, 10), slot: line(p.slot, 12) })).filter((p) => p.id).slice(0, 40)
  return {
    text: text.length < 2 ? "" : text, locale, lang: speechOf(text, raw.heard, before, locale), timeZone: raw.time_zone, page: line(raw.page, 40), menu,
    history: (Array.isArray(raw.history) ? raw.history : []).filter(isObject).slice(-LIMITS.turns)
      .map((t) => ({ role: t.role === "orbi" ? "orbi" as const : "member" as const, text: line(t.text, LIMITS.turnChars) })).filter((t) => t.text),
    drinks: named(raw.drinks), actions: named(raw.actions), supplements: named(raw.supplements),
    workouts: named(raw.workouts), exercises: named(raw.exercises), articles: named(raw.articles), bank: named(raw.bank),
    recent: (Array.isArray(raw.recent) ? raw.recent : []).filter(isObject).map((r) => ({ ref: line(r.ref, 40), type: line(r.type, 20), about: line(r.about, 120) }))
      .filter((r) => r.ref && r.type).slice(-LIMITS.recent),
    image: raw.image ?? null, photoOf: (PHOTOS as readonly unknown[]).includes(raw.photo_of) ? raw.photo_of as Photo : null, newer: version >= 2, talks: version >= 3, knows: version >= 4, seen,
    workout: isObject(raw.workout) && line(raw.workout.ref, 40) && isObject(raw.workout.draft) ? { ref: line(raw.workout.ref, 40), draft: raw.workout.draft } : null, recapped: texts(raw.recapped, 40, 40), asked: texts(raw.asked, 12, 24),
    plays: (Array.isArray(raw.play) ? raw.play : []).filter(isObject).map((p) => ({ id: line(p.id, 60), name: line(p.name, 80), kind: ["breath", "nsdr", "video"].includes(String(p.kind)) ? p.kind as Play["kind"] : null, minutes: count(p.minutes, 600) }))
      .filter((p): p is Play => p.id !== "" && p.name !== "" && p.kind !== null).slice(0, LIMITS.plays),
    thread: isObject(raw.thread) && raw.thread.topic ? {
      topic: line(raw.thread.topic, 60), step: count(raw.thread.step, 3) ?? 0, asking: raw.thread.asking === true, said: texts(raw.thread.said, 8, 300), shown: texts(raw.thread.shown, 20, 60), key: line(raw.thread.key, 24) || null,
    } : null,
    daySaid: texts(raw.day_said, 20, 160),
    proposal: open && ref && isObject(open.ask) ? { ref, ask: open.ask, picks } : null, recount: raw.recount === true, waits: version >= 5, nights: version >= 6, look: raw.look ?? null,
    mode: raw.mode === "live" || raw.mode === "end" || raw.mode === "coach" ? raw.mode : null, talk: line(raw.talk, 60), part: count(raw.part, 999) ?? 1,
    cards: (Array.isArray(raw.cards_so_far) ? raw.cards_so_far : []).filter(isObject).filter((c) => isObject(c.act) && typeof c.act.type === "string" && line(c.ref, 40)).slice(0, LIMITS.cards)
      .map((c) => ({ ref: line(c.ref, 40), act: { ...(c.act as Act), ref: line(c.ref, 40) }, touched: c.touched === true })), known: raw.known === true, coach: raw,
  }
}
