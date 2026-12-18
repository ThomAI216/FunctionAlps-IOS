-- 20261218_checkin_note_summaries — the care team's read of the member's daily note ("Tell us about your day").
-- Plan: docs/checkin-note-summary-plan.md. NOT APPLIED until Thomas gives the go (shared CM OS production).
-- Apply the CM OS way: BEGIN … ROLLBACK dry run, then apply, then get_advisors(security), then regenerate the
-- CLINICAL types. Additive only.
--
-- Why its own table, not a column on patient_checkin_moments: members can SELECT and UPDATE their own moment
-- rows, so a column there would be readable and forgeable by the member. This table has NO member policy:
-- clinic staff read it, the service role (the `checkin-note-summarize` sweep) writes it, nobody else.
-- The demo-fence policies are added by the `demo_fence_on_create_table` event trigger; check they exist after apply.
-- Erasure: both foreign keys cascade, so `member_self_erase` (patient row) and a deleted moment take the summary.

create table if not exists public.checkin_note_summaries (
  id            uuid primary key default gen_random_uuid(),
  patient_id    uuid not null references public.patients(id) on delete cascade,
  moment_id     uuid not null unique references public.patient_checkin_moments(id) on delete cascade,
  checkin_date  date not null,
  -- The note it read. A different hash means the member edited the note: the sweep summarises it again.
  note_sha256   text not null,
  -- {"items":[{"topic","text","when","quote"}],"language"} — AI-derived, every item quotes the member verbatim.
  summary       jsonb not null,
  model         text not null,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

comment on table public.checkin_note_summaries is
  'AI-derived (unverified) read of the member''s daily check-in note, for the care team only. Never patient-visible. Source row: moment_id.';

create index if not exists checkin_note_summaries_patient_day on public.checkin_note_summaries (patient_id, checkin_date desc);

alter table public.checkin_note_summaries enable row level security;

drop policy if exists checkin_note_summaries_clinic_staff_read on public.checkin_note_summaries;
create policy checkin_note_summaries_clinic_staff_read on public.checkin_note_summaries
  for select to authenticated
  using (can_access_patient(patient_id));

drop policy if exists service_role_bypass_checkin_note_summaries on public.checkin_note_summaries;
create policy service_role_bypass_checkin_note_summaries on public.checkin_note_summaries
  for all to service_role using (true) with check (true);

revoke all on public.checkin_note_summaries from anon;
revoke insert, update, delete on public.checkin_note_summaries from authenticated;

-- What the sweep needs: evening notes of the last two days with no summary, or one of an older version of the note.
-- SECURITY DEFINER for the service role only; the hash is computed here so the note's bytes are hashed one way.
create or replace function public.checkin_notes_to_summarize(p_limit int default 50)
returns table (moment_id uuid, patient_id uuid, checkin_date date, note text, note_sha256 text)
language sql stable security definer set search_path = public as $$
  select m.id, m.patient_id, m.checkin_date, m.note, encode(sha256(convert_to(m.note, 'UTF8')), 'hex')
  from public.patient_checkin_moments m
  left join public.checkin_note_summaries s on s.moment_id = m.id
  where m.slot = 'evening'
    and m.checkin_date >= current_date - 2
    and length(btrim(coalesce(m.note, ''))) >= 12
    and not public.is_demo_patient(m.patient_id)
    and (s.id is null or s.note_sha256 <> encode(sha256(convert_to(m.note, 'UTF8')), 'hex'))
  order by m.updated_at
  limit greatest(1, least(p_limit, 200));
$$;
revoke all on function public.checkin_notes_to_summarize(int) from public, anon, authenticated;
grant execute on function public.checkin_notes_to_summarize(int) to service_role;

-- Every 15 minutes, only when there is something to read (same shape as push-send-sweep).
do $$ begin perform cron.unschedule('checkin-note-summarize-sweep'); exception when others then null; end $$;
select cron.schedule('checkin-note-summarize-sweep', '*/15 * * * *', $$
  select net.http_post(
    url := 'https://ndojytvvlvlbgtodujkf.supabase.co/functions/v1/checkin-note-summarize',
    headers := jsonb_build_object('Content-Type', 'application/json',
      'x-report-secret', coalesce((select decrypted_secret from vault.decrypted_secrets where name = 'report_secret'), '')),
    body := '{"sweep": true}'::jsonb
  )
  where exists (select 1 from public.checkin_notes_to_summarize(1));
$$);
