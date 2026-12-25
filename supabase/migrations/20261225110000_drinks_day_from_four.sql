-- A drink at 00:24 is of the evening before (owner, 2026-12-25): the day of a drink runs from 04:00 to 04:00. Contract: docs/FOOD_LIFE.md, "Drinks".
--
-- The PHONE says a drink's day (p_day), for reading and for writing, and _drink_day has always taken it as it is when it is at most a day from the clock: so no function changes. The app that knows
-- the rule sends the evening before; an older app goes on as it was, and its night drinks stay readable under the new day, at the left edge of the line.
-- What is left is what was written before: those rows move to the evening they belong to. member_drinks.day only: neither the time, nor the amounts, nor what a check-in already counts.
--
-- ADDITIVE in effect and IDEMPOTENT (a moved row no longer fits the condition). APPLIED live 2026-12-25, once version 108 was out: in ONE transaction, after a dry run that ends in ROLLBACK, together with the app that follows the rule or after it:
-- before it, an older app shows them under "Yesterday". Run it again later if older apps wrote more.
-- Water that a check-in has already counted (counted_ml > 0) stays where it was counted, or that day's total would no longer be the sum of its glasses.
set local lock_timeout = '5s';

update public.member_drinks m set day = m.day - 1
 where extract(hour from m.taken_at at time zone public.patient_timezone(m.patient_id)) < 4
   and m.day = (m.taken_at at time zone public.patient_timezone(m.patient_id))::date
   and m.counted_ml = 0;

comment on column public.member_drinks.day is
  'The day the drink belongs to, as the phone says it: from 04:00 to 04:00 the next morning since 2026-12-25 (a glass at 00:24 is of the evening before). Older apps wrote the calendar day.';
