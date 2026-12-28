// Deployed by CI from FunctionAlps-IOS (first CLI deploy 2026-09-14; the D7 provenance columns ship with it).
// wearable-ingest — authenticated MEMBER endpoint for DEVICE-submitted samples.
//
// The native iOS app reads Apple Health locally (HealthKitReader) and POSTs a batch of
// already-normalised rows here: the raw submission is stored verbatim (own the bytes), then the
// rows are upserted on their natural keys (an idempotent re-sync is safe). RLS member policies on
// the wearable tables are SELECT-only, so the phone cannot write directly — this function verifies
// the caller (resolvePatientId) and writes with the service-role client, like thryve-webhook.
//
// Body: { daily?: DailyIn[], epoch?: EpochIn[], connection?: "connected" | "disconnected" }
//   • daily/epoch — data_source_id defaults to the Apple Health sentinel 1000001; data_type_id
//     is the CM OS wearable CATALOGUE id (Steps 1000, …, SDNN 3112) so `wearable_daily_labeled`
//     labels the rows; workouts travel as id 0 + data_type_name "workout" epochs.
//     Provenance (D7, 2026-09-14): optional source_record_id (HealthKit object UUID), source_device_id
//     (the writing app's bundle id), source_resource_type, source_modified_at land in the columns of the
//     same name; normalization_version is stamped, source_connection_id is null (no vendor account).
//   • connection — records "Apple Health on this phone" in `wearable_connections` (upsert on
//     patient_id + data_source_id, the same row shape thryve-webhook writes). A body with only
//     `connection` is valid: connecting a phone with no health data yet is still a connection.
//
// Source of truth for this function: FunctionAlps-IOS/supabase/functions/wearable-ingest/index.ts
// (single file — the two helpers are inlined so the MCP deploy needs no relative imports).
// Deploy: Supabase MCP `deploy_edge_function` (verify_jwt = true).
import "jsr:@supabase/functions-js/edge-runtime.d.ts"
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2"

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
}
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } })

const APPLE_HEALTH_SOURCE_ID = 1000001
const APPLE_HEALTH_SOURCE_NAME = "apple_health"
/** Keep in step with `_shared/wearables/core.ts` NORMALIZATION_VERSION (this file stays import-free for the MCP deploy). */
const NORMALIZATION_VERSION = "2026.09.14"

// How much one phone may send. The app (Swift, WearableService) sends 30 days the first time and, later, everything since three days before its
// last sync, in ONE request: at most 26 daily rows a day (15 quantities, 11 of a night) and one row per workout, about 350 bytes each. So a first
// sync is about 900 rows and 0.3 MB, and a phone that comes back after a year 10,000 rows and 3.5 MB. The app cannot cut a request in pieces, and one
// that is refused comes back larger the next day: hence limits far above that.
const MAX_BYTES = 8 * 1024 * 1024
const MAX_ROWS = 20_000
/** The submission is kept word for word up to this size and this often a day; beyond, only how much it held. The rows themselves are always written. */
const WHOLE_BYTES = 1024 * 1024
const WHOLE_A_DAY = 200
/** Health wakes the app when it has something new, so a busy day is a few hundred syncs. Refused, a day is sent again with the next one. */
const SYNCS_A_DAY = 1000
const UPSERT_ROWS = 1000

/** The body, or null as soon as it is over `max` (as `readCapped` in _shared/wearables/core.ts; this file stays import-free). */
async function readCapped(req: Request, max: number): Promise<string | null> {
  if (Number(req.headers.get("content-length") ?? 0) > max) return null
  const decoder = new TextDecoder()
  let size = 0, out = ""
  for await (const part of req.body ?? []) {
    size += part.length
    if (size > max) return null
    out += decoder.decode(part, { stream: true })
  }
  return out + decoder.decode()
}

type ProvenanceIn = {
  source_record_id?: string | null
  source_device_id?: string | null
  source_resource_type?: string | null
  source_modified_at?: string | null
}

