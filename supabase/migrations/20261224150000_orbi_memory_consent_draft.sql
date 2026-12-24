-- "Orbi with Claude", v2: the same agreement, with what Orbi remembers. A DRAFT for the owner: record_consent refuses a draft and member_orbi_consent does not show it, so nobody can be asked by this file.
--
-- ADDITIVE and IDEMPOTENT: two rows of text. OPENING is a separate step, on the owner's approval: review_status = 'approved' on both rows (v1 then superseded, and every member is asked again), and 'v2' in the
-- secret ORBI_MEMORY_CONSENT. v2 also names the kitchen and the photos Orbi is given, so ORBI_KITCHEN_CONSENT may then hold 'v2' too: to decide with it.
-- Legal review before that: transfer to the United States, 30 days, and how long the memory is kept. Text source: docs/legal/drafts/orbi_claude_v2.md.
set local lock_timeout = '5s';

insert into public.consent_definitions (consent_key, version, locale, title, summary, body_md, required, display_order, legal_basis, review_status, effective_from, basis, doc_kind)
select 'orbi_claude', 'v2', t.locale, t.title, t.summary, t.body, false, 240,
       'Explicit consent (revFADP art. 6(6)-(7), art. 17(1)(a); GDPR art. 9(2)(a), 49(1)(a)) to keep a memory of what the member tells Orbi, and to send health data to Anthropic, United States, for Orbi.',
       'draft_pending_legal_review', now(), 'optional_consent', 'feature_consent'
from (values
('fr', 'Orbi avec Claude, et ce qu’il retient', 'Orbi utilise Claude, une IA d’Anthropic, aux États-Unis, et retient l’essentiel pour mieux vous connaître. Il a besoin de votre accord, et vous pouvez changer d’avis.',
$t$**Ce que Orbi retient.** Des chiffres de vos journées, semaines et mois : comment vous vous sentez, vos repas, boissons, compléments, mouvements et actions. Vos habitudes, comptées sur trois semaines, comme votre café du matin. Et de courtes notes sur ce que vous lui dites d’utile : un but, un goût, vos horaires, ce qui vous aide. Pas de maladie, pas de symptôme, rien sur la santé d’une autre personne.

**Où, et combien de temps.** Dans notre base de données à Zurich, à part de votre dossier : votre praticien ne la voit pas. Ce qui concerne un jour est effacé après deux semaines, une semaine après dix semaines, un mois après treize mois, à votre conversation suivante avec Orbi. Les notes générales restent jusqu’à ce que vous les effaciez.

**Voir, corriger, effacer.** Demandez « Que sais-tu de moi ? » ou « Oublie ça ». Vous pouvez tout effacer d’un coup.

**Ce qui est envoyé à Anthropic.** Ce que vous dites ou écrivez à Orbi, aussi pendant que vous parlez, vos réponses de bilan, vos repas, boissons, compléments, actions, entraînements et votre journée, ce qu’il y a dans votre cuisine et votre budget repas, les photos que vous lui donnez, et un court résumé de ce qu’il retient, quand c’est utile à votre demande. Si votre question porte sur une plus longue période, des chiffres de vos six derniers mois au plus. Ce sont des données de santé.

**Ce qui n’est pas joint.** Votre nom, votre adresse électronique, votre date de naissance et votre numéro de dossier. Vos propres mots ou une photo peuvent quand même vous identifier. Évitez d’y mettre des noms.

**Chez Anthropic, aux États-Unis,** ces données sont conservées jusqu’à 30 jours, puis supprimées. Elles ne servent pas à entraîner ses modèles.

**Si vous préférez ne pas l’utiliser.** Vous gardez l’application et le bilan par la voix, analysé en Suisse. Vous pouvez accepter ou retirer votre accord à tout moment, dans vos consentements. Orbi ne retient alors plus rien, et vous pouvez effacer ce qu’il savait.

**Orbi n’est pas un professionnel de santé.** Il ne pose pas de diagnostic et ne propose pas de traitement.$t$),
('en', 'Orbi with Claude, and what he remembers', 'Orbi uses Claude, an AI made by Anthropic, in the United States, and remembers the essentials to know you better. He needs your agreement, and you can change your mind.',
$t$**What Orbi remembers.** Figures of your days, weeks and months: how you feel, your meals, drinks, supplements, movement and actions. Your habits, counted over three weeks, such as your morning coffee. And short notes of useful things you tell him: a goal, a taste, your hours, what helps you. No illness, no symptom, nothing about another person’s health.

**Where, and for how long.** In our database in Zurich, apart from your file: your practitioner does not see it. What concerns a day is deleted after two weeks, a week after ten weeks, a month after thirteen months, at your next conversation with Orbi. General notes stay until you delete them.

**See, correct, delete.** Ask “What do you know about me?” or say “Forget that”. You can delete everything at once.

**What is sent to Anthropic.** What you say or write to Orbi, also while you are talking, your check-in answers, your meals, drinks, supplements, actions, workouts and your day, what is in your kitchen and your food budget, the photos you give him, and a short summary of what he remembers, when your request needs them. If your question is about a longer time, figures of your last six months at most. This is health data.

**What is not attached.** Your name, email address, date of birth and file number. Your own words or a photo can still identify you. Please leave names out.

**With Anthropic, in the United States,** this data is kept for up to 30 days, then deleted. It is not used to train its models.

**If you would rather not use him.** You keep the app and the spoken check-in, read in Switzerland. You can agree, or take your agreement back, at any time in your consents. Orbi then remembers nothing more, and you can delete what he knew.

**Orbi is not a health professional.** He makes no diagnosis and suggests no treatment.$t$)
) t(locale, title, summary, body)
where not exists (select 1 from public.consent_definitions d where d.consent_key = 'orbi_claude' and d.version = 'v2' and d.locale = t.locale);
