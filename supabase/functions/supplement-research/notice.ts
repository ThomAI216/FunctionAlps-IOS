// The email to the practice when a new product came into the bank. The product and its sources: never who looked for it, nor
// how many people did. It says what waits for a person's look.
import type { EmailResult, SendEmailInput } from "../_shared/email.ts"
import type { Found, Source } from "./answer.ts"

export type Mail = (input: SendEmailInput) => Promise<EmailResult>

const MOMENT_WORDS: Record<string, string> = {
  morning: "morning", noon: "midday", evening: "evening", bedtime: "bedtime", before_training: "before training", after_training: "after training",
}

export function notice(product: Found, sources: Source[], entityId: string | null): { subject: string; text: string } {
  const title = [product.brand, product.name].filter(Boolean).join(" · ")
  const amounts = product.facts.filter((f) => f.amount).length
  const why = product.moments_why ?? []
  const link = Deno.env.get("CLINICAL_URL")?.trim().replace(/\/+$/, "")
  const waits = [
    product.facts.length ? `the composition (${product.facts.length} ingredients, ${amounts} with an amount)` : "the composition: none was found",
    "how it is taken",
    why.length ? "the best moment" : "the best moment: no source gave one",
    product.images.length ? `the pictures (${product.images.length})` : "the pictures: none was found",
  ]
  const lines = [
    "A new supplement was found on the web and added to the bank as a draft.", "",
    `Product: ${product.name}`, `Brand: ${product.brand ?? "not found"}`, ...(product.maker && product.maker !== product.brand ? [`Maker: ${product.maker}`] : []),
    `Form: ${product.form ?? "not found"}`, `Ingredients: ${product.facts.length}`, "",
    "Waiting for your look:", ...waits.map((w) => `- ${w}`), "",
    ...(why.length ? ["Best moment, as proposed (members do not see it before you approve it):", ...why.map((m) => `- ${MOMENT_WORDS[m.moment]}: ${m.reason} ${m.source_url}`), ""] : []),
    "Sources:", ...sources.map((s) => `- ${s.title}: ${s.url}`),
    ...(link && /^https:\/\//.test(link) ? ["", `Open it: ${link}/substances${entityId ? `/${encodeURIComponent(entityId)}` : ""}`] : []),
  ]
  return { subject: `New supplement to check: ${title}`.slice(0, 160), text: lines.join("\n") }
}

/** Never throws, never waits long: a lookup does not depend on an email. */
export async function tell(product: Found, sources: Source[], entityId: string | null, mail: Mail, waitMs = 15_000): Promise<void> {
  const to = Deno.env.get("CLINICIAN_ALERT_TO")?.trim()
  if (!to) return console.warn("[supplement-research] CLINICIAN_ALERT_TO is not set: no email")
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    const sent = await Promise.race([
      mail({ sender: "system", to: to.split(","), ...notice(product, sources, entityId) }),
      new Promise<EmailResult>((resolve) => { timer = setTimeout(() => resolve({ status: "failed", error: "timeout" }), waitMs) }),
    ])
    if (sent.status !== "sent") console.error("[supplement-research] email", sent.status, sent.error ?? "")
  } catch (err) {
    console.error("[supplement-research] email failed:", err instanceof Error ? err.name : "error")
  } finally {
    clearTimeout(timer)
  }
}
