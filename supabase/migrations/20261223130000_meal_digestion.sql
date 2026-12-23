-- The estimated digestion profile of one meal (owner, 2026-12-23): how long it takes, how protein, carbs and fat arrive, what
-- made it longer or shorter, and what the member's OWN answers say after similar meals. See docs/MEAL_DIGESTION.md.
-- WHAT. Four new functions, one of them for the app: member_meal_digestion(uuid). No table, no column and no row changes.
-- An estimate of an ordinary body's pace from the meal's stored totals: no glucose or insulin value, no forecast, no advice.
-- It returns keys and numbers; the app holds the words.

-- ── Constants ─────────────────────────────────────────────────────────────────────────────────────────────────────────
-- The one place for every number. `kind`: measured = read in the source, fitted = calculated from published means,
-- assumption = chosen by us (the source, if any, only gives the direction). Sources are DOIs unless said otherwise.
create or replace function public._meal_digestion_constants()
returns table (key text, value double precision, kind text, source text)
language sql immutable set search_path = public, pg_temp as $$
  values
    -- Half-emptying time of the stomach, solid food: (52 + 0.10 per kcal) minutes. A straight line through 7 published means.
    ('solid_base_min',      52,    'fitted',     'PMID 2738691; 10.1038/ejcn.2013.78 (rice); 10.1007/s00414-026-03836-8'),
    ('solid_min_per_kcal',  0.10,  'fitted',     'the same 7 means, 150 to 1278 kcal'),
    ('kcal_max',            1300,  'measured',   'largest meal of 10.1007/s00414-026-03836-8; no longer line beyond it'),
    -- The same for a drink: 26.5 min at 100 kcal, 69.5 min at 500 kcal (thin shakes).
    ('drink_base_min',      15.75, 'fitted',     '10.3945/ajcn.115.129064'),
    ('drink_min_per_kcal',  0.1075,'fitted',     '10.3945/ajcn.115.129064'),
    -- Fat beyond its energy: from nothing at 35 % of energy to +15 % at 71 %.
    ('fat_share_from',      0.35,  'assumption', 'line for a high-fat meal in 10.1007/s00414-026-03836-8'),
    ('fat_share_full',      0.71,  'measured',   'the fat meal of 10.1136/gut.35.2.186, slower than carbs at equal energy'),
    ('fat_extra',           0.15,  'assumption', 'direction only: 10.1136/gut.35.2.186, 10.1016/s0031-9384(99)00069-4'),
    -- Fibre: +27 % for 14 g more at equal energy; half of it, a meal log does not tell viscous fibre from other fibre.
    ('fibre_from_g',        2,     'measured',   'the rice meal of 10.1038/ejcn.2013.78'),
    ('fibre_extra_per_g',   0.01,  'assumption', 'half of 10.1038/ejcn.2013.78; mixed results in 10.1017/S0007114512003145'),
    ('fibre_extra_max',     0.14,  'assumption', 'not beyond the 16 g of 10.1038/ejcn.2013.78'),
    -- Share still in the stomach = 2 ^ -((time / half time) ^ shape); "digested" when a tenth is left.
    ('emptying_shape',      1.8,   'fitted',     '69, 24 and 1.2 % left at 1, 2 and 4 h: 10.1111/j.1572-0241.2000.02076.x'),
    ('left_at_end',         0.10,  'assumption', 'the 4 h limit of 10.1111/j.1572-0241.2000.02076.x, used as an end point'),
    ('between_people',      0.245, 'measured',   '1 SD between 319 healthy people: 10.1111/j.1365-2982.2012.01972.x'),
    -- When each curve is highest after a meal of `peak_ref_min` half time (about 600 kcal).
    ('peak_carbs_min',      70,    'fitted',     'middle of 46 to 50 (10.1177/193229680700100513) and 97 (10.1177/1932296820905904)'),
    ('peak_protein_min',    150,   'fitted',     'between 90 (10.3168/jds.2011-4451), 150 and 234 (10.1093/jn/133.5.1308)'),
    ('peak_fat_min',        180,   'measured',   'upper end of 2 to 3 h: 10.1093/ajcn/67.1.31'),
    ('peak_ref_min',        112,   'fitted',     'the solid line at 600 kcal'),
    ('peak_follows',        0.5,   'assumption', 'peaks move with the square root of the half time; direction 10.1079/bjn19890116'),
    ('curve_shape',         4,     'assumption', 'one hump, under 5 % of its height after 2.8 times the peak time'),
    ('curve_min_visible',   0.03,  'assumption', 'the drawing ends when everything is below this'),
    ('curve_max_min',       600,   'assumption', 'the drawing never runs beyond 10 hours'),
    -- Reasons, bands and the member's own answers.
    ('kcal_min',            20,    'assumption', 'under this there is nothing to draw (water, black coffee)'),
    ('small_kcal',          300,   'assumption', 'the light lunch of 10.1016/j.physbeh.2011.11.025 had 305'),
    ('large_kcal',          800,   'assumption', 'the heavy lunch of 10.1016/j.physbeh.2011.11.025 had 922'),
    ('fat_g',               15,    'measured',   'no visible rise after 15 g: 10.1093/ajcn/67.1.31'),
    ('fibre_high_g',        8,     'assumption', 'about a quarter of 30 g a day'),
    ('protein_rich_g',      25,    'assumption', 'none'),
    ('protein_rich_share',  0.20,  'assumption', 'the EU label rule for "high protein" (Regulation 1924/2006, from memory)'),
    ('carbs_share',         0.65,  'measured',   'the line for a high-carbohydrate meal in 10.1007/s00414-026-03836-8'),
    ('carbs_g',             30,    'assumption', 'none'),
    ('dip_from_min',        30,    'measured',   'no difference in the first 30 min: 10.1016/j.physbeh.2011.11.025'),
    ('dip_to_min',          180,   'measured',   'sleepier 2 to 3 h after: 10.1016/s0031-9384(96)00519-7'),
    ('own_min_answers',     4,     'assumption', 'product rule'),
    ('own_days',            365,   'assumption', 'older answers may describe another way of eating')
