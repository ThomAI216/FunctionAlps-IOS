// From the request to its 202: what is asked, the gates, one lookup per product, and the work handed on to run behind it.
import { passGates } from "../food-day/ai.ts"
import type { Result } from "../food-day/day.ts"
import { type Db, must } from "../food-day/member.ts"
import { researchOpen } from "../supplement-identify/open.ts"
import { type Asked, keyOf, readAsked } from "./query.ts"
import type { Bank } from "./work.ts"

const refuse = (status: number, error: string): Result => ({ status, body: { error } })
const STATUSES = ["queued", "searching", "reading", "done", "not_found", "failed"]

/** Searches for everyone together in one day: SUPPLEMENT_RESEARCH_DAILY_MAX, 0 stops it, anything unreadable is 40. */
export function dailyMax(): number {
  const given = Deno.env.get("SUPPLEMENT_RESEARCH_DAILY_MAX")?.trim() ?? ""
  return /^\d{1,4}$/.test(given) ? Number(given) : 40
}

/** `later` keeps the worker alive for `work` after the answer has gone out. */
export type Hands = { bank: () => Bank; later: (work: Promise<void>) => void; work: (id: string, asked: Asked, bank: Bank) => Promise<void> }

export async function runResearch(body: unknown, db: Db, hands: Hands): Promise<Result> {
  // Off means off: nothing is read, counted or started.
  if (!researchOpen()) return refuse(503, "unavailable")
  const asked = readAsked(body)
  if (!asked) return refuse(400, "bad_request")
  const gate = await passGates(db, "supplement_web", asked.locale, () => null, researchOpen)
  if (gate.refusal) return gate.refusal

  const bank = hands.bank()
  const started = await must(bank.rpc("supplement_lookup_start", {
    p_key: keyOf(asked), p_query: asked.name ?? null, p_brand: asked.brand ?? null, p_barcode: asked.barcode ?? null, p_locale: asked.locale, p_max: dailyMax(),
  })) as { id?: unknown; status?: unknown; created?: unknown } | null
  if (started?.status === "daily_limit") return refuse(429, "daily_limit")
  if (typeof started?.id !== "string" || !STATUSES.includes(String(started.status))) throw new Error("supplement_lookup_start: unknown shape")
  if (started.created === true) hands.later(hands.work(started.id, asked, bank))
  return { status: 202, body: { id: started.id, status: started.status } }
}
