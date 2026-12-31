// How much one meal request may carry. Each number is well over what the apps send: at most 4 photos, 0.2 to 0.4 MB each from the Swift app
// (1280 px) and a few MB from the old Expo app (full size); words are typed, or spoken for at most 90 seconds at a time (about 1500 characters).
export const MEAL_LIMITS = {
  /** The whole request, in characters. */
  bodyChars: 20_000_000,
  /** One photo: 6 MB, as in menu-scan. */
  imageBytes: 6 * 1024 * 1024,
  /** The same in base64. */
  imageChars: 8 * 1024 * 1024,
  /** The meal in words (`description`); preprocess-meal takes the same. */
  wordsChars: 4000,
} as const

/** The address of a file in OUR storage, over https, or null. The model's provider fetches it: any other address would make it fetch for a stranger. */
export function ownStorageUrl(raw: unknown): string | null {
  if (typeof raw !== "string" || raw.length > 4000) return null
  try {
    const url = new URL(raw), own = new URL(Deno.env.get("SUPABASE_URL") ?? "")
    const ours = url.protocol === "https:" && url.host === own.host && !url.username && !url.password && url.pathname.startsWith("/storage/v1/object/")
    return ours ? url.href : null
  } catch {
    return null
  }
}