$$;

-- ── Helpers (not callable from outside) ───────────────────────────────────────────────────────────────────────────────

-- True when every food of the list is a drink. An entry is a name, or an object with `name` and `category`. When in doubt: food.
create or replace function public._meal_is_drink(p_foods jsonb)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(bool_and(
    x.name !~ '(\mand\M|\met\M|&|\+|bowl|cake|gâteau|cookie|biscuit|muffin|\mbars?\M|barre|ice cream|glace|yog|yaourt|powder|poudre|jus de (viande|cuisson|rôti))'
    and x.name !~ '\m(with|avec)\M (?!(oat |almond |soy )?(milk|lait|sugar|sucre|honey|miel|lemon|citron|cream|crème|ice|glaçons)\M)'
    and (lower(x.category) = 'beverages'
      or x.head ~ '(^|[ -])(water|coffee|espresso|cappuccino|latte|americano|tea|milk|juice|smoothie|shake|milkshake|lemonade|soda|cola|coke|kefir|kombucha|beer|wine|cider|cocoa|hot chocolate|broth|drink)s?$'
      or x.head ~ '^(eau|caf[ée]|thé|tisane|infusion|jus|lait|boisson|limonade|sirop|bière|vin|cidre|chocolat chaud|bouillon|kéfir)( |$)')), false)
    from jsonb_array_elements(case when jsonb_typeof(p_foods) = 'array' then p_foods else '[]' end) f
    cross join lateral (select lower(btrim(case jsonb_typeof(f.value) when 'string' then f.value #>> '{}' else f.value ->> 'name' end)) as name,
                               coalesce(f.value ->> 'category', '') as category) n
    cross join lateral (select coalesce(n.name, '') as name, n.category, btrim(split_part(split_part(coalesce(n.name, ''), ',', 1), '(', 1)) as head) x
$$;

-- What the estimate reads from a meal, and the band that makes two meals "similar": same size, same make-up, both food or both drink.
-- No row when the meal has no usable totals.
create or replace function public._meal_digestion_facts(p_meal public.nb_meal_logs)
returns table (kcal double precision, protein double precision, carbs double precision, fat double precision, fibre double precision,
               drink boolean, size text, make_up text)
language sql stable set search_path = public, pg_temp as $$
  with c as (select jsonb_object_agg(k.key, k.value) as v from _meal_digestion_constants() k),
  g as (
    select greatest(coalesce(p_meal.total_protein_g, 0), 0)::float8 as p, greatest(coalesce(p_meal.total_carbs_g, 0), 0)::float8 as c,
           greatest(coalesce(p_meal.total_fat_g, 0), 0)::float8 as f, greatest(coalesce(p_meal.total_fiber_g, 0), 0)::float8 as b),
  e as (select g.*, case when p_meal.total_calories > 0 then p_meal.total_calories::float8 else 4 * g.p + 4 * g.c + 9 * g.f end as k from g)
  select e.k, e.p, e.c, e.f, e.b,
         _meal_is_drink(case when jsonb_typeof(p_meal.confirmed_foods) = 'array' and p_meal.confirmed_foods <> '[]' then p_meal.confirmed_foods
                             when jsonb_typeof(p_meal.resolved_foods) = 'array' and p_meal.resolved_foods <> '[]' then p_meal.resolved_foods
                             else p_meal.ai_identified_foods end),
         case when e.k <= (c.v ->> 'small_kcal')::float8 then 'small' when e.k >= (c.v ->> 'large_kcal')::float8 then 'large' else 'medium' end,
         case when e.f >= (c.v ->> 'fat_g')::float8 and 9 * e.f / e.k >= (c.v ->> 'fat_share_from')::float8 then 'fat_rich'
              when e.c >= (c.v ->> 'carbs_g')::float8 and 4 * e.c / e.k >= (c.v ->> 'carbs_share')::float8 then 'carbs_rich' else 'mixed' end
    from e, c
   where e.k >= (c.v ->> 'kcal_min')::float8 and e.p + e.c + e.f > 0
$$;

-- ── For the app ───────────────────────────────────────────────────────────────────────────────────────────────────────

create or replace function public.member_meal_digestion(p_meal_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id();
  v_meal    public.nb_meal_logs;
  m         record;
  c         jsonb;
  v_half    float8;  -- half-emptying time, minutes
  v_end     float8;  -- until a tenth is left, minutes
  v_move    float8;  -- how much later or earlier than after the reference meal the curves peak
  v_from    numeric;
  v_to      numeric;
  v_curves  jsonb;
  v_reasons jsonb;
  v_own     jsonb;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  -- The same answer for a meal that does not exist and for somebody else's.
  select * into v_meal from nb_meal_logs l where l.id = p_meal_id and l.patient_id = v_patient;
  if not found then raise exception 'meal not found' using errcode = 'P0002'; end if;

  select * into m from _meal_digestion_facts(v_meal);
  if not found then return null; end if;
  select jsonb_object_agg(k.key, k.value) into c from _meal_digestion_constants() k;

  -- Length.
  v_half := case when m.drink then (c ->> 'drink_base_min')::float8 + (c ->> 'drink_min_per_kcal')::float8 * least(m.kcal, (c ->> 'kcal_max')::float8)
                 else (c ->> 'solid_base_min')::float8 + (c ->> 'solid_min_per_kcal')::float8 * least(m.kcal, (c ->> 'kcal_max')::float8) end;
  v_half := v_half
    * (1 + (c ->> 'fat_extra')::float8 * least(1, greatest(0, (9 * m.fat / m.kcal - (c ->> 'fat_share_from')::float8)
                                                             / ((c ->> 'fat_share_full')::float8 - (c ->> 'fat_share_from')::float8))))
    * (1 + least((c ->> 'fibre_extra_max')::float8, (c ->> 'fibre_extra_per_g')::float8 * greatest(0, m.fibre - (c ->> 'fibre_from_g')::float8)));
  v_end := v_half * power(ln(1 / (c ->> 'left_at_end')::float8) / ln(2::float8), 1 / (c ->> 'emptying_shape')::float8);
  v_from := greatest(0.5, round((v_end * (1 - (c ->> 'between_people')::float8) / 30)::numeric) / 2);
  v_to := greatest(v_from + 0.5, round((v_end * (1 + (c ->> 'between_people')::float8) / 30)::numeric) / 2);

  -- Curves: the area under each is in proportion to its grams, the highest point of the three is 1.
  v_move := power(v_half / (c ->> 'peak_ref_min')::float8, (c ->> 'peak_follows')::float8);
  with peaks as (
    select 'protein' as name, m.protein as grams, (c ->> 'peak_protein_min')::float8 * v_move as peak
    union all select 'carbs', m.carbs, (c ->> 'peak_carbs_min')::float8 * v_move
    union all select 'fat', m.fat, (c ->> 'peak_fat_min')::float8 * v_move),
  points as (
    select t.t, p.name, p.grams / p.peak * power(t.t / p.peak, (c ->> 'curve_shape')::float8) * exp((c ->> 'curve_shape')::float8 * (1 - t.t / p.peak)) as h
      from generate_series(0, (c ->> 'curve_max_min')::int, 15) as t(t), peaks p),
  top as (select max(h) as highest from points),
  steps as (
    select t, max(h / top.highest) filter (where name = 'protein') as protein, max(h / top.highest) filter (where name = 'carbs') as carbs,
           max(h / top.highest) filter (where name = 'fat') as fat,
           exp(-ln(2::float8) * power(t / v_half, (c ->> 'emptying_shape')::float8)) as left_over
      from points, top group by t),
  shown as (
    select * from steps
     where t <= (select max(t) from steps where greatest(protein, carbs, fat, left_over) >= (c ->> 'curve_min_visible')::float8))
  select jsonb_build_object(
      'digestion', jsonb_agg(round(left_over::numeric, 3) order by t),
      'curves', jsonb_build_object('protein', jsonb_agg(round(protein::numeric, 3) order by t), 'carbs', jsonb_agg(round(carbs::numeric, 3) order by t),
                                   'fat', jsonb_agg(round(fat::numeric, 3) order by t)))
    into v_curves from shown;

  -- What made it longer, shorter or later: at most three, in this order.
  select coalesce(jsonb_agg(jsonb_build_object('key', r.key, 'value', round(r.value::numeric), 'unit', r.unit) order by r.pos), '[]'::jsonb) into v_reasons
    from (select * from (values
        (1, 'liquid_light', m.kcal, 'kcal', m.drink),
        (2, 'large_meal', m.kcal, 'kcal', m.size = 'large'),
        (3, 'small_meal', m.kcal, 'kcal', m.size = 'small' and not m.drink),
        (4, 'fat_slows', m.fat, 'g', m.make_up = 'fat_rich'),
        (5, 'fibre_high', m.fibre, 'g', m.fibre >= (c ->> 'fibre_high_g')::float8),
        (6, 'protein_rich', m.protein, 'g', m.protein >= (c ->> 'protein_rich_g')::float8 and 4 * m.protein / m.kcal >= (c ->> 'protein_rich_share')::float8),
        (7, 'carbs_early', m.carbs, 'g', m.make_up = 'carbs_rich')) as v(pos, key, value, unit, holds)
      where v.holds order by v.pos limit 3) r;

  -- The member's own answers after similar meals: the last answer of each, this meal left out.
  with answers as (
    select distinct on (r.meal_log_id) coalesce(r.digestion, r.overall) as digestion, r.energy,
           coalesce(r.fullness, 0) >= 5 or 'heavy' = any(coalesce(r.reaction_flags, '{}')) as heavy,
           coalesce(r.fatigue, 0) >= 5 or coalesce(r.reaction_flags, '{}') && array['energy_crash','sleepy'] as sleepy
      from nb_meal_reactions r
      join nb_meal_logs l on l.id = r.meal_log_id and l.patient_id = v_patient
      cross join lateral _meal_digestion_facts(l) o
     where r.patient_id = v_patient and l.id <> v_meal.id
       and l.logged_at > now() - make_interval(days => (c ->> 'own_days')::int)
       and o.drink = m.drink and o.size = m.size and o.make_up = m.make_up
     order by r.meal_log_id, r.reaction_time desc, r.created_at desc),
  counted as (
    select count(*) filter (where energy is not null or digestion is not null) as meals,
           count(energy) as energy, count(*) filter (where energy >= 5) as steady, count(*) filter (where energy < 5) as low,
           count(*) filter (where energy is not null and sleepy) as sleepy,
           count(digestion) as digestion, count(*) filter (where digestion >= 7) as well, count(*) filter (where digestion < 4) as rough,
           count(*) filter (where digestion is not null and heavy) as heavy
      from answers)
  select jsonb_build_object('meals', n.meals, 'size', m.size, 'make_up', m.make_up, 'drink', m.drink,
           'energy', case when n.energy >= (c ->> 'own_min_answers')::int then jsonb_build_object('answered', n.energy, 'steady', n.steady, 'low', n.low, 'sleepy', n.sleepy) end,
           'digestion', case when n.digestion >= (c ->> 'own_min_answers')::int then jsonb_build_object('answered', n.digestion, 'well', n.well, 'rough', n.rough, 'heavy', n.heavy) end)
    into v_own from counted n
   where greatest(n.energy, n.digestion) >= (c ->> 'own_min_answers')::int;

  return jsonb_build_object(
    'estimated', true,
    'basis', case when v_meal.analysis_coverage = 'partial' and v_meal.coverage_resolved_at is null then 'meal_totals_partial' else 'meal_totals' end,
    'hours', jsonb_build_object('from', trim_scale(v_from), 'to', trim_scale(v_to)),
    'drawn_minutes', (round(v_end / 15) * 15)::int,
    'step_minutes', 15,
    'grams', jsonb_build_object('protein', round(m.protein::numeric, 1), 'carbs', round(m.carbs::numeric, 1), 'fat', round(m.fat::numeric, 1)),
    'reasons', v_reasons,
    'possible_dip', case when m.size = 'large' and not m.drink
                         then jsonb_build_object('from_minutes', (c ->> 'dip_from_min')::int, 'to_minutes', (c ->> 'dip_to_min')::int) end,
    'own', v_own) || v_curves;
end $$;

comment on function public.member_meal_digestion(uuid) is 'Estimated digestion profile of one of the caller''s own meals; null without usable totals. docs/MEAL_DIGESTION.md';

-- ── Grants ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Supabase grants every new function to anon and authenticated by default: taken away by name.
revoke all on function public._meal_digestion_constants() from public, anon, authenticated;
revoke all on function public._meal_is_drink(jsonb) from public, anon, authenticated;
revoke all on function public._meal_digestion_facts(public.nb_meal_logs) from public, anon, authenticated;
revoke all on function public.member_meal_digestion(uuid) from public, anon;
grant execute on function public.member_meal_digestion(uuid) to authenticated;

-- Self-check, without a row.
do $$ begin
  assert has_function_privilege('authenticated', 'public.member_meal_digestion(uuid)', 'execute')
     and not has_function_privilege('anon', 'public.member_meal_digestion(uuid)', 'execute')
     and not has_function_privilege('authenticated', 'public._meal_digestion_facts(public.nb_meal_logs)', 'execute'), 'grants';
  assert public._meal_is_drink('["Orange juice"]') and not public._meal_is_drink('["Orange juice", "Croissant"]'), 'drinks';
end $$;
