// Opening an address somebody else gave us (a model, a web page): https, public hosts, few redirects, small, short.
// Every hop is checked again. A name is resolved before it is opened and refused when any of its addresses is not public.

export type Resolve = (host: string, type: "A" | "AAAA") => Promise<string[]>
export type WebDeps = { fetch: typeof fetch; resolve: Resolve; signal: AbortSignal }
export type Page = { url: string; bytes: Uint8Array; type: string }

/** No record of one kind is an answer (most shops have no AAAA). Any other failure is not: the address is then not opened. */
export const resolveName: Resolve = async (host, type) => {
  try {
    return await (type === "A" ? Deno.resolveDns(host, "A") : Deno.resolveDns(host, "AAAA"))
  } catch (err) {
    if (err instanceof Deno.errors.NotFound) return []
    throw err
  }
}

const HOPS = 4
const AGENT = "FunctionAlps/1.0"
const INSIDE = /(?:^|\.)(?:localhost|local|localdomain|internal|intranet|lan|home|corp|arpa|test|example|invalid|onion)$/

function publicV4(address: string): boolean {
  const p = address.split(".").map(Number)
  if (p.length !== 4 || p.some((n) => !Number.isInteger(n) || n < 0 || n > 255)) return false
  const [a, b, c] = p
  return !(a === 0 || a === 10 || a === 127 || a >= 224 || (a === 100 && b >= 64 && b <= 127) || (a === 169 && b === 254) || (a === 172 && b >= 16 && b <= 31) ||
    (a === 192 && b === 168) || (a === 192 && b === 0 && (c === 0 || c === 2)) || (a === 192 && b === 88 && c === 99) || (a === 198 && (b === 18 || b === 19)) || (a === 198 && b === 51 && c === 100) || (a === 203 && b === 0 && c === 113))
}

/** Only global unicast (2000::/3) without the ranges that carry another address inside or are for documents. */
function publicV6(address: string): boolean {
  const a = address.toLowerCase().split("%")[0]
  const first = Number.parseInt(a.split(":")[0] || "0", 16)
  if (!a.includes(":") || a.includes(".") || !(first >= 0x2000 && first <= 0x3fff)) return false
  const second = Number.parseInt(a.split(":")[1] || "0", 16)
  return first !== 0x2002 && !(first === 0x2001 && (second < 0x200 || second === 0xdb8))
}
export const isPublicAddress = (address: string): boolean => (address.includes(":") ? publicV6(address) : publicV4(address))

/** The address as we would open it, or null. No bare IP, port, user name or inside name. */
export function publicUrl(value: unknown, base?: string): URL | null {
  if (typeof value !== "string" || value.length > 2_000) return null
  let url: URL
  try {
    url = new URL(value, base)
  } catch {
    return null
  }
  const host = url.hostname.toLowerCase().replace(/\.$/, "")
  if (url.protocol !== "https:" || url.username || url.password || url.port) return null
  // A last label with a letter: no IPv4 in any notation, no IPv6.
  if (!/^(?:[a-z0-9_](?:[a-z0-9_-]*[a-z0-9])?\.)+(?=[a-z0-9-]*[a-z])[a-z0-9-]{2,}$/.test(host) || INSIDE.test(host)) return null
  url.hash = ""
  return url
}

async function resolvesPublic(host: string, resolve: Resolve): Promise<boolean> {
  const all = (await Promise.all([resolve(host, "A"), resolve(host, "AAAA")])).flat()
  return all.length > 0 && all.every(isPublicAddress)
}

async function readUpTo(resp: Response, most: number): Promise<Uint8Array | null> {
  if (Number(resp.headers.get("content-length") ?? 0) > most || !resp.body) {
    await resp.body?.cancel()
    return null
  }
  const parts: Uint8Array[] = []
  let size = 0
  // Leaving the loop early closes the stream.
  for await (const part of resp.body) {
    size += part.length
    if (size > most) return null
    parts.push(part)
  }
  const all = new Uint8Array(size)
  let at = 0
  for (const part of parts) {
    all.set(part, at)
    at += part.length
  }
  return all
}

/** What is at this address, or null: refused, too large, another type, too slow. Never throws. */
export async function open(address: string, want: { type: RegExp; most: number; ms: number }, deps: WebDeps): Promise<Page | null> {
  const signal = AbortSignal.any([deps.signal, AbortSignal.timeout(want.ms)])
  try {
    let url = publicUrl(address)
    for (let hop = 0; url && hop <= HOPS; hop++) {
      if (!await resolvesPublic(url.hostname, deps.resolve) || signal.aborted) return null
      const resp: Response = await deps.fetch(url.href, { redirect: "manual", signal, headers: { "User-Agent": AGENT, Accept: "text/html,image/*;q=0.9" } })
      if (resp.status >= 300 && resp.status < 400) {
        await resp.body?.cancel()
        url = publicUrl(resp.headers.get("location"), url.href)
        continue
      }
      const type = (resp.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase()
      if (!resp.ok || !want.type.test(type)) {
        await resp.body?.cancel()
        return null
      }
      const bytes = await readUpTo(resp, want.most)
      return bytes && { url: url.href, bytes, type }
    }
  } catch (err) {
    // Slow, broken or gone: as if it were not there. The kind only, never the address.
    console.warn("[supplement-research] page not opened:", err instanceof Error ? err.name : "error")
  }
  return null
}
