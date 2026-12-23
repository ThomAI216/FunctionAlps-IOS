// Labels and the outside world for the supplement tests. The shapes of NIH DSLD and Open Food Facts follow their
// documentation: nothing here was fetched. Nobody's real data.
import { fakeDb, type World, world } from "../../food-day/tests/fixtures.ts"
import type { Db } from "../../food-day/member.ts"

export const LABEL_EN = [
  "PURE", "Magnesium Bisglycinate", "Dietary Supplement", "120 Capsules", "Supplement Facts", "Serving Size 2 Capsules", "Servings Per Container 60", "Amount Per Serving % Daily Value",
  "Magnesium (as magnesium bisglycinate) 200 mg 48%", "Vitamin D3 (cholecalciferol) 25 mcg (1,000 IU) 125%", "Vitamin B6 2 mg", "Other ingredients: hypromellose, rice flour,", "magnesium stearate.",
  "Suggested use: take 2 capsules daily with food", "or as directed by your doctor.", "Warning: keep out of reach of children",
]

type Reply = unknown | ((url: URL, init?: RequestInit) => unknown)
export const HANG = Symbol("hang")
/** The network: one answer per host. A host nobody expected fails the test. A number is an HTTP status. */
export function net(hosts: Record<string, Reply>) {
  const sent: { url: URL; init?: RequestInit }[] = []
  const send = (input: string | URL | Request, init?: RequestInit): Promise<Response> => {
    const url = new URL(String(input))
    sent.push({ url, init })
    if (!(url.host in hosts)) throw new Error(`unexpected host ${url.host}`)
    const given = hosts[url.host]
    const reply = typeof given === "function" ? given(url, init) : given
    if (reply === HANG) return new Promise((_, no) => init!.signal!.addEventListener("abort", () => no(init!.signal!.reason)))
    return Promise.resolve(typeof reply === "number" ? new Response("secret words", { status: reply }) : new Response(JSON.stringify(reply)))
  }
  return { fetch: send as typeof fetch, sent, to: (host: string) => sent.filter((s) => s.url.host === host) }
}
export const NIH = "api.ods.od.nih.gov", OFF = "world.openfoodfacts.org", AI = "api.infomaniak.com"
export const model = (value: unknown) => ({ choices: [{ message: { content: typeof value === "string" ? value : JSON.stringify(value) } }] })

export const DSLD_LABEL = {
  id: 178310, fullName: "Magnesium Bisglycinate", brandName: "Pure", upcSku: "0 33674 15615 1", servingSizes: [{ order: 1, minQuantity: 2, maxQuantity: 2, unit: "Capsule(s)" }],
  ingredientRows: [
    { name: "Calories", quantity: [{ servingSizeQuantity: 2, operator: "=", quantity: 5, unit: "Calorie(s)" }] },
    { name: "Magnesium", forms: [{ name: "Magnesium Bisglycinate" }], quantity: [{ servingSizeQuantity: 2, operator: "=", quantity: 240, unit: "mg" }], nestedRows: [] },
    { name: "Folate", quantity: [{ servingSizeQuantity: 2, operator: "=", quantity: 680, unit: "mcg DFE" }], nestedRows: [{ name: "Folic Acid", quantity: [{ servingSizeQuantity: 2, operator: "=", quantity: 400, unit: "mcg" }] }] },
    { name: "Boron", quantity: [{ servingSizeQuantity: 2, operator: "<", quantity: 1, unit: "mg" }] },
  ],
  otheringredients: { text: "Hypromellose, <b>Rice</b> Flour" }, statements: [{ type: "Suggested Use", notes: "Take 2 capsules daily" }],
}
export const nih = (label: Record<string, unknown> = DSLD_LABEL) => (url: URL) =>
  url.pathname.endsWith("/label/999") ? { ...label, id: 999, fullName: "Zinc Picolinate", upcSku: "1 11111 11111 1" } : url.pathname.includes("/label/") ? label : { hits: [{ _id: "999", _source: { fullName: "Zinc Picolinate", brandName: "Other", entryDate: "2024-01-01" } }, { _id: "178310", _source: { fullName: label.fullName, brandName: label.brandName, entryDate: "2019-01-07" } }] }

export type More = { plans?: unknown; catalogue?: unknown; world?: Partial<World> }
/** The member's database: the food fixtures, and the two functions this one calls besides. `catalogue` can answer by what is asked. */
export function memberDb(more: More = {}): { db: Db; log: string[]; asked: unknown[] } {
  const { db, log } = fakeDb(world(more.world)), asked: unknown[] = []
  const extra: Record<string, unknown> = { member_supplements: more.plans ?? [], member_supplement_catalogue: more.catalogue ?? [] }
  return {
    log, asked,
    db: {
      from: db.from,
      rpc(name, args) {
        if (!(name in extra)) return db.rpc(name, args)
        log.push(name)
        if (name === "member_supplement_catalogue") asked.push(args)
        const given = extra[name], data = typeof given === "function" ? given(String(args?.p_query)) : given
        return Promise.resolve(data instanceof Error ? { data: null, error: { message: "secret words" } } : { data, error: null })
      },
    } as Db,
  }
}
