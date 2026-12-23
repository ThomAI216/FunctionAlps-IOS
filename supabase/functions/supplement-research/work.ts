// The part the member does not wait for: search, pictures, label, then the bank and the email. One clock for all of it, and
// whatever happens the lookup is closed. The worker itself ends at 400 seconds; this ends long before.
import { encodeBase64 } from "jsr:@std/encoding@1/base64"
import type { EmailResult, SendEmailInput } from "../_shared/email.ts"
import { type Found, type Kept, readAnswer, readComposition, type Source } from "./answer.ts"
import { askLabel, askProduct, nothingSpent, type Spent } from "./ask.ts"
import { tell } from "./notice.ts"
import { collect, type Picture } from "./pictures.ts"
import type { Asked } from "./query.ts"
import type { Resolve } from "./web.ts"

/** Everything before the bank is told. */
export const BUDGET_MS = 200_000
/** Kept back from the search for the pictures and the label. */
const AFTER_SEARCH_MS = 60_000
/** Kept back from the label to put the pictures away. */
const STORING_MS = 10_000
/** The API takes larger pictures, but they are scaled down there anyway. */
const LARGEST_TO_READ = 3_700_000

type Answer = PromiseLike<{ data: unknown; error: { message: string } | null }>
/** The service role's three functions and the bucket. */
export type Bank = {
  rpc(name: string, args: Record<string, unknown>): Answer
  store(path: string, bytes: Uint8Array, media: string): Promise<boolean>
}
export type WorkDeps = { bank: Bank; mail: (input: SendEmailInput) => Promise<EmailResult>; resolve: Resolve; fetch?: typeof fetch; budgetMs?: number }
type Outcome = { status: "done"; product: Found; sources: Source[] } | { status: "not_found" | "failed"; error: string }

const say = (what: string, err: unknown) => console.error(`[supplement-research] ${what}:`, err instanceof Error ? err.name : "error")

async function step(bank: Bank, id: string, status: "searching" | "reading"): Promise<void> {
  try {
    const { error } = await bank.rpc("supplement_lookup_step", { p_id: id, p_status: status })
    if (error) console.error("[supplement-research] step not written")
  } catch (err) {
    say("step not written", err)
  }
}

async function keep(id: string, pictures: Picture[], bank: Bank): Promise<Kept[]> {
  const kept: Kept[] = []
  const counts = { front: 0, label: 0 }
  for (const p of pictures) {
    const path = `supplements/${id}/${p.kind}-${++counts[p.kind]}.${p.media === "image/jpeg" ? "jpg" : p.media.slice(6)}`
    try {
      if (await bank.store(path, p.bytes, p.media)) kept.push({ kind: p.kind, storage_path: path, source_url: p.url })
      else console.error("[supplement-research] picture not stored")
    } catch (err) {
      say("picture not stored", err)
    }
  }
  return kept
}

/** `hold`: the product, as soon as there is one. It is kept even when the clock runs out over its pictures. */
async function find(id: string, asked: Asked, deps: WorkDeps, spent: Spent, signal: AbortSignal, deadline: number, hold: (found: Outcome) => void): Promise<Outcome> {
  await step(deps.bank, id, "searching")
  const answer = await askProduct(asked, { fetch: deps.fetch, signal, spent, deadline: deadline - Math.min(AFTER_SEARCH_MS, (deadline - Date.now()) / 2) })
  if (!answer.ok) return { status: "failed", error: answer.why }
  // An answer without one page behind it came from memory, or the web tools were down.
  if (answer.seen.size === 0) return { status: "failed", error: "web_silent" }
  const read = readAnswer(answer.value, answer.seen)
  if (!read) return { status: "not_found", error: "not_found" }
  const { product, sources } = read, outcome: Outcome = { status: "done", product, sources }
  hold(outcome)

  await step(deps.bank, id, "reading")
  try {
    const pictures = await collect(read.pages, read.pictures, product, { fetch: deps.fetch ?? fetch, resolve: deps.resolve, signal })
    const label = pictures.find((p) => p.kind === "label" && p.bytes.length <= LARGEST_TO_READ)
    if (product.facts.length === 0 && label) {
      const table = await askLabel({ media: label.media, base64: encodeBase64(label.bytes) }, { fetch: deps.fetch, signal, spent, deadline: deadline - STORING_MS })
      const seen = table.ok ? readComposition(table.value) : null
      if (seen?.facts.length) Object.assign(product, seen, { other_ingredients: seen.other_ingredients ?? product.other_ingredients })
    }
    product.images = await keep(id, pictures, deps.bank)
  } catch (err) {
    // The product is found: it goes to the bank without its pictures.
    say("pictures", err)
  }
  return outcome
}

type Stored = { entity_id?: string | null; is_new?: boolean }
/** "refused" = the database said no. "lost" = no answer: it may or may not be written. */
async function finish(bank: Bank, id: string, outcome: Outcome, spent: Spent): Promise<Stored | "refused" | "lost"> {
  const done = outcome.status === "done"
  try {
    const { data, error } = await bank.rpc("supplement_lookup_finish", {
      p_id: id, p_status: outcome.status, p_product: done ? outcome.product : null, p_sources: done ? outcome.sources : [], p_spent: spent, p_error: done ? null : outcome.error,
    })
    if (!error) return (data ?? {}) as Stored
    console.error("[supplement-research] finish refused")
    return "refused"
  } catch (err) {
    say("finish", err)
    return "lost"
  }
}

/** Never throws. */
export async function research(id: string, asked: Asked, deps: WorkDeps): Promise<void> {
  const budget = deps.budgetMs ?? BUDGET_MS, deadline = Date.now() + budget
  const spent = nothingSpent(), stop = new AbortController()
  let timer: ReturnType<typeof setTimeout> | undefined
  let outcome: Outcome = { status: "failed", error: "timeout" }
  try {
    outcome = await Promise.race([
      find(id, asked, deps, spent, stop.signal, deadline, (found) => { outcome = found }),
      new Promise<Outcome>((resolve) => { timer = setTimeout(() => resolve(outcome), budget) }),
    ])
  } catch (err) {
    say("research", err)
    outcome = { status: "failed", error: "broken" }
  } finally {
    clearTimeout(timer)
    stop.abort()
  }
  let stored = await finish(deps.bank, id, outcome, spent)
  if (stored === "lost") stored = await finish(deps.bank, id, outcome, spent)
  // The bank does not take this product: the lookup is still closed, so that nobody waits for it.
  if (stored === "refused" && outcome.status === "done") await finish(deps.bank, id, { status: "failed", error: "not_stored" }, spent)
  if (typeof stored === "object" && outcome.status === "done" && stored.is_new) await tell(outcome.product, outcome.sources, stored.entity_id ?? null, deps.mail)
}
