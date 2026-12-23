// The pictures of a product: taken from the maker's or shop's page as it is, and from the addresses the search gave.
// The front of the pack and the label, nothing else; each one is opened by us (web.ts), checked, and kept in our own bucket.
import { fold } from "../supplement-identify/nutrients.ts"
import { alike, words } from "../supplement-identify/products.ts"
import type { Pages } from "./answer.ts"
import { open, publicUrl, type WebDeps } from "./web.ts"

export type Kind = "front" | "label"
export type Candidate = { url: string; kind: Kind }
export type Picture = Candidate & { bytes: Uint8Array; media: "image/jpeg" | "image/png" | "image/webp" }

export const MOST_PICTURES = 6
const MOST_FRONTS = 2
const PAGE = { type: /^(?:text\/html|application\/xhtml\+xml)$/, most: 2_000_000, ms: 8_000 }
const IMAGE = { type: /^image\/(?:jpe?g|png|webp)$/, most: 5_242_880, ms: 8_000 }
/** Smaller than this is an icon or a tracking dot. */
const LEAST_BYTES = 2_500

/** What a shop calls the picture of the back, in its name or its description. */
const LABEL = /(?:^|[^a-z])(?:labels?|supplement[ _-]?facts|nutrition(?:al)?[ _-]?(?:facts|info\w*|table)?|facts|back|backside|ruckseite|hinten|ingredients?|inhaltsstoffe?|zutaten|nahrwert\w*|zusammensetzung|composition|etikett\w*|etiquett\w*|verso|dos|ingredienti|retro|valori[ _-]nutrizionali|tableau)(?:[^a-z]|$)/
const isLabel = (text: string): boolean => LABEL.test(fold(text))

const ENTITIES: Record<string, string> = { amp: "&", quot: '"', apos: "'", lt: "<", gt: ">", nbsp: " " }
const decode = (s: string): string =>
  s.replace(/&(?:#(\d{1,6})|#x([0-9a-f]{1,5})|([a-z]{2,5}));/gi, (all, d, h, n) => {
    const code = d ? Number(d) : h ? Number.parseInt(h, 16) : 0
    return code ? (code <= 0x10ffff ? String.fromCodePoint(code) : "") : ENTITIES[String(n).toLowerCase()] ?? all
  })
