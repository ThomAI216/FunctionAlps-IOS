// Opening addresses others gave us, and the pictures of a page.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { collect, mediaOf, picturesOn } from "../pictures.ts"
import { isPublicAddress, open, publicUrl, type Resolve } from "../web.ts"
import { html, image, jpeg, net, PUBLIC, SHOP_PAGE } from "./fixtures.ts"

const WANT = { type: /^image\/jpeg$/, most: 10_000, ms: 1_000 }
const signal = new AbortController().signal

Deno.test("public addresses only", () => {
  for (const a of ["93.184.216.34", "1.1.1.1", "172.32.0.1", "2606:4700::1111"]) assert(isPublicAddress(a), a)
  for (const a of ["127.0.0.1", "10.1.2.3", "172.16.0.1", "172.31.255.255", "192.168.1.1", "169.254.169.254", "100.64.0.1", "0.0.0.0", "224.0.0.1", "255.255.255.255", "198.18.0.1", "300.1.1.1", "", "::1", "::", "fe80::1", "fc00::1", "fd12::1", "::ffff:127.0.0.1", "64:ff9b::7f00:1", "2002:7f00:1::", "2001:db8::1", "2001::1", "ff02::1"]) assert(!isPublicAddress(a), a)
  for (const u of ["https://shop.example.com/a?b=1#c", "https://xn--bcher-kva.ch/x"]) assert(publicUrl(u), u)
  for (const u of ["http://shop.ch", "https://127.0.0.1/", "https://0x7f.1/", "https://2130706433/", "https://[::1]/", "https://localhost/", "https://db.internal/", "https://printer.local/", "https://shop", "https://a:b@shop.ch/", "https://shop.ch:8443/", "file:///etc/passwd", "javascript:1", "data:image/png;base64,x", "", null, 5]) assertEquals(publicUrl(u), null, String(u))
})

