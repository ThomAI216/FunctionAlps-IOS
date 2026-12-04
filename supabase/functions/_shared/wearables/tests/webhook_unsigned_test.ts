// The webhook endpoint for a vendor whose notifications carry no signature (Withings): such a notification
// can only schedule a pull, which the worker performs with the member's own token. It cannot revoke an
// account, nothing is stored for a vendor user we do not hold, and the body is size-capped.
import { assert, assertEquals } from "jsr:@std/assert@1"

const BASE = "https://example-project.supabase.co"
Deno.env.set("SUPABASE_URL", BASE)
Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "service-key")

type Handler = (req: Request) => Promise<Response>
let handler: Handler | null = null
const realServe = Deno.serve
;(Deno as unknown as { serve: unknown }).serve = (h: Handler) => {
  handler = h
  return {} as unknown
}
await import("../../../wearable-vendor-webhook/index.ts")
;(Deno as unknown as { serve: unknown }).serve = realServe

const ACCOUNT = { id: "acc-1", patient_id: "00000000-0000-4000-8000-0000000000a1", vendor: "withings", vendor_user_id: "12345", status: "connected" }

type Write = { table: string; method: string; body: unknown }
async function post(body: string) {
  const writes: Write[] = []
  const realFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const req = input instanceof Request ? input : new Request(String(input), init)
    const url = new URL(req.url)
    const table = url.pathname.replace("/rest/v1/", "")
    const text = req.body ? await req.text() : ""
    const ok = (v: unknown, status = 200) => new Response(JSON.stringify(v), { status, headers: { "Content-Type": "application/json" } })
    if (req.method === "GET" && table === "wearable_vendor_accounts") {
      const known = url.searchParams.get("vendor_user_id") === "eq.12345"
      return ok(known ? ACCOUNT : null, known ? 200 : 200)
    }
    writes.push({ table, method: req.method, body: text ? JSON.parse(text) : null })
    if (table === "wearable_raw_events") return ok({ id: "raw-1" }, 201)
    return ok(null, 201)
  }) as typeof fetch
  try {
    const res = await handler!(new Request(`${BASE}/functions/v1/wearable-vendor-webhook/withings`, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body,
    }))
    return { status: res.status, writes }
  } finally {
    globalThis.fetch = realFetch
  }
}

Deno.test("an unsigned unlink for a held account does not revoke it or drop its tokens", async () => {
  const { status, writes } = await post("userid=12345&appli=46&action=unlink")
  assertEquals(status, 200)
  for (const w of writes.filter((w) => w.table === "wearable_vendor_accounts")) {
    const b = w.body as Record<string, unknown>
    assert(b.status !== "revoked", "account revoked")
    assert(!("access_token_enc" in b) && !("refresh_token_enc" in b), "tokens touched")
  }
  // It still schedules a pull, which verifies the connection with the vendor using the member's token.
  assert(writes.some((w) => w.table === "rpc/wearable_queue_enqueue"))
})

Deno.test("nothing is stored for a vendor user id we do not hold", async () => {
  const { status, writes } = await post("userid=99999&appli=44&startdate=1789250400&enddate=1789277400")
  assertEquals(status, 200)
  assertEquals(writes.filter((w) => w.table === "wearable_raw_events").length, 0)
  assertEquals(writes.filter((w) => w.table === "rpc/wearable_queue_enqueue").length, 0)
})

Deno.test("an oversized unsigned body is refused before any database work", async () => {
  const { status, writes } = await post("userid=12345&appli=44&pad=" + "x".repeat(100_000))
  assertEquals(status, 413)
  assertEquals(writes.length, 0)
})

Deno.test("a normal notification for a held account is still stored and queued", async () => {
  const { status, writes } = await post("userid=12345&appli=44&startdate=1789250400&enddate=1789277400")
  assertEquals(status, 200)
  assertEquals(writes.filter((w) => w.table === "wearable_raw_events").length, 1)
  assert(writes.some((w) => w.table === "rpc/wearable_queue_enqueue"))
})