function attributes(tag: string): Record<string, string> {
  const found: Record<string, string> = {}
  for (const m of tag.matchAll(/([a-z][a-z0-9:_-]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/gi)) found[m[1].toLowerCase()] ??= decode(m[2] ?? m[3] ?? m[4] ?? "").trim()
  return found
}
/** The opening tags of one kind, found by hand: a pattern over a hostile page can take minutes. */
function tags(html: string, lower: string, name: string, most: number): { text: string; end: number }[] {
  const found: { text: string; end: number }[] = []
  for (let at = lower.indexOf(`<${name}`); at >= 0 && found.length < most; at = lower.indexOf(`<${name}`, at + 1)) {
    const end = lower.indexOf(">", at)
    if (end < 0) break
    if (end - at <= 8_000 && /[\s>]/.test(lower[at + name.length + 1])) found.push({ text: html.slice(at, end + 1), end: end + 1 })
  }
  return found
}
/** The largest one of a srcset. */
const largest = (set: string | undefined): string | undefined =>
  set?.split(/,\s+/).map((s) => s.trim().split(/\s+/)).map(([url, size]) => ({ url, size: Number.parseFloat(size ?? "0") || 0 })).sort((a, b) => b.size - a.size)[0]?.url

// deno-lint-ignore no-explicit-any
type Loose = any
/** Every Product of the page's structured data, with its name and pictures. */
function products(html: string, lower: string): { name: string; images: string[] }[] {
  const found: { name: string; images: string[] }[] = []
  const pictures = (v: Loose): string[] => (typeof v === "string" ? [v] : Array.isArray(v) ? v.slice(0, 20).flatMap(pictures) : typeof v?.url === "string" ? [v.url] : typeof v?.contentUrl === "string" ? [v.contentUrl] : [])
  const walk = (v: Loose, depth: number) => {
    if (!v || typeof v !== "object" || depth > 6 || found.length >= 30) return
    if (Array.isArray(v)) return v.slice(0, 100).forEach((x) => walk(x, depth + 1))
    if ([v["@type"]].flat().some((t) => t === "Product" || t === "ProductGroup")) found.push({ name: typeof v.name === "string" ? v.name : "", images: pictures(v.image) })
    for (const inner of Object.values(v)) walk(inner, depth + 1)
  }
  for (const tag of tags(html, lower, "script", 300)) {
    if (!/application\/ld\+json/i.test(tag.text)) continue
    const end = lower.indexOf("</script", tag.end)
    if (end < 0) break
    try {
      walk(JSON.parse(html.slice(tag.end, end).trim()), 0)
    } catch {
      // broken markup: the other sources of pictures are left
    }
  }
  return found
}

/** One picture in several sizes is one picture. */
const samePicture = (url: string): string => {
  const u = new URL(url)
  return `${u.hostname}${u.pathname.replace(/[-_](?:\d{2,4}x\d{0,4}|x\d{2,4}|small|medium|large|grande|thumb(?:nail)?|scaled)(?=\.[a-z]+$)/i, "")}`.toLowerCase()
}
export const distinct = (list: Candidate[]): Candidate[] => {
  const seen = new Set<string>()
  return list.filter((c) => !seen.has(samePicture(c.url)) && seen.add(samePicture(c.url)))
}

/** The candidates of one page, or none when the page is about something else (a product taken off, sent on to the home page). */
export function picturesOn(html: string, base: string, name: string, brand?: string): Candidate[] {
  // ASCII letters only: other alphabets can change length, and the places have to stay the same.
  const lower = html.replace(/[A-Z]+/g, (s) => s.toLowerCase())
  const metas = tags(html, lower, "meta", 300).map((t) => attributes(t.text))
  const meta = (key: string) => metas.filter((a) => (a.property ?? a.name)?.toLowerCase() === key).map((a) => a.content).filter(Boolean)
  const title = [...meta("og:title"), ...tags(html, lower, "title", 1).map((t) => decode(html.slice(t.end, t.end + 300).split("<")[0]))].join(" ")
  const listed = products(html, lower)
  // The brand is in every title of its own shop: the product's own words count.
  const own = words(name).filter((w) => !words(brand).includes(w)), wanted = own.length ? own.join(" ") : name
  const near = listed.filter((p) => alike(p.name, wanted) > 0).sort((a, b) => alike(b.name, wanted) - alike(a.name, wanted))[0]
  if (!near && alike(title, wanted) === 0) return []

  const found: Candidate[] = []
  const add = (raw: string | undefined, kind: Kind) => {
    const url = raw ? publicUrl(decode(raw), base) : null
    if (url && !/\.(?:svg|gif|ico|avif|mp4)$/i.test(url.pathname)) found.push({ url: url.href, kind })
  }
  const byName = (raw: string): Kind => (isLabel(raw.split("/").pop()?.split("?")[0] ?? "") ? "label" : "front")
  for (const url of near?.images ?? []) add(url, byName(url))
  for (const url of [...meta("og:image:secure_url"), ...meta("og:image")]) add(url, byName(url))
  for (const tag of tags(html, lower, "img", 400)) {
    const a = attributes(tag.text)
    const url = largest(a.srcset ?? a["data-srcset"]) ?? a["data-zoom-image"] ?? a["data-src"] ?? a.src
    if (url && (isLabel(`${a.alt ?? ""} ${a.title ?? ""}`) || byName(url) === "label")) add(url, "label")
  }
  return distinct(found)
}

/** What the bytes really are: a content type is only a claim. */
export function mediaOf(b: Uint8Array): Picture["media"] | null {
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return "image/jpeg"
  if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return "image/png"
  const word = (at: number) => String.fromCharCode(...b.slice(at, at + 4))
  return word(0) === "RIFF" && word(8) === "WEBP" ? "image/webp" : null
}

/** At most two fronts and six pictures in all, best source first. A page or a picture that does not open is left out. */
export async function collect(pages: Pages, given: Candidate[], product: { name: string; brand?: string }, deps: WebDeps): Promise<Picture[]> {
  const read = await Promise.all(pages.filter((p) => p.kind !== "other").slice(0, 2).map((p) => open(p.url, PAGE, deps)))
  const found = read.flatMap((page) => (page ? picturesOn(new TextDecoder().decode(page.bytes), page.url, product.name, product.brand) : []))
  const all = distinct([...found, ...given])
  const kept: Picture[] = []
  for (const [kind, most] of [["front", MOST_FRONTS], ["label", MOST_PICTURES - 1]] as const) {
    let some = 0
    for (const c of all.filter((x) => x.kind === kind).slice(0, 6)) {
      if (some >= most || kept.length >= MOST_PICTURES || deps.signal.aborted) break
      const image = await open(c.url, IMAGE, deps)
      const media = image && image.bytes.length >= LEAST_BYTES ? mediaOf(image.bytes) : null
      if (!image || !media) continue
      kept.push({ ...c, bytes: image.bytes, media })
      some++
    }
  }
  return kept
}