Deno.test("each hop is checked again, and nothing inside is ever opened", async () => {
  const go = (to: string) => () => new Response(null, { status: 302, headers: { location: to } })
  const names: Record<string, string[]> = { "good.ch": ["93.184.216.34"], "cdn.ch": ["93.184.216.35"], "bad.ch": ["10.0.0.5"], "both.ch": ["93.184.216.34", "127.0.0.1"], "six.ch": ["93.184.216.34"] }
  const resolve: Resolve = (host, type) => (host === "broken.ch" ? Promise.reject(new Error("servfail")) : Promise.resolve(type === "A" ? names[host] ?? [] : host === "six.ch" ? ["fd00::1"] : []))
  const n = net([], {
    "https://good.ch/ok": () => image(), "https://good.ch/moved": go("https://cdn.ch/ok"), "https://cdn.ch/ok": () => image(), "https://good.ch/relative": go("/ok"),
    "https://good.ch/in": go("https://bad.ch/x"), "https://good.ch/meta": go("http://169.254.169.254/latest"), "https://good.ch/loop": go("https://good.ch/loop"),
  })
  const at = (url: string) => open(url, WANT, { fetch: n.fetch, resolve, signal })
  assertEquals([(await at("https://good.ch/ok"))?.url, (await at("https://good.ch/moved"))?.url, (await at("https://good.ch/relative"))?.url], ["https://good.ch/ok", "https://cdn.ch/ok", "https://good.ch/ok"])
  for (const bad of ["https://good.ch/in", "https://good.ch/meta", "https://good.ch/loop", "https://bad.ch/x", "https://both.ch/x", "https://six.ch/x", "https://nowhere.ch/x", "https://broken.ch/x"]) assertEquals(await at(bad), null, bad)
  assert(n.opened.every((u) => /^https:\/\/(?:good|cdn)\.ch\//.test(u)), n.opened.join(" "))
  assertEquals(n.opened.filter((u) => u.endsWith("/loop")).length, 5)
})

Deno.test("too large, another type, an error, too slow: nothing", async () => {
  const endless = () => new Response(new ReadableStream({ pull: (c) => c.enqueue(new Uint8Array(4_000)) }), { headers: { "content-type": "image/jpeg" } })
  const n = net([], {
    "https://a.ch/big": () => image(jpeg(10_001)), "https://a.ch/endless": endless, "https://a.ch/said": () => new Response(jpeg(), { headers: { "content-type": "image/jpeg", "content-length": "99999999" } }),
    "https://a.ch/svg": () => image(jpeg(), "image/svg+xml"), "https://a.ch/500": () => new Response(jpeg(), { status: 500, headers: { "content-type": "image/jpeg" } }),
  })
  for (const path of ["big", "endless", "said", "svg", "500"]) assertEquals(await open(`https://a.ch/${path}`, WANT, { fetch: n.fetch, resolve: PUBLIC, signal }), null, path)
  const slow = ((_: unknown, init?: RequestInit) => new Promise((_, no) => init!.signal!.addEventListener("abort", () => no(init!.signal!.reason)))) as typeof fetch
  assertEquals(await open("https://a.ch/x", { ...WANT, ms: 20 }, { fetch: slow, resolve: PUBLIC, signal }), null)
})

Deno.test("a page's pictures: the front, and what is called a label", () => {
  assertEquals(picturesOn(SHOP_PAGE, "https://www.burgerstein.ch/magnesiumvital", "Magnesiumvital", "Burgerstein"), [
    { url: "https://www.burgerstein.ch/img/front.jpg?w=1200&h=1", kind: "front" }, { url: "https://cdn.example.com/nahrwerte.jpg", kind: "label" },
  ])
  const ld = `<title>Shop</title><script type="application/ld+json">{"@graph":[{"@type":"Product","name":"Zinc Forte","image":"https://a.ch/zinc.jpg"},
    {"@type":["Product"],"name":"Magnesiumvital Tabletten","image":["https://a.ch/mv_1200x1200.jpg",{"url":"https://a.ch/mv-back.jpg"},"https://a.ch/mv_300x300.jpg"]}]}</script>
    <script type="application/ld+json">{broken</script>
    <img srcset="https://a.ch/s.jpg 300w, https://a.ch/l.jpg 1200w" src="https://a.ch/s.jpg" alt="Supplement Facts"><img src="https://a.ch/background.jpg" alt="A bottle"><img src="data:image/png;base64,x" alt="label"><img src="/logo-label.svg">`
  assertEquals(picturesOn(ld, "https://a.ch/p", "Magnesiumvital", "Burgerstein"), [
    { url: "https://a.ch/mv_1200x1200.jpg", kind: "front" }, { url: "https://a.ch/mv-back.jpg", kind: "label" }, { url: "https://a.ch/l.jpg", kind: "label" },
  ])
  // Sent on to the brand's home page: its picture is not the product's.
  assertEquals(picturesOn(`<title>Burgerstein Vitamine</title><meta property="og:image" content="https://a.ch/home.jpg">`, "https://a.ch/", "Magnesiumvital", "Burgerstein"), [])
  assertEquals([mediaOf(jpeg()), mediaOf(new TextEncoder().encode("RIFF1234WEBP")), mediaOf(new TextEncoder().encode("<svg onload=1>"))], ["image/jpeg", "image/webp", null])
})

Deno.test("a hostile page is read in no time", () => {
  const at = performance.now()
  for (const junk of ["<img ".repeat(100_000), "<!--".repeat(200_000), `<script type="application/ld+json">`.repeat(20_000), `<meta a="`.repeat(100_000), `<title>${"a=".repeat(300_000)}`, `<img srcset="${"a, ".repeat(100_000)}" alt="label">`]) picturesOn(junk, "https://a.ch/", "Zinc")
  assert(performance.now() - at < 1_000, `${performance.now() - at} ms`)
})

Deno.test("two fronts, six in all, and only real pictures", async () => {
  const urls = (kind: "front" | "label", count: number) => Array.from({ length: count }, (_, i) => ({ url: `https://a.ch/${kind}${i}.jpg`, kind }))
  const given = [...urls("front", 4), ...urls("label", 9)]
  const pages = Object.fromEntries(given.map((g) => [g.url, () => image()]))
  pages["https://a.ch/label0.jpg"] = () => image(jpeg(100))
  pages["https://a.ch/label1.jpg"] = () => image(new TextEncoder().encode("<html>".repeat(1_000)) as Uint8Array<ArrayBuffer>)
  const kept = await collect([{ url: "https://a.ch/p", title: "", kind: "maker" }], given, { name: "Zinc" }, { fetch: net([], { ...pages, "https://a.ch/p": () => html("") }).fetch, resolve: PUBLIC, signal })
  assertEquals(kept.map((k) => k.url.slice(13, -4)), ["front0", "front1", "label2", "label3", "label4", "label5"])
})
