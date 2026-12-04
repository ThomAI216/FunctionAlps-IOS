// The admission step of analyze-meal: who may call it, how big the request may be, and which
// image URLs it accepts. Runs before any model call or database access.
import { readJsonCapped, verifiedUserId, verifyUserToken, type UserVerifier } from "../auth.ts"

// Four photos at the app's 1280 px / q0.6 JPEG are well under 4 MB as base64; older clients
// sent full-size pictures, so the cap leaves generous room above that.
export const MAX_ANALYZE_BODY_BYTES = 16 * 1024 * 1024
// The member's own words about a meal. Longer text is cut, never refused.
export const MAX_DESCRIPTION_CHARS = 4000

export type AnalyzeBody = {
  imageBase64?: string
  imageBase64s?: string[]
  imageUrl?: string
  description?: string
  items?: unknown
  mealType?: string
  mealLogId?: string
  reanalyze?: boolean
}

export type Admission =
  | { ok: true; userId: string; body: AnalyzeBody }
  | { ok: false; status: number; error: string }

/** An image URL is accepted only when it points into this project's own Storage. */
export function isOwnStorageUrl(raw: string, supabaseUrl: string | undefined = Deno.env.get("SUPABASE_URL")): boolean {
  if (!supabaseUrl) return false
  try {
    const url = new URL(raw)
    const own = new URL(supabaseUrl)
    return url.protocol === "https:" && url.origin === own.origin && url.pathname.startsWith("/storage/v1/object/")
  } catch {
    return false
  }
}

export async function admitAnalyzeRequest(req: Request, verify: UserVerifier = verifyUserToken): Promise<Admission> {
  const userId = await verifiedUserId(req, verify)
  if (!userId) return { ok: false, status: 401, error: "unauthorized" }

  const read = await readJsonCapped(req, MAX_ANALYZE_BODY_BYTES)
  if (!read.ok) return { ok: false, status: read.status, error: read.error }
  if (!read.value || typeof read.value !== "object" || Array.isArray(read.value)) {
    return { ok: false, status: 400, error: "Invalid JSON" }
  }
  const body = read.value as AnalyzeBody

  if (body.imageUrl !== undefined && body.imageUrl !== null && body.imageUrl !== "") {
    if (typeof body.imageUrl !== "string" || !isOwnStorageUrl(body.imageUrl)) {
      return { ok: false, status: 400, error: "imageUrl must point to this project's storage" }
    }
  }
  if (typeof body.description === "string" && body.description.length > MAX_DESCRIPTION_CHARS) {
    body.description = body.description.slice(0, MAX_DESCRIPTION_CHARS)
  } else if (body.description !== undefined && typeof body.description !== "string") {
    body.description = undefined
  }
  return { ok: true, userId, body }
}
