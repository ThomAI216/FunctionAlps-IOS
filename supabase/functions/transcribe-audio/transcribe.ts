// transcribe-audio — a clip of a member's voice → its words. Infomaniak Whisper only (sovereign): the clip is sent once, never stored.
// Brought here on 2026-12-28 from what runs in production (v62), which had no login, no size limit, and wrote the first words of what people said into the
// logs and into its error answers. Its answer to the app is the same: { transcript, language }, "" when nothing was heard or the service failed.
//
// Infomaniak transcribes later: the first call returns a batch_id, the words are asked for until they are there.
import type { Result } from "../food-day/day.ts"

/** The app records AAC at 32 kbit/s, five minutes at most (1.6 million characters in base64). The old Expo app's clips are larger. */
export const LIMITS = { audioChars: 14_000_000, bodyChars: 14_100_000 }
const SUBMIT_MS = 20_000, ASK_MS = 8_000, WAIT_MS = 900, MOST_ASKS = 30, TOTAL_MS = 50_000

type Raw = Record<string, unknown>
const isObject = (v: unknown): v is Raw => typeof v === "object" && v !== null && !Array.isArray(v)

/** Infomaniak nests the words in several ways, once as JSON inside a string. */
export function wordsOf(value: unknown, depth = 0): string {
  if (depth > 3) return ""
  if (typeof value === "string") {
    if (!/^\s*[{[]/.test(value)) return ""
    try { return wordsOf(JSON.parse(value), depth + 1) } catch { return "" }
  }
  if (!isObject(value)) return ""
  for (const key of ["text", "transcript", "transcription"]) {
    const said = value[key]
    if (typeof said === "string" && said.trim()) return said.trim()
  }
  return wordsOf(value.data, depth + 1) || wordsOf(value.result, depth + 1)
}
const stateOf = (v: unknown): string => {
  if (!isObject(v)) return ""
  const inner = isObject(v.result) ? v.result : {}
  return String(v.status ?? inner.status ?? v.state ?? "").toLowerCase()
}

/** Only Infomaniak's own address gets our key: the result names where its file is. */
function theirs(raw: unknown): string | null {
  try {
    const url = new URL(String(raw))
    return url.protocol === "https:" && /(^|\.)infomaniak\.(?:com|cloud|ch)$/.test(url.hostname) ? url.href : null
  } catch {
    return null
  }
}

/** `count`: the member's day, asked after every check and right before the paid call. */
export async function transcribe(raw: unknown, count: () => Promise<Result | null>, wait = WAIT_MS): Promise<Result> {
  const body = isObject(raw) ? raw : {}, { audioBase64, mimeType, language } = body
  if (typeof audioBase64 !== "string" || !audioBase64) return { status: 400, body: { error: "audioBase64 is required" } }
  if (audioBase64.length > LIMITS.audioChars) return { status: 413, body: { error: "too_large" } }
  const key = Deno.env.get("INFOMANIAK_AI_API_KEY")
  if (!key) return { status: 503, body: { error: "unavailable" } }
  let bytes: Uint8Array<ArrayBuffer>
  try {
    bytes = Uint8Array.from(atob(audioBase64), (c) => c.charCodeAt(0))
  } catch {
    return { status: 400, body: { error: "bad_request" } }
  }
  const refusal = await count()
  if (refusal) return refusal

  const product = Deno.env.get("INFOMANIAK_AI_PRODUCT_ID") ?? Deno.env.get("INFOMANIAK_PRODUCT_ID") ?? "108797"
  const api = `https://api.infomaniak.com/1/ai/${product}`, headers = { Authorization: `Bearer ${key}` }, until = Date.now() + TOTAL_MS
  const mime = typeof mimeType === "string" && /^audio\/[a-z0-9.+-]{1,40}(?:;.{0,60})?$/i.test(mimeType) ? mimeType : "audio/webm"
  const end = /mp4|m4a/.test(mime) ? "m4a" : mime.includes("ogg") ? "ogg" : "webm"
  const form = new FormData()
  form.append("file", new File([bytes], `recording.${end}`, { type: mime }))
  form.append("model", Deno.env.get("INFOMANIAK_WHISPER_MODEL") ?? Deno.env.get("SOVEREIGN_TRANSCRIPTION_MODEL") ?? "whisper")
  form.append("response_format", "json")
  // "fr", never "fr-CH": Whisper ignores the second and guesses.
  if (language === "en" || language === "fr") form.append("language", language)

  const nothing: Result = { status: 200, body: { transcript: "", language: null } }
  // The stage and the status only: what the provider answers holds the member's words.
  const failed = (stage: string, status: number | string): Result => {
    console.error("[transcribe-audio]", stage, status)
    return nothing
  }
  try {
    const sent = await fetch(`${api}/openai/audio/transcriptions`, { method: "POST", headers, body: form, signal: AbortSignal.timeout(SUBMIT_MS) }), first = await sent.text()
    if (!sent.ok) return failed("submit", sent.status)
    const now = wordsOf(first)
    if (now) return { status: 200, body: { transcript: now, language: null } }
    let batch: unknown
    try { batch = (JSON.parse(first) as Raw).batch_id } catch { /* no batch */ }
    if (typeof batch !== "string" || !/^[\w-]{1,100}$/.test(batch)) return failed("batch", "none")
    for (let i = 0; i < MOST_ASKS && Date.now() < until; i++) {
      await new Promise((done) => setTimeout(done, wait))
      const reply = await fetch(`${api}/results/${batch}`, { headers, signal: AbortSignal.timeout(ASK_MS) }), text = await reply.text()
      let value: unknown
      try { value = JSON.parse(text) } catch { continue }
      const state = stateOf(value)
      let words = wordsOf(value)
      const file = !words && state === "success" && isObject(value) ? theirs(value.url) : null
      if (file) {
        const got = await (await fetch(file, { headers, signal: AbortSignal.timeout(ASK_MS) })).text()
        words = wordsOf(got) || (/^\s*[{[]/.test(got) ? "" : got.trim())
      }
      if (words) return { status: 200, body: { transcript: words, language: null } }
      if (state === "success") return nothing
      if (/error|fail|cancel/.test(state)) return failed("result", state.slice(0, 20))
    }
    return failed("result", "no answer in time")
  } catch (err) {
    return failed("network", err instanceof Error ? err.name : "error")
  }
}
