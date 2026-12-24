-- A care-plan goal may name the signal it is about, so that Trends can draw it as a line (owner, 2026-12-24).
-- ADDITIVE and IDEMPOTENT: one nullable column with a closed list. No row, right or policy changes: a member still reads only their own
-- active, approved, patient-visible goals (`care_plan_goals_member_self_select`). null = no line is drawn.
-- `target_value` is then in the numbers the member reads: 1 to 10 (stress as tension, low is good), sleep in hours when `target_unit` begins
-- with "h", digestion out of 100. The clinical dashboard sets the column; until it does, no goal is shown.
set local lock_timeout = '5s';

alter table public.care_plan_goals add column if not exists signal text
  constraint care_plan_goals_signal_check check (signal in ('sleep', 'energy', 'focus', 'mood', 'stress', 'digestion'));
comment on column public.care_plan_goals.signal is
  'The check-in signal this goal is about, drawn as a green line on the member''s Trends; null = none.';
notify pgrst, 'reload schema';
