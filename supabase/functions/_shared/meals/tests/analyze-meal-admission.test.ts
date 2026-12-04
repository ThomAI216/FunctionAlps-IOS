// analyze-meal runs with gateway JWT verification off, so it must admit callers itself: a signed-in
// user only, a bounded body, and image URLs from this project's own storage. Nothing reaches the model
// before that. The handler is captured from Deno.serve so the deployed entry point is what is tested.
import { assert, assertEquals } from "jsr:@std/assert@1"

const SUPABASE_URL = "https://example-project.supabase.co"
Deno.env.set("SUPABASE_URL", SUPABASE_URL)
Deno.env.set("SUPABASE_ANON_KEY", "anon-key")
Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "service-key")
Deno.env.set("INFOMANIAK_AI_API_KEY", "ik")
Deno.env.delete("MEAL_AI_PROVIDER")

type Handler = (req: Request) => Promise<Response>
let handler: Handler | null = null
const realServe = Deno.serve
;(Deno as unknown as { serve: unknown }).serve = (h: Handler) => {
  handler = h
  return {} as unknown
}
await import("../../../analyze-meal/index.ts")
;(Deno as unknown as { serve: unknown }).serve = realServe

const EMPTY_MEAL = JSON.stringify({ dish_name: "Nothing", items: [], confidence: 0.1, coverage: "full" })

async function call(init: { auth?: string; body: string }) {
  const modelCalls: Record<string, unknown>[] = []
  const realFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request, req?: RequestInit) => {
    const url = String(input instanceof Request ? input.url : input)
    const headers = new Headers(input instanceof Request ? input.headers : req?.headers)
    if (url.includes("/auth/v1/user")) {
      return headers.get("Authorization") === "Bearer member-token"
        ? new Response(JSON.stringify({ id: "user-1", aud: "authenticated", role: "authenticated" }), { status: 200 })
        : new Response(JSON.stringify({ code: 401, msg: "invalid JWT" }), { status: 401 })
    }
    if (url.includes("/chat/completions")) {
      modelCalls.push(JSON.parse(String(req?.body)))
      return new Response(JSON.stringify({ choices: [{ message: { content: EMPTY_MEAL } }] }), { status: 200 })
    }
    return new Response("[]", { status: 200 })
  }) as typeof fetch
  try {
    const headers: Record<string, string> = { "Content-Type": "application/json" }
    if (init.auth) headers.Authorization = init.auth
    const res = await handler!(new Request(`${SUPABASE_URL}/functions/v1/analyze-meal`, { method: "POST", headers, body: init.body }))
    return { status: res.status, body: await res.json().catch(() => null), modelCalls }
  } finally {
    globalThis.fetch = realFetch
  }
}

Deno.test("no Authorization header: 401 and the model is never called", async () => {
  const r = await call({ body: JSON.stringify({ description: "porridge" }) })
  assertEquals(r.status, 401)
  assertEquals(r.modelCalls.length, 0)
})

Deno.test("a token that is not a signed-in user (e.g. the bare anon key): 401, no model call", async () => {
  const r = await call({ auth: "Bearer anon-key", body: JSON.stringify({ description: "porridge" }) })
  assertEquals(r.status, 401)
  assertEquals(r.modelCalls.length, 0)
})

Deno.test("a signed-in member is served exactly as before", async () => {
  const r = await call({ auth: "Bearer member-token", body: JSON.stringify({ imageBase64: "AAAA" }) })
  assertEquals(r.status, 200)
  assertEquals(r.modelCalls.length, 1)
  assertEquals((r.body as { dish_name: string }).dish_name, "Nothing")
})

Deno.test("an oversized body is refused with 413 before the model", async () => {
  const big = JSON.stringify({ imageBase64: "A".repeat(16 * 1024 * 1024 + 10) })
  const r = await call({ auth: "Bearer member-token", body: big })
  assertEquals(r.status, 413)
  assertEquals(r.modelCalls.length, 0)
})

Deno.test("an imageUrl outside this project's storage is refused", async () => {
  const r = await call({ auth: "Bearer member-token", body: JSON.stringify({ imageUrl: "https://elsewhere.example/a.jpg" }) })
  assertEquals(r.status, 400)
  assertEquals(r.modelCalls.length, 0)
})

Deno.test("an imageUrl in this project's storage is accepted", async () => {
  const own = `${SUPABASE_URL}/storage/v1/object/sign/meal-images/u/1.jpg?token=t`
  const r = await call({ auth: "Bearer member-token", body: JSON.stringify({ imageUrl: own }) })
  assertEquals(r.status, 200)
  assert(JSON.stringify(r.modelCalls[0]).includes(own))
})

Deno.test("a very long description is cut, not refused", async () => {
  const r = await call({ auth: "Bearer member-token", body: JSON.stringify({ description: "rice ".repeat(2000) }) })
  assertEquals(r.status, 200)
  const text = JSON.stringify(r.modelCalls[0])
  assert(!text.includes("rice ".repeat(801)))
})
