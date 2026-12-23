// orbi — serves ./orbi.ts. verify_jwt stays ON (not in NO_JWT). OPEN ONLY for the accounts of ORBI_ANTHROPIC_USER_IDS (the owner's
// own, 2026-12-23): anybody else gets "unavailable", and the app keeps the check-in talk for them. Docs: docs/orbi.md.
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runOrbi } from "./orbi.ts"

Deno.serve(memberDoor("orbi", LIMITS.bodyChars, (body, db, userId) => runOrbi(body, db, { userId })))
