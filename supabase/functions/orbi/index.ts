// orbi — serves ./orbi.ts. verify_jwt stays ON (not in NO_JWT). Open for the accounts of ORBI_ANTHROPIC_USER_IDS
// (the owner's own), and with ORBI_OPEN=true for every member who said yes to Claude
// ("choice_required" before that). Otherwise "unavailable": the app keeps the check-in talk. Docs: docs/orbi.md.
import { claudeFor, mayRemember, mayShowKitchen, onAnthropic, orbiCoach } from "../_shared/orbi-anthropic.ts"
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runOrbi } from "./orbi.ts"

Deno.serve(memberDoor("orbi", LIMITS.photoBodyChars, async (body, db, userId) => {
  // Only a photo makes a request big.
  const photo = typeof body === "object" && body !== null && "image" in body && body.image != null
  if (!photo && JSON.stringify(body).length > LIMITS.bodyChars) return { status: 413, body: { error: "too_large" } }
  const [claude, kitchen, memory] = await Promise.all([claudeFor(db, userId), mayShowKitchen(db, userId), mayRemember(db, userId)])
  return runOrbi(body, db, { claude, kitchen, memory, ...orbiCoach(userId), counted: !onAnthropic(userId) })
}))
