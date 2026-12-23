// supplement-research — serves ./research.ts, which answers at once; ./work.ts goes on behind it (docs/SUPPLEMENTS_ENGINE.md).
// verify_jwt stays ON (not in NO_JWT). NOT LIVE without SUPPLEMENT_RESEARCH_ENABLED=true and ANTHROPIC_API_KEY. Optional:
// SUPPLEMENT_RESEARCH_MODEL, SUPPLEMENT_RESEARCH_DAILY_MAX, CLINICIAN_ALERT_TO, CLINICAL_URL. No name or barcode is logged.
import { createClient } from "npm:@supabase/supabase-js@2"
import { sendEmail } from "../_shared/email.ts"
import { memberDoor } from "../food-day/http.ts"
import { LIMITS } from "./query.ts"
import { runResearch } from "./research.ts"
import { resolveName } from "./web.ts"
import { type Bank, research } from "./work.ts"

declare const EdgeRuntime: { waitUntil(work: Promise<unknown>): void } | undefined

// The service role: the lookup and the bank belong to no member, and hold nobody's name.
function bank(): Bank {
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } })
  return {
    rpc: (name, args) => admin.rpc(name, args),
    store: async (path, bytes, media) => !(await admin.storage.from("product-images").upload(path, bytes, { contentType: media, upsert: true })).error,
  }
}

Deno.serve(memberDoor("supplement-research", LIMITS.bodyChars, (body, db) =>
  runResearch(body, db, {
    bank,
    later: (work) => typeof EdgeRuntime === "undefined" ? void work : EdgeRuntime.waitUntil(work),
    work: (id, asked, store) => research(id, asked, { bank: store, mail: sendEmail, resolve: resolveName }),
  })))
