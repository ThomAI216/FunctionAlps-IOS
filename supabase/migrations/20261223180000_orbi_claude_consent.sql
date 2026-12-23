-- "Orbi with Claude": the member's own choice, and a day's count for Orbi (owner, 2026-12-23: "ouvre ça à tout le monde").
--
-- ADDITIVE and IDEMPOTENT: two consent texts (DRAFT: record_consent refuses a draft, so nobody can be asked or opened by this file), two new
-- functions, and one more name in member_ai_take. OPENING is a separate step, on the owner's approval of the text: review_status = 'approved'
-- on both rows, then the secret ORBI_OPEN=true. Text source: docs/legal/drafts/orbi_claude.md.
set local lock_timeout = '5s';

insert into public.consent_definitions (consent_key, version, locale, title, summary, body_md, required, display_order, legal_basis, review_status, effective_from, basis, doc_kind)
select 'orbi_claude', 'v1', t.locale, t.title, t.summary, t.body, false, 240,
       'Explicit consent (revFADP art. 6(6)-(7), art. 17(1)(a); GDPR art. 9(2)(a), 49(1)(a)) to send health data to Anthropic, United States, for Orbi.',
       'draft_pending_legal_review', now(), 'optional_consent', 'feature_consent'
from (values
('fr', 'Orbi avec Claude', 'Pour mieux vous comprendre, Orbi utilise Claude, une IA d’Anthropic, aux États-Unis. Il a besoin de votre accord, et vous pouvez changer d’avis.',
$t$**Ce qui est envoyé.** Ce que vous dites ou écrivez à Orbi, vos réponses de bilan, vos repas, boissons, compléments, actions et votre journée, quand c’est utile à votre demande, et les photos de menus ou de repas que vous lui donnez. Ce sont des données de santé.

**Ce qui n’est pas joint.** Votre nom, votre adresse électronique, votre date de naissance et votre numéro de dossier. Vos propres mots ou une photo peuvent quand même vous identifier : ces données ne sont donc pas anonymes. Évitez d’y mettre des noms.

**Où, et combien de temps.** Chez Anthropic, aux États-Unis, conservées jusqu’à 30 jours, puis supprimées. Elles ne servent pas à entraîner ses modèles.

**Une exception que vous décidez.** Sans votre accord, vos données de santé ne vont pas chez Anthropic, comme l’explique « Comment l’IA est utilisée ».

**Si vous préférez ne pas l’utiliser.** Vous gardez l’application et le bilan par la voix, analysé en Suisse. Vous pouvez accepter ou retirer votre accord à tout moment, dans vos consentements.

**Orbi n’est pas un professionnel de santé.** Il ne pose pas de diagnostic et ne propose pas de traitement.$t$),
('en', 'Orbi with Claude', 'To understand you better, Orbi uses Claude, an AI made by Anthropic, in the United States. He needs your agreement, and you can change your mind.',
$t$**What is sent.** What you say or write to Orbi, your check-in answers, your meals, drinks, supplements, actions and your day, when your request needs them, and the photos of menus or meals you give him. This is health data.

**What is not attached.** Your name, email address, date of birth and file number. Your own words or a photo can still identify you, so this data is not anonymous. Please leave names out.

**Where, and for how long.** With Anthropic, in the United States, kept for up to 30 days, then deleted. It is not used to train its models.

**An exception you decide.** Without your agreement your health data does not go to Anthropic, as “How AI is used” explains.

**If you would rather not use him.** You keep the app and the spoken check-in, read in Switzerland. You can agree, or take your agreement back, at any time in your consents.

**Orbi is not a health professional.** He makes no diagnosis and suggests no treatment.$t$)
) t(locale, title, summary, body)
where not exists (select 1 from public.consent_definitions d where d.consent_key = 'orbi_claude' and d.version = 'v1' and d.locale = t.locale);

create or replace function public.member_has_orbi_claude_consent()
returns boolean language sql stable security definer set search_path to 'public', 'pg_temp' as $$
  select exists (
    select 1 from nb_app_consents c
     where c.patient_id = current_member_patient_id() and c.consent_type = 'orbi_claude' and c.granted is true and c.revoked_at is null
       and c.version in (select d.version from consent_definitions d where d.consent_key = 'orbi_claude' and d.superseded_at is null and d.review_status = 'approved')
  );
$$;

-- `decided` = a yes or a no to this very version, a withdrawal included: the app then does not ask again.
create or replace function public.member_orbi_consent(p_locale text default 'en')
returns table (consent_key text, version text, locale text, title text, summary text, body_md text, content_hash text, accepted boolean, decided boolean)
language sql stable security definer set search_path to 'public', 'pg_temp' as $$
  select d.consent_key, d.version, d.locale, d.title, d.summary, d.body_md, d.content_hash,
         exists (select 1 from nb_app_consents c where c.patient_id = current_member_patient_id() and c.consent_type = d.consent_key and c.version = d.version and c.granted is true and c.revoked_at is null),
         exists (select 1 from nb_app_consents c where c.patient_id = current_member_patient_id() and c.consent_type = d.consent_key and c.version = d.version)
    from consent_definitions d
   where d.consent_key = 'orbi_claude' and d.superseded_at is null and d.review_status = 'approved' and d.locale in (p_locale, 'en') and current_member_patient_id() is not null
   order by (d.locale = p_locale) desc, d.effective_from desc
   limit 1;
$$;

-- As it was live on 2026-12-23, plus 'orbi': 60 a day for a member.
CREATE OR REPLACE FUNCTION public.member_ai_take(p_feature text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_patient uuid; v_day date := (now() at time zone 'Europe/Zurich')::date;
  v_limit int := case p_feature when 'coach' then 30 when 'talk' then 20 when 'menu' then 10 when 'supplement' then 15
                                    when 'supplement_web' then 5 when 'kitchen' then 6 when 'recipe' then 6 when 'orbi' then 60 end;
begin
  if v_limit is null then raise exception 'feature must be one of: coach, talk, menu, supplement, supplement_web, kitchen, recipe, orbi' using errcode = '22023'; end if;
  if public.is_demo_user() then return false; end if;
  v_patient := public._food_member();
  -- both counts are read and raised under one lock, or many calls at once would all see 999
  perform pg_advisory_xact_lock(hashtextextended('member_ai_usage', 0));
  if (select coalesce(sum(u.uses), 0) from public.member_ai_usage u where u.day = v_day) >= 1000 then return false; end if;
  insert into public.member_ai_usage as u (patient_id, day, feature, uses) values (v_patient, v_day, p_feature, 1)
  on conflict (patient_id, day, feature) do update set uses = u.uses + 1 where u.uses < v_limit;
  return found;
end $function$;

revoke all on function public.member_has_orbi_claude_consent() from public, anon;
revoke all on function public.member_orbi_consent(text) from public, anon;
grant execute on function public.member_has_orbi_claude_consent() to authenticated, service_role;
grant execute on function public.member_orbi_consent(text) to authenticated, service_role;