type DailyIn = ProvenanceIn & {
  day: string
  data_type_name: string
  value?: number | null
  value_text?: string | null
  value_type?: string | null
  timezone_offset?: number | null
  details?: Record<string, unknown> | null
  recorded_at?: string | null
  data_source_id?: number
  data_type_id?: number
}
type EpochIn = ProvenanceIn & {
  start_ts: string
  end_ts?: string | null
  data_type_name: string
  value?: number | null
  value_text?: string | null
  value_type?: string | null
  timezone_offset?: number | null
  details?: Record<string, unknown> | null
  data_source_id?: number
  data_type_id?: number
}
type ConnectionIn = "connected" | "disconnected"

function num(v: unknown): number | null {
  const n = typeof v === "number" ? v : typeof v === "string" ? Number(v) : NaN
  return Number.isFinite(n) ? n : null
}

function text(v: unknown): string | null {
  return typeof v === "string" && v.length > 0 ? v : null
}

/** The provenance columns shared by wearable_daily / wearable_epoch (all nullable; the phone has no vendor connection). */
function provenance(p: ProvenanceIn) {
  return {
    source_connection_id: null,
    source_resource_type: text(p.source_resource_type),
    source_record_id: text(p.source_record_id),
    source_device_id: text(p.source_device_id),
    source_modified_at: text(p.source_modified_at),
    normalization_version: NORMALIZATION_VERSION,
  }
}

function createServiceRoleClient(): SupabaseClient {
  return createClient(SUPABASE_URL, SERVICE_ROLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } })
}

