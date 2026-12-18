# Plan: the care team's summary of "Tell us about your day"

Status: **built on branch `claude/vigilant-bohr-ubeb9w` in FunctionAlps-IOS and FunctionAlps-CLINICAL; the migration is APPLIED to CM OS (2026-12-18, Thomas's go; recorded `20261218191815`). The sweep function is not deployed until the IOS branch is merged to `main`.** Slice 1 (the two note cards, 5-minute voice, the words filling
the check-in through `checkin-extract`) is on branch `claude/vigilant-bohr-ubeb9w`.

## What it is

Every saved daily note gets a short structured read for the care team: what the member said about meals, symptoms,
stress and mood, movement, sleep, supplements or medicines mentioned, events, and anything they asked. Each item
carries the **member's own words** it came from. It is shown in CLINICAL beside the note, marked as AI-derived. The
member never sees it, and it never reaches a patient-facing document.

## Facts from the live database (CM OS, read 2026-12-18)

- The note is stored in `patient_checkin_moments.note` (slot `evening`) and again in the day row's gut detail.
- Members can **SELECT and UPDATE** their own `patient_checkin_moments` rows (`checkin_moments_member_self_select`,
  `checkin_moments_member_self_update`, today and yesterday only). A summary column on that table would be readable
  and writable by the member. **So the summary needs its own table.**
- `ai_outputs` is the house table for AI output, but every row needs an `ai_job_id` (NOT NULL), and staff see a row only
  after a lead approves it (`clinic_staff_read_approved_ai_outputs`). That means one approval per member per day.
- CLINICAL already reads the members' check-in notes in one place: the prep page's "In the patient's words" card
  (`lib/consult-page/load-patient-words.ts`, from `patient_daily_checkins.notes`).
- The AI consent text (`docs/legal/texts/ai_analysis.*.md` §1) lists voice-to-text, but not "reads your check-in note to
  fill in your answers and summarise it for your care team".

## Design

### 1. Storage: a new clinician-only table (migration in this repo, date-stamped)

`public.checkin_note_summaries`

| column | type | why |
|---|---|---|
| `id` | uuid pk | |
| `patient_id` | uuid not null → `patients(id)` on delete cascade | erasure removes it with the patient (`member_self_erase`) |
| `moment_id` | uuid not null unique → `patient_checkin_moments(id)` on delete cascade | the source row (provenance rule 1); one summary per note |
| `checkin_date` | date not null | the list in CLINICAL sorts by day |
| `note_sha256` | text not null | the note it read; a different hash = the member edited it, summarise again |
| `summary` | jsonb not null | the shape below |
| `model` | text not null | e.g. `Qwen/Qwen3.8-27B-FP8` |
| `created_at`, `updated_at` | timestamptz | |

RLS: `service_role_bypass_*`; `clinic_staff_read` = `can_access_patient(patient_id)`; the house demo-fence policies.
**No member policy at all** (nothing to read, nothing to write). Writes only from the service role.
Applied the CM OS way: `BEGIN … ROLLBACK` dry run first, then apply, then `get_advisors(security)`, then regenerate the
types in CLINICAL. **Needs your explicit go: shared production.**

### 2. Who writes it: a server sweep, not the phone

New edge function `checkin-note-summarize` (this repo), run by pg_cron every 15 minutes, like `push-send-sweep`:

1. Find evening moments of the last 2 days whose `note` is not empty and has no summary, or one with a different hash.
   At most 50 per run.
2. For each one, send only the note to Qwen 3.8 on Infomaniak (sovereign). No name, no patient id in the prompt.
3. Keep each item only if its quote is really in the note (checked in code, so nothing invented gets through).
4. Upsert on `moment_id`.

Why not the phone after Save: the app can be closed right after Save, an old app version never calls it, and a summary
the member's own session writes could be forged. The sweep reads what was actually saved.

### 3. The summary's shape (care team only, English, quotes kept in the member's language)

```json
{
  "items": [
    { "topic": "meal | symptom | stress_mood | movement | sleep | supplement_medicine | event | question",
      "text": "Bloated about an hour after lunch (pasta).",
      "when": "after lunch",
      "quote": "j'étais ballonnée une heure après les pâtes" }
  ],
  "language": "fr"
}
```

