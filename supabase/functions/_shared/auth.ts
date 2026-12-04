// Caller authentication and request-size limits for functions deployed with gateway JWT
// verification off: they must check the caller themselves, in code, before doing any work.
import { createClient } from "npm:@supabase/supabase-js@2"

export function bearerToken(req: Request): string | null {
  const h = req.headers.get("Authorization") ?? ""
  if (!h.startsWith("Bearer ")) return null
  const token = h.slice("Bearer ".length).trim()
  return token || null
}

/** Resolves a bearer token to the signed-in user's id, or null. Injected in tests. */
export type UserVerifier = (token: string) => Promise<string | null>

/**
 * Asks Supabase Auth whether the token belongs to a live user session (a bare project key has no user).
 * The project key is only the gateway's `apikey`; the token is what Auth judges. The public key is tried
 * first and the service key second (the key the other functions already verify with), so a change of
 * project key type cannot lock signed-in members out.
 */
export const verifyUserToken: UserVerifier = async (token) => {
  const url = Deno.env.get("SUPABASE_URL")
  if (!url) return null
  const keys = [
    Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY"),
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
  ]
  for (const key of keys) {
    if (!key) continue
    try {
      const client = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
      const { data, error } = await client.auth.getUser(token)
      if (!error && data?.user?.id) return data.user.id
    } catch {
      // try the next key
    }
  }
  return null
}

/** The verified user id of the caller, or null when there is no valid user token. */
export async function verifiedUserId(req: Request, verify: UserVerifier = verifyUserToken): Promise<string | null> {
  const token = bearerToken(req)
  return token ? await verify(token) : null
}

export type CappedJson =
  | { ok: true; value: unknown }
  | { ok: false; status: 400 | 413; error: string }

/** Reads a JSON body, refusing it (413) as soon as it exceeds `maxBytes`, without buffering more than that. */
export async function readJsonCapped(req: Request, maxBytes: number): Promise<CappedJson> {
  const declared = Number(req.headers.get("content-length") ?? "")
  if (Number.isFinite(declared) && declared > maxBytes) return { ok: false, status: 413, error: "Request body too large" }
  if (!req.body) return { ok: false, status: 400, error: "Invalid JSON" }
  const reader = req.body.getReader()
  const chunks: Uint8Array[] = []
  let size = 0
  while (true) {
    const { done, value } = await reader.read()
    if (done) break
    size += value.byteLength
    if (size > maxBytes) {
      await reader.cancel().catch(() => {})
      return { ok: false, status: 413, error: "Request body too large" }
    }
    chunks.push(value)
  }
  const bytes = new Uint8Array(size)
  let at = 0
  for (const c of chunks) {
    bytes.set(c, at)
    at += c.byteLength
  }
  try {
    return { ok: true, value: JSON.parse(new TextDecoder().decode(bytes)) }
  } catch {
    return { ok: false, status: 400, error: "Invalid JSON" }
  }
}