/** The caller's patient id from the bearer JWT, or null. */
async function resolvePatientId(req: Request, db: SupabaseClient): Promise<string | null> {
  const authHeader = req.headers.get("Authorization")
  if (!authHeader?.startsWith("Bearer ")) return null
  const token = authHeader.slice("Bearer ".length)
  const { data: { user }, error: authError } = await db.auth.getUser(token)
  if (authError || !user) return null
  const { data, error } = await db.from("patients").select("id").eq("auth_user_id", user.id).maybeSingle()
  if (error) return null
  return data?.id ?? null
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS })
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405)

  const db = createServiceRoleClient()
  const patientId = await resolvePatientId(req, db)
  if (!patientId) return json({ error: "Unauthorized" }, 401)

  const sent = await readCapped(req, MAX_BYTES)
  if (sent === null) return json({ error: "too_large" }, 413)
  let body: { daily?: DailyIn[]; epoch?: EpochIn[]; connection?: ConnectionIn }
  try {
    body = JSON.parse(sent) ?? {}
  } catch {
    return json({ error: "Invalid JSON" }, 400)
  }

  const dailyIn = Array.isArray(body.daily) ? body.daily : []
  const epochIn = Array.isArray(body.epoch) ? body.epoch : []
  if (dailyIn.length + epochIn.length > MAX_ROWS) return json({ error: "too_large" }, 413)
  const connection: ConnectionIn | null =
    body.connection === "connected" || body.connection === "disconnected" ? body.connection : null
  if (!dailyIn.length && !epochIn.length && !connection) {
    return json({ error: "Nothing to ingest: provide daily[] and/or epoch[] (or connection)" }, 400)
  }

  try {
    let rawEventId: string | null = null
    let dailyCount = 0
    let epochCount = 0

    if (dailyIn.length || epochIn.length) {
      // Counted from the table only this side writes. A count that cannot be read is no reason to lose a day.
      const { count } = await db
        .from("wearable_raw_events")
        .select("id", { count: "exact", head: true })
        .eq("patient_id", patientId)
        .eq("provider", "apple_health")
        .gte("received_at", new Date(Date.now() - 86_400_000).toISOString())
      if ((count ?? 0) >= SYNCS_A_DAY) return json({ error: "daily_limit" }, 429)
      const whole = sent.length <= WHOLE_BYTES && (count ?? 0) < WHOLE_A_DAY

      // 1) The raw submission, verbatim (or its size, see WHOLE_BYTES).
      const { data: rawRow, error: rawErr } = await db
        .from("wearable_raw_events")
        .insert({
          patient_id: patientId,
          provider: "apple_health",
          kind: "native_healthkit",
          payload: whole ? { daily: dailyIn, epoch: epochIn } : { not_kept: true, daily: dailyIn.length, epoch: epochIn.length },
        })
        .select("id")
        .single()
      if (rawErr) throw new Error(`raw insert: ${rawErr.message}`)
      rawEventId = rawRow?.id ?? null

      // 2) Normalise → upsert. Malformed rows are skipped, not fatal.
      const dailyRows = dailyIn
        .filter((d) => d?.day && d?.data_type_name)
        .map((d) => ({
          patient_id: patientId,
          data_source_id: d.data_source_id ?? APPLE_HEALTH_SOURCE_ID,
          day: d.day,
          data_type_id: d.data_type_id ?? 0,
          data_type_name: d.data_type_name,
          value: num(d.value),
          value_text: d.value_text ?? null,
          value_type: d.value_type ?? null,
          timezone_offset: d.timezone_offset ?? null,
          details: d.details ?? null,
          raw_event_id: rawEventId,
          recorded_at: d.recorded_at ?? null,
          ...provenance(d),
        }))

      const epochRows = epochIn
        .filter((e) => e?.start_ts && e?.data_type_name)
        .map((e) => ({
          patient_id: patientId,
          data_source_id: e.data_source_id ?? APPLE_HEALTH_SOURCE_ID,
          data_type_id: e.data_type_id ?? 0,
          data_type_name: e.data_type_name,
          value: num(e.value),
          value_text: e.value_text ?? null,
          value_type: e.value_type ?? null,
          start_ts: e.start_ts,
          end_ts: e.end_ts ?? null,
          timezone_offset: e.timezone_offset ?? null,
          details: e.details ?? null,
          raw_event_id: rawEventId,
          ...provenance(e),
        }))

      for (let i = 0; i < epochRows.length; i += UPSERT_ROWS) {
        const { error: e } = await db
          .from("wearable_epoch")
          .upsert(epochRows.slice(i, i + UPSERT_ROWS), { onConflict: "patient_id,data_source_id,data_type_id,start_ts" })
        if (e) throw new Error(`epoch upsert: ${e.message}`)
      }
      for (let i = 0; i < dailyRows.length; i += UPSERT_ROWS) {
        const { error: e } = await db
          .from("wearable_daily")
          .upsert(dailyRows.slice(i, i + UPSERT_ROWS), { onConflict: "patient_id,data_source_id,day,data_type_id" })
        if (e) throw new Error(`daily upsert: ${e.message}`)
      }
      dailyCount = dailyRows.length
      epochCount = epochRows.length
    }

    // 3) The connection itself (explicit state from the phone, or implied by accepted rows).
    const state: ConnectionIn | null = connection ?? (dailyCount + epochCount > 0 ? "connected" : null)
    if (state) {
      const now = new Date().toISOString()
      const row: Record<string, unknown> = {
        patient_id: patientId,
        data_source_id: APPLE_HEALTH_SOURCE_ID,
        data_source_name: APPLE_HEALTH_SOURCE_NAME,
        status: state,
        updated_at: now,
      }
      if (state === "connected") row.connected_at = now
      else row.disconnected_at = now
      const { error: e } = await db.from("wearable_connections").upsert(row, { onConflict: "patient_id,data_source_id" })
      if (e) throw new Error(`connection upsert: ${e.message}`)
    }

    return json({ ok: true, raw_event_id: rawEventId, daily: dailyCount, epoch: epochCount, connection: state })
  } catch (e) {
    console.error("[wearable-ingest]", String(e))
    return json({ error: "Could not ingest wearable data" }, 500)
  }
})
