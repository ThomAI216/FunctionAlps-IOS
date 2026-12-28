// The day's count of the four doors that had none (analyze-meal, preprocess-meal, checkin-extract, transcribe-audio): asked once per request, after every other
// check and right before the paid call. The numbers stand in the SQL function member_ai_take, not here.
//
// BEFORE supabase/migrations/20261228100000_meal_words_limits.sql is applied, member_ai_take does not know these four features and refuses their
// NAME (SQLSTATE 22023): that is "not counted yet", the request goes on, and only the login and the size limits protect the key. Once it is
// applied nothing here changes: false stops the request (429), and any other failure stops it too (503, the caller's door).
import type { Result } from "../food-day/day.ts"

export type Counted = "meal" | "meal_words" | "checkin_words" | "voice"
type Rpc = { rpc(name: string, args: { p_feature: Counted }): PromiseLike<{ data: unknown; error: { code?: string } | null }> }

/** Null = go on. `db` must be the member's own session: the count is theirs. */
export async function takeOne(db: unknown, feature: Counted): Promise<Result | null> {
  const { data, error } = await (db as Rpc).rpc("member_ai_take", { p_feature: feature })
  if (!error) return data === true ? null : { status: 429, body: { error: "daily_limit" } }
  if (error.code === "22023") {
    console.warn(`[ai-count] ${feature} is not counted yet: migration 20261228100000_meal_words_limits.sql is not applied`)
    return null
  }
  // Signed in, but no member (_food_member).
  if (error.code === "42501") return { status: 403, body: { error: "no_member" } }
  throw new Error(`member_ai_take failed (${error.code ?? "no code"})`)
}