Rules in the prompt and in code: only what the member said, no interpretation, no diagnosis, no advice, no scoring.
Every item has a verbatim quote. Up to 12 items. An empty note or small talk gives `items: []`.

### 4. Where the care team sees it (CLINICAL, its own branch and gates)

- **Prep page, "In the patient's words"**: under each check-in note, the items as small rows by topic, with the label
  **"AI-derived from the member's note · unverified"** (provenance rule 2). The note itself stays the main text.
- **App-patient detail** (`components/app-patients/app-patient-detail.tsx`): the same rows in the check-in table.
- Later, once it has been used: a 14-day roll-up by topic ("bloating mentioned on 5 of 14 days"). This counts
  mentions; it does not interpret them.

### 5. Before it goes live

- **The AI consent text** gets one line in §1 (EN + FR): the app reads your check-in note, on Infomaniak, to fill in
  your answers and to summarise it for your care team. This is your text and your lawyer's, not mine.
- `delete-account` / `member_self_erase`: covered by the cascade. Check it on a demo patient's dry run.
- Cost: one short Qwen call per saved note, plus one more if it is edited.

## What was built (2026-12-18)

- **FunctionAlps-IOS:** `supabase/migrations/20261218_checkin_note_summaries.sql` (table, policies, the SECURITY
  DEFINER `checkin_notes_to_summarize()`, the pg_cron job); `supabase/functions/checkin-note-summarize/` (+ tests,
  in the edge-functions CI and in `NO_JWT`). Dry run on CM OS inside a rolled-back transaction: 9 columns, the
  policies (the demo fence added by its event trigger), the function and the cron job all created; nothing kept.
- **FunctionAlps-CLINICAL:** the prep page's "In the patient's words" reads the moment note and shows the read under
  it (`lib/consult-page/load-patient-words.ts`, `patient-words.ts`, `patient-words-card.tsx`), tests, wiki, dev-map.
- **Found on the way:** the iOS note is stored on `patient_checkin_moments.note`, never on
  `patient_daily_checkins.notes`, and no CLINICAL surface read it, so app members' daily notes were invisible to the
  care team. On 2026-12-18, 74 of the 81 day-row notes belonged to the six demo patients; the other 7 were one real
  patient's, from an older client. Fixed by the same CLINICAL change.
- **Not done:** the app-patient detail page (`components/app-patients/app-patient-detail.tsx`) is not imported
  anywhere, so it got nothing. The 14-day roll-up waits, as planned.

## Steps, in order

1. ✅ This repo: migration file + `checkin-note-summarize` (+ tests) + the pg_cron schedule in the migration. Merge to
   `main` deploys the function. Migration applied 2026-12-18 on your go.
2. ✅ CLINICAL: the loader reads `checkin_note_summaries`, the prep page shows the items with the AI-derived label;
   tests; wiki (`data/tables.md`, the flow page, `function-db-map`), `dev-map`.
3. You: the consent line; then try it on your own account and look at the prep page.

## Choices to make (recommended first)

1. **Storage:** new clinician-only table (recommended) · or `ai_outputs`, with a lead approving every summary.
2. **Trigger:** server sweep every 15 minutes (recommended) · or the phone after Save.
3. **Where first:** prep page + app-patient detail (recommended) · or also the 14-day roll-up now.

## After the apply (2026-12-18)

- Live: the table, policies (staff read, service role, demo fence), `checkin_notes_to_summarize()` (service role
  only) and the cron job `checkin-note-summarize-sweep` (every 15 minutes, active). Security advisor: nothing on these.
- **Until IOS is merged**, the cron calls a function that is not deployed yet. It only calls when a note is waiting
  (none today: no member has saved a moment note yet), and a 404 changes nothing; the first run after the deploy
  catches up on the last two days.
- CLINICAL's `lib/types/database.ts` was **not** regenerated: the live schema is ≈4,900 lines ahead of it (other
  work), and the regenerated file breaks `tsc` in `lib/consult-workplace/report-email.ts` and
  `lib/recipes/service.ts`. The new reader does not need it (untyped admin client). Whoever owns those files
  regenerates and fixes them together.
