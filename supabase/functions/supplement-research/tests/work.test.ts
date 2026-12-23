// The work behind the 202, whole: the calls to the API and every way they can end, the pictures, the bank, the email.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { withEnv } from "../../food-day/tests/fixtures.ts"
import { answer, ASKED, bank, HANG, html, image, jpeg, message, ON, PAGE, PRODUCT, run as play, SEEN, SHOP_PAGE, usage } from "./fixtures.ts"

type Run = Awaited<ReturnType<typeof play>>
async function run(...args: Parameters<typeof play>): Promise<Run> {
  let r: Run
  await withEnv(ON, async () => { r = await play(...args) })
  return r!
}
const FRONT = "https://www.burgerstein.ch/img/front.jpg?w=1200&h=1", BACK = "https://cdn.example.com/nahrwerte.jpg"
const SITE = { [PAGE]: () => html(SHOP_PAGE), [FRONT]: () => image(), [BACK]: () => image(jpeg(5_000)) }

Deno.test("found: searched, pictured, stored, told", async () => {
  const r = await run([answer(PRODUCT)], SITE)
  assertEquals(r.bank.calls.map((c) => [c.name, c.args.p_status]), [["supplement_lookup_step", "searching"], ["supplement_lookup_step", "reading"], ["supplement_lookup_finish", "done"]])
  assertEquals([r.end.p_id, r.end.p_error, r.product.name, r.product.best_moments], ["L1", null, "Magnesiumvital", ["evening"]])
  assertEquals(r.bank.stored, [{ path: "supplements/L1/front-1.jpg", size: 4_000, media: "image/jpeg" }, { path: "supplements/L1/label-1.jpg", size: 5_000, media: "image/jpeg" }])
  assertEquals(r.product.images, [{ kind: "front", storage_path: "supplements/L1/front-1.jpg", source_url: FRONT }, { kind: "label", storage_path: "supplements/L1/label-1.jpg", source_url: BACK }])
  assertEquals(r.spent, { calls: 1, searches: 1, fetches: 1, input_tokens: 100, output_tokens: 10, cache_read_tokens: 5, cache_write_tokens: 7 })
  assertEquals([r.mails.length, r.logged], [1, ""])
})

Deno.test("the request: the product and the language, the tools with their limits, the effort, the fallback", async () => {
  const r = await run([answer(PRODUCT)], {}, { asked: { ...ASKED, barcode: "7610000000011" } })
  const [sent] = r.asked
  assertEquals(sent.messages, [{ role: "user", content: `Look up this product.\n{"name":"Magnesiumvital","brand":"Burgerstein","barcode":"7610000000011","language":"fr"}` }])
  assertEquals(sent.tools, [
    { type: "web_search_20260318", name: "web_search", max_uses: 5, user_location: { type: "approximate", country: "CH", timezone: "Europe/Zurich" } },
    { type: "web_fetch_20260318", name: "web_fetch", max_uses: 4, max_content_tokens: 15_000 },
  ])
  // deno-lint-ignore no-explicit-any
  const config = sent.output_config as any
  assertEquals([sent.model, config.effort, config.format.type, sent.fallbacks, "betas" in sent, "thinking" in sent, "tool_choice" in sent], ["claude-opus-5-6", "medium", "json_schema", "default", false, false, false])
  assertEquals([r.headers[0].get("anthropic-beta"), r.headers[0].get("authorization")], ["server-side-fallback-2026-07-01", "Bearer ak"])
  await withEnv({ ...ON, SUPPLEMENT_RESEARCH_MODEL: "another" }, async () => assertEquals((await play([answer(PRODUCT)])).asked[0].model, "another"))
})

Deno.test("a paused search is sent back unchanged, in its container, and not for ever", async () => {
  const content = [{ type: "thinking", thinking: "", signature: "s" }, SEEN, { type: "server_tool_use", id: "s2", name: "web_search", input: { query: "x" } }]
  const paused = message(content, "pause_turn", { container: { id: "c1", expires_at: "x" } })
  const r = await run([paused, message([{ type: "text", text: JSON.stringify(PRODUCT) }])])
  assertEquals([r.end.p_status, r.asked.length, "container" in r.asked[0], r.asked[1].container], ["done", 2, false, "c1"])
  assertEquals((r.asked[1].messages as unknown[]).slice(1), [{ role: "assistant", content }])
  assertEquals([r.asked[1].tools, r.asked[1].system], [r.asked[0].tools, r.asked[0].system])
  assertEquals([r.spent.calls, r.spent.searches, r.spent.input_tokens], [2, 2, 200])
  const forever = await run([paused])
  assertEquals([forever.end.p_status, forever.end.p_error, forever.asked.length, forever.spent.calls], ["failed", "paused_too_often", 4, 4])
})

