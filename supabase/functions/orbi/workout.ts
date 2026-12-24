// orbi — today's session in fewer minutes, from its own exercises. Code only: the order, the exercises, the repetitions and the rests stay the
// practice's; sets and then whole blocks are left out, never added or replaced. The written session does not change.
import { num } from "../nutrition-coach/food.ts"
import { isObject, type Raw } from "./input.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"

export type Block = { id: string; exercise: Raw; mode: string; reps: number | null; work_sec: number | null; rest_sec: number; sets: number; seconds: number; pattern: string }
export type Short = { session_id: string; entry_id: string; title: string; at: string | null; minutes: number; full_minutes: number; blocks: { id: string; name: string; name_fr: string; mode: string; reps: number | null; work_sec: number | null; sets: number; full_sets: number }[] }

/** Three seconds a repetition, as the app's own player counts. */
const REP_SECONDS = 3
const lengthOf = (blocks: { sets: number; seconds: number; rest_sec: number }[]) => blocks.reduce((sum, b) => sum + b.sets * (b.seconds + b.rest_sec), 0) - (blocks.at(-1)?.rest_sec ?? 0)

function readBlocks(session: Raw): Block[] {
  return rows(session.blocks).sort((a, b) => (num(a.position) ?? 0) - (num(b.position) ?? 0)).flatMap((b) => {
    const id = uuid(b.id)
    if (!id || !isObject(b.exercise)) return []
    const reps = num(b.reps), work = num(b.work_sec), timed = b.mode === "time"
    return [{ id, exercise: b.exercise, mode: timed ? "time" : "reps", reps, work_sec: work, rest_sec: num(b.rest_sec) ?? 0, sets: Math.max(1, num(b.sets) ?? 1),
      seconds: timed ? work ?? 30 : (reps ?? 10) * REP_SECONDS, pattern: label(b.exercise.pattern, 40) }]
  })
}

/** The blocks that fit in `wanted` seconds. Fewer sets first (never under two while something else can give), then the last blocks whose
 * movement another one already works, then the last ones, then single sets. At least one block stays. Pure. */
export function shorten(all: Block[], wanted: number): Block[] {
  let blocks = all.map((b) => ({ ...b }))
  const fits = () => lengthOf(blocks) <= wanted
  const fewer = (floor: number) => {
    while (!fits()) {
      const most = Math.max(...blocks.map((b) => b.sets))
      if (most <= floor) return
      // The last of the fullest: the first exercises keep their work.
      blocks[blocks.findLastIndex((b) => b.sets === most)].sets -= 1
    }
  }
  fewer(2)
  while (!fits() && blocks.length > 1) {
    const twin = blocks.findLastIndex((b, i) => i > 0 && b.pattern !== "" && blocks.some((o, j) => j < i && o.pattern === b.pattern))
    const out = twin > 0 ? twin : blocks.length - 1
    blocks = blocks.filter((_, i) => i !== out)
  }
  fewer(1)
  return blocks
}

/** Null = no session of the practice's today that can be made shorter. */
export async function shortSession(minutes: number, reads: Reads): Promise<Short | null> {
  const today = rows(await reads.scheduled()).filter((e) => e.status === "sent" && e.scheduled_on === reads.now.date && (num(e.block_count) ?? 0) > 0)
  const entry = today[0], id = uuid(entry?.session_id), entryId = uuid(entry?.id)
  if (!entry || !id || !entryId) return null
  const session = await reads.session(id)
  const all = isObject(session) ? readBlocks(session) : []
  if (!isObject(session) || all.length === 0) return null
  // The practice's own length counts the breath between two exercises: ours is stretched to it.
  const counted = lengthOf(all) / 60, full = Math.round(num(session.est_minutes) || counted), stretch = Math.max(1, full / counted)
  const kept = full <= minutes ? all : shorten(all, minutes * 60 / stretch)
  const length = Math.min(full, Math.max(1, Math.round(lengthOf(kept) / 60 * stretch)))
  return {
    session_id: id, entry_id: entryId, title: label(session.title, 120), at: typeof entry.start_time === "string" ? entry.start_time.slice(0, 5) : null, minutes: length, full_minutes: full,
    blocks: kept.map((b) => ({ id: b.id, name: label(b.exercise.name, 80), name_fr: label(b.exercise.name_fr, 80), mode: b.mode, reps: b.reps, work_sec: b.work_sec, sets: b.sets, full_sets: all.find((a) => a.id === b.id)!.sets })),
  }
}
