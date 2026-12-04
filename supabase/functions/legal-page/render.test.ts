// legal-page serves stored markdown as HTML on a public URL. Markdown formatting renders as before; raw HTML
// in the source is shown as text, and links can only be web, mail or relative links.
import { assert, assertEquals } from "jsr:@std/assert@1"

const BASE = "https://example-project.supabase.co"
Deno.env.set("SUPABASE_URL", BASE)
Deno.env.set("SUPABASE_ANON_KEY", "anon-key")

type Handler = (req: Request) => Promise<Response>
let handler: Handler | null = null
const realServe = Deno.serve
;(Deno as unknown as { serve: unknown }).serve = (h: Handler) => {
  handler = h
  return {} as unknown
}
await import("./index.ts")
;(Deno as unknown as { serve: unknown }).serve = realServe

async function page(bodyMd: string): Promise<string> {
  const realFetch = globalThis.fetch
  globalThis.fetch = (async () =>
    new Response(JSON.stringify({ title: "Privacy Notice", body_md: bodyMd, version: "v1", effective_from: null }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    })) as typeof fetch
  try {
    const res = await handler!(new Request(`${BASE}/functions/v1/legal-page/privacy?lang=en`))
    assertEquals(res.status, 200)
    return await res.text()
  } finally {
    globalThis.fetch = realFetch
  }
}

Deno.test("markdown formatting is rendered as before", async () => {
  const html = await page("## Who we are\n\nWe are **FunctionAlps**. See [our site](https://functionalps.ch) or [write](mailto:hello@example.com).\n\n- one\n- two")
  assert(html.includes("<h2>Who we are</h2>"))
  assert(html.includes("<strong>FunctionAlps</strong>"))
  assert(html.includes('<a href="https://functionalps.ch">our site</a>'))
  assert(html.includes('<a href="mailto:hello@example.com">write</a>'))
  assert(html.includes("<li>one</li>"))
})

Deno.test("raw HTML in the source is escaped, not executed", async () => {
  const html = await page("Hello <script>alert(1)</script>\n\n<img src=x onerror=alert(2)>\n\n<div onclick=\"x()\">block</div>")
  assert(!html.includes("<script>alert(1)"))
  assert(!html.includes("<img src=x"))
  assert(!html.includes("<div onclick"))
  assert(html.includes("&lt;script&gt;"))
})

Deno.test("script links are not rendered as links", async () => {
  const html = await page("[click](javascript:alert(1)) and ![p](javascript:alert(2))")
  assert(!html.toLowerCase().includes("javascript:"))
})
