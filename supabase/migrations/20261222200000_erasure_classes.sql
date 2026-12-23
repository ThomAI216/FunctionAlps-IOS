-- Twelve tables linked to a member have no erasure class, and `member_self_erase` refuses every account deletion
-- while one is missing (it fails closed on purpose: somebody must decide delete or keep). Found live on 2026-12-22.
-- APPLIED on 2026-12-23, on the owner's yes (what is deleted and what is kept is their decision). The rule is the one of
-- 20261113_member_self_erase_v2: written or decided by the care team -> clinical_file (kept, without identity);
-- produced by the member in the app, AI caches, logs, delivery plumbing -> operational (deleted).
insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
select t, 'patient_id', k, why, 'migration 20261222200000_erasure_classes', now() from (values
  ('checkin_note_summaries',   'operational',   'AI summary of the member''s own check-in note'),
  ('training_session_runs',    'operational',   'What the member did and said in the app'),
  ('member_item_views',        'operational',   'What the member opened'),
  ('report_links',             'operational',   'Delivery plumbing: links and opens'),
  ('demo_visitor_events',      'operational',   'Demo log'),
  ('training_sessions',        'clinical_file', 'Workout written by the practice'),
  ('training_calendar_entries','clinical_file', 'Workout scheduled by the practice'),
  ('intake_section_reviews',   'clinical_file', 'Practitioner review of the intake'),
  ('battle_plans',             'clinical_file', 'Practitioner consultation plan'),
  ('battle_plan_ticks',        'clinical_file', 'Practitioner consultation plan'),
  ('care_plan_validations',    'clinical_file', 'Practitioner decision on the care plan'),
  ('care_plan_card_summaries', 'clinical_file', 'Care plan text validated by the practitioner')
) v(t, k, why)
where to_regclass('public.' || t) is not null
on conflict (table_name) do nothing;