Deno.test("every bad end closes the lookup, keeps what was spent, stores and tells nothing", async () => {
  const text = { type: "text", text: JSON.stringify(PRODUCT) }
  const down = (error_code: string) => ({ type: "web_search_tool_result", tool_use_id: "s", content: { type: "web_search_tool_result_error", error_code } })
  for (const [replies, status, error, calls] of [
    [[message([], "refusal", { stop_details: { category: "bio" } })], "failed", "refusal", 1],
    [[message([SEEN, { type: "text", text: '{"found":tr' }], "max_tokens")], "failed", "max_tokens", 1],
    [[message([], "schema_enforcement_failed")], "failed", "schema_enforcement_failed", 2],
    [[message([], "model_context_window_exceeded")], "failed", "model_context_window_exceeded", 1],
    [[message([SEEN, { type: "text", text: "I could not find it." }])], "failed", "no_json", 1],
    // The tools were down, said inside a normal answer: what the model then says is from memory.
    [[message([down("unavailable"), down("too_many_requests"), text])], "failed", "web_silent", 1],
    [[message([text])], "failed", "web_silent", 1],
    [[answer({ ...PRODUCT, found: false })], "not_found", "not_found", 1],
    [[400], "failed", "api_400", 1], [[401], "failed", "api_401", 1], [[529], "failed", "api_529", 1], [[new TypeError("secret")], "failed", "api_unreachable", 1],
  ] as [Parameters<typeof run>[0], string, string, number][]) {
    const r = await run(replies)
    assertEquals([r.end.p_status, r.end.p_error, r.end.p_product, r.end.p_sources, r.spent.calls], [status, error, null, [], calls], error)
    assertEquals([r.bank.finished().length, r.mails.length, r.bank.stored.length], [1, 0, 0])
    assert(!/magnesium|secret/i.test(r.logged), r.logged)
  }
})

Deno.test("a second chance: a wrong shape once, a busy API once, one tool down but not the other", async () => {
  const shape = await run([message([], "schema_enforcement_failed"), answer(PRODUCT)])
  assertEquals([shape.end.p_status, shape.asked.length, shape.asked[1].messages, shape.spent.input_tokens], ["done", 2, shape.asked[0].messages, 200])
  const busy = await run([529, answer(PRODUCT)])
  assertEquals([busy.end.p_status, busy.asked.length], ["done", 2])
  const half = await run([message([SEEN, { type: "web_fetch_tool_result", tool_use_id: "f", content: { type: "web_fetch_tool_result_error", error_code: "url_not_accessible" } }, { type: "text", text: JSON.stringify(PRODUCT) }])])
  assertEquals([half.end.p_status, half.logged.includes("url_not_accessible")], ["done", true])
})

Deno.test("another model took over: both attempts are counted", async () => {
  const iterations = [{ type: "message", ...usage(50, 1) }, { type: "fallback_message", model: "y", ...usage(80, 9) }]
  const r = await run([answer(PRODUCT, { usage: { ...usage(80, 9, 3), iterations } })])
  assertEquals([r.end.p_status, r.spent.input_tokens, r.spent.output_tokens, r.spent.searches], ["done", 130, 10, 3])
})

