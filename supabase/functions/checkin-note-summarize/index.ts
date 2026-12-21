// checkin-note-summarize — the 15-minute sweep (pg_cron → pg_net, migration 20261218_checkin_note_summaries.sql).
// verify_jwt = false (pg_net sends no JWT; listed in NO_JWT), FAIL-CLOSED on the shared x-report-secret, like push-send.
// Reads what was SAVED (checkin_notes_to_summarize), never what a phone claims, and writes with the service role.
// Logs counts and moment ids only: never a note, never a summary.
import { createClient } from "npm:@supabase/supabase-js@2"
import { summarizeNote, TEXT_MODEL } from "./summarize.ts"

const REPORT_SECRET = Deno.env.get("REPORT_SECRET")
const admin = () => createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } })
const json = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json" } })

type Row = { moment_id: string; patient_id: string; checkin_date: string; note: string; note_sha256: string }

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405)
  if (!REPORT_SECRET || req.headers.get("x-report-secret") !== REPORT_SECRET) return json({ error: "forbidden" }, 403)

  const db = admin()
  const { data, error } = await db.rpc("checkin_notes_to_summarize", { p_limit: 50 })
  if (error) {
    console.error("[checkin-note-summarize] list failed", error.code, error.message)
    return json({ error: "list failed" }, 500)
  }
  const rows = (data ?? []) as Row[]
  let written = 0
  let failed = 0
  for (const row of rows) {
    try {
      const summary = await summarizeNote(row.note)
      const { data: saved, error: upErr } = await db
        .from("checkin_note_summaries")
        .upsert({
          patient_id: row.patient_id,
          moment_id: row.moment_id,
          checkin_date: row.checkin_date,
          note_sha256: row.note_sha256,
          summary,
          model: TEXT_MODEL,
          updated_at: new Date().toISOString(),
        }, { onConflict: "moment_id" })
        .select("id")
      // Zero rows with error null is a failure too (house rule).
      if (upErr || !saved || saved.length === 0) throw new Error(upErr ? `${upErr.code} ${upErr.message}` : "no row written")
      written++
    } catch (err) {
      failed++
      console.error("[checkin-note-summarize] moment", row.moment_id, String(err).slice(0, 200))
    }
  }
  console.log("[checkin-note-summarize] done", JSON.stringify({ found: rows.length, written, failed }))
  return json({ found: rows.length, written, failed })
})
