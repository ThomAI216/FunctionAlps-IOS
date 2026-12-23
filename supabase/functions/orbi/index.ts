// orbi — serves ./orbi.ts. verify_jwt stays ON (not in NO_JWT). Open for the accounts of ORBI_ANTHROPIC_USER_IDS
// (the owner's own), and with ORBI_OPEN=true for every member who said yes to Claude
// ("choice_required" before that). Otherwise "unavailable": the app keeps the check-in talk. Docs: docs/orbi.md.
import { claudeFor, onAnthropic } from "../_shared/orbi-anthropic.ts"
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runOrbi } from "./orbi.ts"

Deno.serve(memberDoor("orbi", LIMITS.bodyChars, async (body, db, userId) =>
  runOrbi(body, db, { claude: await claudeFor(db, userId), counted: !onAnthropic(userId) })))