Deno.test("no composition on the page: the label picture is read, once, and no other time", async () => {
  const table = { amounts_count: 1, amounts_unit: "tablet", ingredients: [{ name: "Magnesium", form: null, amount: 150, unit: "mg" }], other_ingredients: null }
  const bare = { ...PRODUCT, ingredients: [], amounts_count: null, amounts_unit: null }
  const r = await run([answer(bare), message([{ type: "text", text: JSON.stringify(table) }])], SITE)
  assertEquals([r.product.per, r.product.units_per_serving, r.product.facts[0].amount, r.product.other_ingredients, r.asked.length], ["unit", 1, 150, "Cellulose, magnesium stearate", 2])
  // deno-lint-ignore no-explicit-any
  const [picture] = (r.asked[1].messages as any)[0].content
  assertEquals([picture.type, picture.source.media_type, atob(picture.source.data).length, "tools" in r.asked[1]], ["image", "image/jpeg", 5_000, false])
  assertEquals((await run([answer(PRODUCT)], SITE)).asked.length, 1)
  // It cannot be read: the product still goes in, without a composition.
  for (const bad of [message([], "refusal"), 400, message([{ type: "text", text: "{}" }])]) {
    const none = await run([answer(bare), bad], SITE)
    assertEquals([none.end.p_status, none.product.facts, none.product.images.length], ["done", [], 2])
  }
})

Deno.test("no page, no picture, no room in the bucket: the product is kept without them", async () => {
  for (const r of [await run([answer(PRODUCT)]), await run([answer(PRODUCT)], SITE, { store: bank(undefined, false) }), await run([answer(PRODUCT)], SITE, { resolve: () => Promise.resolve(["10.0.0.1"]) })]) {
    assertEquals([r.end.p_status, r.product.images, r.mails.length], ["done", [], 1])
  }
})

Deno.test("the clock: a silent API is stopped, a product already found is kept", async () => {
  const at = Date.now()
  const silent = await run([HANG], {}, { budgetMs: 300 })
  assertEquals([silent.end.p_status, silent.end.p_error, silent.spent.cut_short], ["failed", "timeout", true])
  const slow = await run([answer({ ...PRODUCT, ingredients: [] }), HANG], SITE, { budgetMs: 300 })
  assertEquals([slow.end.p_status, slow.product.name, slow.bank.finished().length], ["done", "Magnesiumvital", 1])
  assert(Date.now() - at < 3_000)
})

Deno.test("the bank refuses, or does not answer: the lookup is closed all the same", async () => {
  const refused = await run([answer(PRODUCT)], {}, { store: bank([null, {}]) })
  assertEquals(refused.bank.finished().map((f) => [f.p_status, f.p_error]), [["done", null], ["failed", "not_stored"]])
  const lost = await run([answer(PRODUCT)], {}, { store: bank([new TypeError("net"), { entity_id: "e1", is_new: true }]) })
  assertEquals([lost.bank.finished().map((f) => f.p_status), lost.mails.length], [["done", "done"], 1])
  const gone = await run([answer(PRODUCT)], {}, { store: bank([new TypeError("net")]) })
  assertEquals([gone.bank.finished().length, gone.mails.length], [2, 0])
})

Deno.test("the email: the product and what waits, only for a new one, and never a reason to fail", async () => {
  const [mail] = (await run([answer(PRODUCT)], SITE)).mails
  assertEquals([mail.sender, mail.to, mail.subject], ["system", ["practice@example.org"], "New supplement to check: Burgerstein · Magnesiumvital"])
  for (const said of ["Brand: Burgerstein", "Form: tablet", "Ingredients: 2", "- the composition (2 ingredients, 2 with an amount)", "- the pictures (2)", "evening: It is often taken", PAGE, "https://dashboard.example.org/substances/e1"]) assert(mail.text!.includes(said), said)
  assert(!/member_|patient|waiting: 1|asked/i.test(mail.text!), mail.text)
  assertEquals((await run([answer(PRODUCT)], {}, { store: bank([{ entity_id: "e1", is_new: false, waiting: 3 }]) })).mails.length, 0)
  for (const broken of [() => Promise.reject(new Error("smtp")), () => Promise.resolve({ status: "failed" as const, error: "550" })]) {
    const r = await run([answer(PRODUCT)], {}, { mail: broken })
    assertEquals([r.end.p_status, r.bank.finished().length, r.logged.includes("email")], ["done", 1, true])
  }
  await withEnv({ ...ON, CLINICAL_URL: undefined }, async () => assert(!(await play([answer(PRODUCT)])).mails[0].text!.includes("Open it")))
  await withEnv({ ...ON, CLINICIAN_ALERT_TO: undefined }, async () => assertEquals((await play([answer(PRODUCT)])).mails.length, 0))
})
