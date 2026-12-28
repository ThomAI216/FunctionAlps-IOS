// wearable-vendor-webhook — PUBLIC (verify_jwt off; the vendor authenticates by signature / token in the
// adapter). Path: /wearable-vendor-webhook/<vendor>. GET = verification handshake where a vendor uses one;
// POST = events. The body is read ONCE as bytes, up to the vendor's limit (413 above it); a body about a member we
// know is stored verbatim once, one about nobody is not; each event
// gets a receipt (vendor event id, else body hash) so a redelivery is ACKed and skipped; rows a vendor
// pushes are persisted, everything else becomes a queued pull. Answers fast, never calls the vendor here.
// An UNVERIFIED event (Withings signs nothing; see withings.ts) can only do one thing: queue a short pull.
import "jsr:@supabase/functions-js/edge-runtime.d.ts"
import { type AccountRow, WEBHOOK_BODY_BYTES, addDays, audit, cancelJobs, deleteVendorRecord, enqueue, isLive, localDay, markAccount, persistRows, readCapped, receiptKey, recordReceipt, serviceClient, sha256Hex, storeRaw, upsertConnection } from "../_shared/wearables/core.ts"
import { adapter } from "../_shared/wearables/registry.ts"
import { errorSummary, log, timer } from "../_shared/wearables/log.ts"

const FN = "wearable-vendor-webhook"
/** How far back an unverified event may ask, in days: the weekly reconcile's window. Whatever is older was pulled already or comes with that. */
const UNVERIFIED_DAYS = 14

Deno.serve(async (req) => {
  const t = timer()
  const url = new URL(req.url)
  const vendorKey = url.pathname.split("/").filter(Boolean).pop()
  const a = adapter(vendorKey)
  if (!a) return new Response("unknown vendor", { status: 404 })

  if (req.method === "GET" || req.method === "HEAD") {
    const r = a.challengeResponse?.(url, "")
    return r ?? new Response("ok", { status: 200 })
  }
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 })
  try { a.admit?.(url) }
  catch (e) {
    log("warn", "webhook.rejected", { fn: FN, vendor: a.key, ...errorSummary(e) })
    return new Response("invalid token", { status: 401 })
  }
  const bytes = await readCapped(req, a.maxBodyBytes ?? WEBHOOK_BODY_BYTES)
  if (!bytes) {
    log("warn", "webhook.too_large", { fn: FN, vendor: a.key })
    return new Response("too large", { status: 413 })
  }
  const rawBody = bytes.length ? new TextDecoder().decode(bytes) : ""

  let events
  try {
    events = await a.parseWebhook(req, rawBody, url)
  } catch (e) {
    log("warn", "webhook.rejected", { fn: FN, vendor: a.key, ...errorSummary(e) })
    return new Response("invalid signature", { status: 401 })
  }
  if (events === "challenge") return a.challengeResponse?.(url, rawBody) ?? new Response("ok")

  const db = serviceClient()
  let parsed: unknown = rawBody
  try { parsed = JSON.parse(rawBody) } catch { /* keep text */ }
  const bodyHash = await sha256Hex(bytes)
  let rawId: string | null = null
  let accepted = 0, duplicates = 0, unknown = 0

  for (const [i, ev] of events.entries()) {
    const key = receiptKey(ev, bodyHash, i)
    const { data: account } = await db.from("wearable_vendor_accounts").select("*").eq("vendor", a.key).eq("vendor_user_id", ev.vendorUserId).maybeSingle()
    const acc = account as AccountRow | null
    if (!acc) { unknown++; log("info", "webhook.no_account", { fn: FN, vendor: a.key, kind: ev.kind }); continue }
    if (ev.unverified) {
      // Not stored, no receipt (a forged one would swallow the real event), nothing revoked or removed. An account whose notifications come to the
      // address with our token has no business at the open one.
      const ignored = !isLive(acc) || !!acc.meta?.notify_key
      log("info", "webhook.unverified", { fn: FN, vendor: a.key, account: acc.id, kind: ev.kind, ignored })
      if (ignored) continue
      const today = localDay(new Date()), oldest = addDays(today, -UNVERIFIED_DAYS)
      const asked = ev.windowStart ?? addDays(today, -3), start = asked < oldest ? oldest : asked > today ? today : asked
      await enqueue(db, { patientId: acc.patient_id, vendor: a.key, vendorUserId: ev.vendorUserId, kind: ev.kind, syncKind: "notification", windowStart: start, windowEnd: today, priority: 3, accountId: acc.id, dedupeKey: `notification:${acc.id}:${start}:${today}` })
      continue
    }
    if (rawId === null) rawId = await storeRaw(db, acc.patient_id, a.key, "vendor_webhook", parsed, { vendorUserId: ev.vendorUserId, payloadHash: bodyHash, vendorEventId: ev.eventId ?? null })
    if (!(await recordReceipt(db, a.key, key, bodyHash, ev.eventId ?? null, rawId))) { duplicates++; continue }
    accepted++
    await markAccount(db, acc.id, { last_webhook_at: new Date().toISOString() })
    if (ev.revoked) {
      await markAccount(db, acc.id, { status: "revoked", revoked_at: new Date().toISOString(), access_token_enc: null, refresh_token_enc: null, token_expires_at: null, reconnect_required: true, last_error_code: "revoked_by_vendor" })
      await upsertConnection(db, acc.patient_id, a.key, false)
      await cancelJobs(db, acc.patient_id, a.key, "revoked_by_vendor")
      await audit(db, { patientId: acc.patient_id, vendor: a.key, accountId: acc.id, action: "revoke_by_vendor", actor: "vendor" })
      continue
    }
    if (ev.deleted && ev.resourceId) {
      // A signed vendor tombstone (WHOOP `*.deleted`): remove the rows stored from that one record; nothing to pull.
      try {
        const removed = await deleteVendorRecord(db, acc.patient_id, a.key, ev.resourceId, ev.resourceType ?? null)
        await audit(db, { patientId: acc.patient_id, vendor: a.key, accountId: acc.id, action: "vendor_record_deleted", actor: "vendor", details: { kind: ev.kind, resource_type: ev.resourceType ?? null, ...removed } })
      } catch (e) { log("error", "webhook.delete_failed", { fn: FN, vendor: a.key, account: acc.id, ...errorSummary(e) }) }
      continue
    }
    if (ev.rows) {
      try { await persistRows(db, acc.patient_id, a.key, ev.rows, rawId, acc.id) } catch (e) { log("error", "webhook.persist_failed", { fn: FN, vendor: a.key, account: acc.id, ...errorSummary(e) }) }
    }
    const today = localDay(new Date())
    const start = ev.windowStart ?? addDays(today, -3), end = ev.windowEnd ?? today
    await enqueue(db, { patientId: acc.patient_id, vendor: a.key, vendorUserId: ev.vendorUserId, kind: ev.kind, syncKind: ev.rows ? "push" : "notification", windowStart: start, windowEnd: end, rawEventId: rawId, priority: 3, accountId: acc.id, dedupeKey: `notification:${acc.id}:${start}:${end}` })
  }
  log("info", "webhook.ok", { fn: FN, vendor: a.key, events: events.length, accepted, duplicates, unknown, ms: t() })
  // Google's subscriber contract asks for 204 with no body. Polar and Withings document "200 OK" for the creation
  // ping / notifications, so everyone else gets an explicit 200 rather than relying on "any 2xx".
  if (a.key === "google") return new Response(null, { status: 204 })
  return new Response("ok", { status: 200, headers: { "Content-Type": "text/plain" } })
})
