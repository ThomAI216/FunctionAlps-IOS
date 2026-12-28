// What retry-meal-analysis asks about a row before it spends anything on it. The worker reads with the service role, and a member can write every
// column of their own meal rows: the photo's address, the status, the attempts, the dates. So nothing here trusts the row for WHO it belongs to
// but `patient_id`, the one column row level security checks for them.

/** One photo of THIS member in the meal bucket, or not. `owners` = the folders that are theirs: their login id, and the patient id for the photos
 *  of the first app (docs/audit/app-auth-data.md). A plain path only: no "..", nothing encoded, no address, no other bucket. */
export function ownPhotoPath(path: string, owners: readonly (string | null | undefined)[]): boolean {
  if (path.length > 300 || !/^[A-Za-z0-9_-]+(\/[A-Za-z0-9_-][A-Za-z0-9._-]*)+$/.test(path) || path.includes("..")) return false
  return owners.some((o) => !!o && path.startsWith(`${o}/`))
}

/** At most this many meals of one member in one run (a run a minute). Cannot be got round: it is counted here, on `patient_id`. */
export const MEALS_A_RUN = 3
/** At most this many analysed meals of one member in 24 hours, the same 60 as member_ai_take('meal'). Counted from the rows, so it stops a flood of
 *  new rows and NOT somebody who back-dates `created_at`, deletes the rows or sends the same one again: only a counter they cannot write can. */
export const MEALS_A_DAY = 60
/** How many waiting rows are looked at to fill one run fairly. */
export const DUE_ROWS = 500

/** The first `batch` rows, at most `each` per member, in the order given: a member with hundreds waiting does not make the others wait. */
export function fairShare<T extends { patient_id: string | null }>(rows: readonly T[], batch: number, each: number = MEALS_A_RUN): T[] {
  const taken = new Map<string | null, number>(), out: T[] = []
  for (const row of rows) {
    if (out.length === batch) break
    const n = taken.get(row.patient_id) ?? 0
    if (n >= each) continue
    taken.set(row.patient_id, n + 1)
    out.push(row)
  }
  return out
}
