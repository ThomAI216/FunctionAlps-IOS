# Consent `orbi_claude` v2: DRAFT of 2026-12-24, neither approved by the owner nor read by a lawyer

v1 with what Orbi remembers, and with the kitchen, the food budget and every photo he is given. Same rules: optional, separate, off by default, withdrawable at any time. In the database as a draft
(`supabase/migrations/20261224150000_orbi_memory_consent_draft.sql`): nobody can be asked. To open: the owner's approval of both rows (every member is then asked again), `v2` in the secrets
`ORBI_MEMORY_CONSENT` and, if he wants Claude to see the kitchen, `ORBI_KITCHEN_CONSENT`.

**For the lawyer:** the memory outlives the 30 days of Anthropic, a withdrawal stops it and does not delete it by itself (the member does), and the deletion by age runs at the next conversation, so what a member who
stops using Orbi left behind stays until they delete it or close their account.

## Français
**Titre :** Orbi avec Claude, et ce qu’il retient

**Ce que Orbi retient.** Des chiffres de vos journées, semaines et mois : comment vous vous sentez, vos repas, boissons, compléments, mouvements et actions. Vos habitudes, comptées sur trois semaines, comme votre café du matin. Et de courtes notes sur ce que vous lui dites d’utile : un but, un goût, vos horaires, ce qui vous aide. Pas de maladie, pas de symptôme, rien sur la santé d’une autre personne.

**Où, et combien de temps.** Dans notre base de données à Zurich, à part de votre dossier : votre praticien ne la voit pas. Ce qui concerne un jour est effacé après deux semaines, une semaine après dix semaines, un mois après treize mois, à votre conversation suivante avec Orbi. Les notes générales restent jusqu’à ce que vous les effaciez.

**Voir, corriger, effacer.** Demandez « Que sais-tu de moi ? » ou « Oublie ça ». Vous pouvez tout effacer d’un coup.

**Ce qui est envoyé à Anthropic.** Ce que vous dites ou écrivez à Orbi, aussi pendant que vous parlez, vos réponses de bilan, vos repas, boissons, compléments, actions, entraînements et votre journée, ce qu’il y a dans votre cuisine et votre budget repas, les photos que vous lui donnez, et un court résumé de ce qu’il retient, quand c’est utile à votre demande. Si votre question porte sur une plus longue période, des chiffres de vos six derniers mois au plus. Ce sont des données de santé.

**Ce qui n’est pas joint.** Votre nom, votre adresse électronique, votre date de naissance et votre numéro de dossier. Vos propres mots ou une photo peuvent quand même vous identifier. Évitez d’y mettre des noms.

**Chez Anthropic, aux États-Unis,** ces données sont conservées jusqu’à 30 jours, puis supprimées. Elles ne servent pas à entraîner ses modèles.

**Si vous préférez ne pas l’utiliser.** Vous gardez l’application et le bilan par la voix, analysé en Suisse. Vous pouvez accepter ou retirer votre accord à tout moment, dans vos consentements. Orbi ne retient alors plus rien, et vous pouvez effacer ce qu’il savait.

**Orbi n’est pas un professionnel de santé.** Il ne pose pas de diagnostic et ne propose pas de traitement.

## English
**Title:** Orbi with Claude, and what he remembers

**What Orbi remembers.** Figures of your days, weeks and months: how you feel, your meals, drinks, supplements, movement and actions. Your habits, counted over three weeks, such as your morning coffee. And short notes of useful things you tell him: a goal, a taste, your hours, what helps you. No illness, no symptom, nothing about another person’s health.

**Where, and for how long.** In our database in Zurich, apart from your file: your practitioner does not see it. What concerns a day is deleted after two weeks, a week after ten weeks, a month after thirteen months, at your next conversation with Orbi. General notes stay until you delete them.

**See, correct, delete.** Ask “What do you know about me?” or say “Forget that”. You can delete everything at once.

**What is sent to Anthropic.** What you say or write to Orbi, also while you are talking, your check-in answers, your meals, drinks, supplements, actions, workouts and your day, what is in your kitchen and your food budget, the photos you give him, and a short summary of what he remembers, when your request needs them. If your question is about a longer time, figures of your last six months at most. This is health data.

**What is not attached.** Your name, email address, date of birth and file number. Your own words or a photo can still identify you. Please leave names out.

**With Anthropic, in the United States,** this data is kept for up to 30 days, then deleted. It is not used to train its models.

**If you would rather not use him.** You keep the app and the spoken check-in, read in Switzerland. You can agree, or take your agreement back, at any time in your consents. Orbi then remembers nothing more, and you can delete what he knew.

**Orbi is not a health professional.** He makes no diagnosis and suggests no treatment.
