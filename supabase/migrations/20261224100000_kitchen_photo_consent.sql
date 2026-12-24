-- "Photos of your kitchen": the member's own choice before a photo of a fridge or of a recipe goes to OpenAI (owner, 2026-12-23).
--
-- ADDITIVE and IDEMPOTENT: two consent texts and two functions. The texts are DRAFTS: record_consent refuses a draft and
-- member_kitchen_photo_consent() does not show one, so this file asks nobody anything. OPENING is a separate step, on the owner's approval
-- of the text: review_status = 'approved' on both rows, then the secret KITCHEN_PHOTO_ENABLED=true.
set local lock_timeout = '5s';

insert into public.consent_definitions (consent_key, version, locale, title, summary, body_md, required, display_order, legal_basis, review_status, effective_from, basis, doc_kind)
select 'kitchen_photo_ai', 'v1', t.locale, t.title, t.summary, t.body, false, 250,
       'Explicit consent (revFADP art. 6(6)-(7), art. 17(1)(a); GDPR art. 6(1)(a), 49(1)(a)) to send photos of a kitchen or a recipe to OpenAI, United States.',
       'draft_pending_legal_review', now(), 'optional_consent', 'feature_consent'
from (values
('fr', 'Les photos de votre cuisine', 'Pour reconnaître les aliments sur une photo de votre frigo, ou lire une recette, nous utilisons une IA d’OpenAI, aux États-Unis. Il nous faut votre accord, et vous pouvez changer d’avis.',
$t$**Ce qui est envoyé.** La photo et votre langue, rien d’autre. Votre nom, votre compte et vos données de santé ne sont pas joints. Tout ce qui se voit sur la photo est envoyé : évitez les lettres, les médicaments et les personnes.

**Où, et combien de temps.** Chez OpenAI, aux États-Unis. OpenAI peut garder la photo jusqu’à 30 jours pour empêcher les abus, puis la supprime. Elle ne sert pas à entraîner ses modèles.

**Ce que nous gardons.** Jamais la photo. Seulement la liste ou la recette que vous vérifiez et enregistrez. Votre équipe de soins peut la voir.

**Si vous préférez sans photo.** Vous pouvez écrire ou dire ce que vous avez à la maison. Vous pouvez accepter ou retirer votre accord à tout moment, dans vos consentements.$t$),
('en', 'Photos of your kitchen', 'To recognise the food in a photo of your fridge, or to read a recipe, we use an AI made by OpenAI, in the United States. We need your agreement, and you can change your mind.',
$t$**What is sent.** The photo and your language, nothing else. Your name, your account and your health data are not attached. Everything in the picture is sent, so leave out letters, medicine and people.

**Where, and for how long.** To OpenAI, in the United States. OpenAI may keep the photo for up to 30 days to prevent misuse, then deletes it. It is not used to train its models.

**What we keep.** Never the photo. Only the list or the recipe you check and save. Your care team can see it.

**If you would rather not use photos.** You can type or say what you have at home. You can agree, or take your agreement back, at any time in your consents.$t$)
) t(locale, title, summary, body)
where not exists (select 1 from public.consent_definitions d where d.consent_key = 'kitchen_photo_ai' and d.version = 'v1' and d.locale = t.locale);

create or replace function public.member_has_kitchen_photo_consent()
returns boolean language sql stable security definer set search_path to 'public', 'pg_temp' as $$
  select exists (
    select 1 from nb_app_consents c
     where c.patient_id = current_member_patient_id() and c.consent_type = 'kitchen_photo_ai' and c.granted is true and c.revoked_at is null
       and c.version in (select d.version from consent_definitions d where d.consent_key = 'kitchen_photo_ai' and d.superseded_at is null and d.review_status = 'approved')
  );
$$;

-- The same shape as member_orbi_consent. `decided` = a yes or a no to this very version, a withdrawal included.
create or replace function public.member_kitchen_photo_consent(p_locale text default 'en')
returns table (consent_key text, version text, locale text, title text, summary text, body_md text, content_hash text, accepted boolean, decided boolean)
language sql stable security definer set search_path to 'public', 'pg_temp' as $$
  select d.consent_key, d.version, d.locale, d.title, d.summary, d.body_md, d.content_hash,
         exists (select 1 from nb_app_consents c where c.patient_id = current_member_patient_id() and c.consent_type = d.consent_key and c.version = d.version and c.granted is true and c.revoked_at is null),
         exists (select 1 from nb_app_consents c where c.patient_id = current_member_patient_id() and c.consent_type = d.consent_key and c.version = d.version)
    from consent_definitions d
   where d.consent_key = 'kitchen_photo_ai' and d.superseded_at is null and d.review_status = 'approved' and d.locale in (p_locale, 'en') and current_member_patient_id() is not null
   order by (d.locale = p_locale) desc, d.effective_from desc
   limit 1;
$$;

revoke all on function public.member_has_kitchen_photo_consent() from public, anon;
revoke all on function public.member_kitchen_photo_consent(text) from public, anon;
grant execute on function public.member_has_kitchen_photo_consent() to authenticated, service_role;
grant execute on function public.member_kitchen_photo_consent(text) to authenticated, service_role;
