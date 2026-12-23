// The box per identified food: the gate (sanitiseBox), the photo index, the clause that asks for it,
// and — through a mocked fetch — that a photo meal carries boxes while a text meal is untouched.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { boxInstruction, sanitiseBox, sanitiseBoxPhoto } from "../identify-parts.ts"

Deno.test("a normalised box passes through, rounded", () => {
  assertEquals(sanitiseBox([0.1, 0.2, 0.3, 0.4]), [0.1, 0.2, 0.3, 0.4])
  assertEquals(sanitiseBox([0.123456, 0.2, 0.3, 0.4]), [0.1235, 0.2, 0.3, 0.4])
  assertEquals(sanitiseBox(["0.1", "0.2", "0.3", "0.4"]), [0.1, 0.2, 0.3, 0.4])
})

Deno.test("a box in percent is rescaled, a normalised one is never touched by that branch", () => {
  assertEquals(sanitiseBox([10, 20, 30, 40]), [0.1, 0.2, 0.3, 0.4])
  // Every value <= 1 means normalised, whatever the numbers look like.
  assertEquals(sanitiseBox([1, 0, 0, 1]), null) // x = 1 leaves no width
  assertEquals(sanitiseBox([0, 0, 1, 1]), null) // the whole photo is not a food
})

Deno.test("a box that runs past the edge is clipped to the photo", () => {
  assertEquals(sanitiseBox([0.8, 0.8, 0.5, 0.5]), [0.8, 0.8, 0.2, 0.2])
})

Deno.test("nonsense is rejected rather than repaired", () => {
  assertEquals(sanitiseBox(null), null)
  assertEquals(sanitiseBox([0.1, 0.2, 0.3]), null)
  assertEquals(sanitiseBox([0.1, 0.2, 0.3, "wide"]), null)
  assertEquals(sanitiseBox([-0.1, 0.2, 0.3, 0.4]), null)
  assertEquals(sanitiseBox([0.1, 0.2, 0.001, 0.4]), null) // nothing to cut out
  assertEquals(sanitiseBox([120, 20, 30, 40]), null) // pixels, not percent
})

Deno.test("the photo index is 1-based on the wire and 0-based on the row", () => {
  assertEquals(sanitiseBoxPhoto(1, 3), null) // the first photo is the default, so no key
  assertEquals(sanitiseBoxPhoto(2, 3), 1)
  assertEquals(sanitiseBoxPhoto("3", 3), 2)
  assertEquals(sanitiseBoxPhoto(4, 3), null) // past what we sent
  assertEquals(sanitiseBoxPhoto(2, 1), null)
  assertEquals(sanitiseBoxPhoto("later", 3), null)
})

Deno.test("the clause names the photos only when there is more than one", () => {
  assert(!boxInstruction(1).includes("\"photo\""))
  assert(boxInstruction(3).includes("\"photo\":N"))
  assert(boxInstruction(3).includes("1 for the first photo, 3 for the last"))
})

// --- through identifyMeal, with a mocked fetch (no paid call) -------------------------------------

type Call = { body: Record<string, unknown> }

async function identify(tag: string, content: unknown, input: Record<string, unknown>) {
  Deno.env.set("INFOMANIAK_AI_API_KEY", "ik")
  const mod = await import(`../meal-analysis.ts?box=${tag}`)
  const calls: Call[] = []
  const realFetch = globalThis.fetch
  globalThis.fetch = (async (_input: string | URL | Request, init?: RequestInit) => {
    calls.push({ body: JSON.parse(String(init?.body)) })
    return new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify(content) } }] }), { status: 200 })
  }) as typeof fetch
  try {
    return { calls, result: await mod.identifyMeal(input) }
  } finally {
    globalThis.fetch = realFetch
  }
}

const photoAnswer = {
  dish_name: "Bowl",
  items: [
    { name: "chickpeas", estimated_grams: 120, flags: [], box: [0.1, 0.2, 0.3, 0.3], photo: 1 },
    { name: "olive oil", estimated_grams: 10, flags: [] },
    { name: "quinoa", estimated_grams: 130, flags: [], box: "somewhere" },
  ],
  confidence: 0.9,
  coverage: "full",
}

Deno.test("a photo meal asks for boxes and keeps the ones that survive the gate", async () => {
  const { calls, result } = await identify("photo", photoAnswer, { imageBase64: "AAAA" })
  const system = String((calls[0].body.messages as Array<{ content: string }>)[0].content)
  assert(system.includes("\"box\":[x,y,width,height]"))
  assertEquals(result.ok, true)
  assertEquals(result.items[0].box, [0.1, 0.2, 0.3, 0.3])
  assertEquals(result.items[0].box_photo, undefined) // photo 1 is the default
  assertEquals(result.items[1].box, undefined) // the oil was never seen
  assertEquals(result.items[2].box, undefined) // nonsense dropped, the food kept
  assertEquals(result.items[2].name, "quinoa")
})

Deno.test("a meal with no photo sends the prompt it always sent", async () => {
  const words = { dish_name: "Coffee", items: [{ name: "espresso", estimated_grams: 30, flags: [] }], confidence: 0.8, coverage: "full" }
  const { calls, result } = await identify("text", words, { description: "an espresso" })
  const system = String((calls[0].body.messages as Array<{ content: string }>)[0].content)
  assert(!system.includes("box"))
  assertEquals(result.ok, true)
  assertEquals(result.items[0].box, undefined)
})
