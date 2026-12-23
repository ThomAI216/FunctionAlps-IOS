# Consent `orbi_claude` v1: approved by the owner on 2026-12-23, not yet read by a lawyer; Orbi opens to members with ORBI_OPEN

Optional, separate, off by default, withdrawable at any time in the consents page. Without it there is no Orbi, and the spoken check-in stays as it is (Infomaniak). To be read by
the lawyer before `consent_definitions` gets it (review_status `draft` until Thomas approves). The texts `ai_analysis` (sections 4 and 5),
`health_data_processing` and `privacy_policy` say today that health data is not sent to Anthropic: each needs "unless you accept Orbi with Claude".

## Français
**Titre :** Orbi avec Claude
**Résumé :** Pour mieux vous comprendre, Orbi utilise Claude, une IA d'Anthropic, aux États-Unis. Il a besoin de votre accord, et vous pouvez changer d'avis.

**Ce qui est envoyé.** Ce que vous dites ou écrivez à Orbi, vos réponses de bilan, vos repas, boissons, compléments, actions et votre journée, quand c'est utile
à votre demande, et les photos de menus ou de repas que vous lui donnez. Ce sont des données de santé.
**Ce qui n'est pas joint.** Votre nom, votre adresse électronique, votre date de naissance et votre numéro de dossier. Vos propres mots ou une photo peuvent quand même vous
identifier : ces données ne sont donc pas anonymes. Évitez d'y mettre des noms.
**Où, et combien de temps.** Chez Anthropic, aux États-Unis, conservées jusqu'à 30 jours, puis supprimées. Elles ne servent pas à entraîner ses modèles.
**Une exception que vous décidez.** Sans votre accord, vos données de santé ne vont pas chez Anthropic, comme l'explique « Comment l'IA est utilisée ».
**Si vous préférez ne pas l'utiliser.** Vous gardez l'application et le bilan par la voix, analysé en Suisse. Vous pouvez accepter ou retirer votre accord à tout moment, dans vos consentements.
**Orbi n'est pas un professionnel de santé.** Il ne pose pas de diagnostic et ne propose pas de traitement.
Boutons : J'accepte et je commence · Pas maintenant

## English
**Title:** Orbi with Claude
**Summary:** To understand you better, Orbi uses Claude, an AI made by Anthropic, in the United States. He needs your agreement, and you can change your mind.

**What is sent.** What you say or write to Orbi, your check-in answers, your meals, drinks, supplements, actions and your day, when your request needs them, and the
photos of menus or meals you give him. This is health data.
**What is not attached.** Your name, email address, date of birth and file number. Your own words or a photo can still identify you, so this data is not anonymous. Please
leave names out.
**Where, and for how long.** With Anthropic, in the United States, kept for up to 30 days, then deleted. It is not used to train its models.
**An exception you decide.** Without your agreement your health data does not go to Anthropic, as “How AI is used” explains.
**If you would rather not use him.** You keep the app and the spoken check-in, read in Switzerland. You can agree, or take your agreement back, at any time in your consents.
**Orbi is not a health professional.** He makes no diagnosis and suggests no treatment.
Buttons: I agree, let's start · Not now

## To check before approval (facts, not wording)
- The data processing agreement with Anthropic is accepted in the Console account that owns the key, and covers health data; the basis for the transfer to the US.
- The 30 days and "not used for training" match that account's settings.
- The entry in the record of processing, and whether an impact assessment is needed.

## What the switch will be in code
`onAnthropic` answers yes for an account that accepted the current version of `orbi_claude` (read under the member's own session), beside the owner's list.
A daily limit for `orbi` in `member_ai_take`. Nobody else's words reach Anthropic.
