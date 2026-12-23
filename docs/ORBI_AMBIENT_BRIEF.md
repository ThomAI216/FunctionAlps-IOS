# Orbi, l'assistant ambiant : texte à coller dans une nouvelle conversation

*À coller tel quel. Dépôts à attacher : `functionalps-ios` (l'app et ses fonctions serveur), et `functionalps-clinical` en lecture.*

---

Bonjour. On va construire **Orbi, l'assistant ambiant de l'app iOS FunctionAlps**. Lis d'abord `CLAUDE.md`, `docs/nutrition-coach.md` (le coach existant et ses barrières), `docs/FOOD_LIFE.md` et `docs/ROADMAP_SIGNALS_ECOSYSTEM.md`. Regarde aussi ce qui existe dans le code avant de proposer du neuf. Commence par **un plan court et des maquettes**. On code après mon accord.

## 1. Ce que je veux

Orbi est la première chose que l'on voit, tout en haut de l'accueil, et il a toujours quelque chose à demander. Quand on le touche, il propose, il n'attend pas.

Quatre scènes à réussir en premier :

1. **Le matin.** « Voulez-vous faire votre check-in ? Comment vous êtes-vous senti ? Dites-le-moi, c'est tout. » La personne parle. Dès qu'elle dit qu'elle a mal dormi, **la carte Sommeil apparaît pendant qu'elle parle** et son réglage bouge. Puis Énergie, puis Humeur. À la fin, tout est rempli et elle peut corriger au doigt.
2. **La journée change.** « J'ai déplacé mon entraînement à midi. » Le cercle « Votre journée » s'ouvre, la barre orange glisse, les repas suivent.
3. **Un inconfort.** « J'ai un peu mal au dos. » Orbi le note, rappelle ce que la personne a déjà trouvé utile, et propose d'ajuster les actions du jour. Voir les limites en partie 5.
4. **Le suivi.** « Vous marchez après le déjeuner depuis deux semaines. Vos après-midi sont notées plus hautes ces jours-là. On garde ? »

Le but n'est pas de suivre des scores : c'est de voir **une évolution, des actions et des résultats**.

## 2. Le principe à reprendre de Skydive

OpenAI a présenté Skydive le 14 décembre 2026 : un assistant vocal qui agit sur l'ordinateur presque en direct. Le code d'une copie libre a été lu, OpenSky (`github.com/Abhishek764/opensky`, licence MIT). Autres copies, non lues : `ThinkFlowLab/openSkydive`, `elreco/opendive`, `zouravv/open-skydive`, `Anil-matcha/open-skydive`.

Ce qu'on reprend :

| Idée dans OpenSky | Où la lire | Chez nous |
|---|---|---|
| Les commandes simples ne passent pas par l'IA : elles partent tout de suite | `src/opensky/commands.py` | Un petit dictionnaire français et anglais dans l'app : sommeil, énergie, repas, bouger… ouvre la carte immédiatement |
| La réponse arrive en continu et chaque action part dès qu'elle est écrite | `src/opensky/agent.py` | La carte bouge avant la fin de la phrase d'Orbi |
| On peut parler pendant qu'il agit, pour changer d'avis | `src/opensky/agent.py` | Couper Orbi à tout moment |
| Une liste fermée d'outils | `src/opensky/tools.py` | Voir partie 3 |
| Les gestes sensibles attendent un oui | `src/opensky/safety.py` | Voir partie 3 |

Ce qu'on ne reprend pas : les captures d'écran et les clics. Ils servent à piloter des apps inconnues. La nôtre, on la connaît : l'app envoie à Orbi la page ouverte et son état, Orbi répond par une action de la liste. C'est plus rapide, plus sûr, et rien ne filme l'écran.

## 3. Comment ça marche

Trois vitesses, qui partent ensemble :

1. **Sur le téléphone, pendant que la personne parle.** Les mots arrivent en continu, un repérage simple montre la bonne carte. Cible : moins de 0,3 seconde.
2. **Un modèle rapide**, qui comprend la phrase et remplit les cartes (valeurs, heures, notes). Cible : moins de 1,5 seconde.
3. **Un modèle plus lent, en arrière-plan**, qui met à jour la fiche de la personne et prépare la prochaine question.

Ces durées sont des objectifs, à mesurer sur un vrai iPhone.

**La liste fermée des actions**

| Niveau | Actions | Règle |
|---|---|---|
| Montrer | ouvrir une page, montrer une carte, une courbe, le cercle de la journée | tout de suite |
| Noter | un signal, une nuit, une note, un repas décrit, un moment de la journée, une action faite | tout de suite, avec « Annuler » |
| Changer | déplacer un entraînement, remplacer ou alléger une action du jour, ajouter une action de la banque | Orbi propose, un oui suffit |
| Envoyer | un message au praticien | toujours relu et confirmé |
| Jamais | dose, traitement, diagnostic, modification du plan écrit par le praticien, suppression de données | l'outil n'existe pas |

Le code vérifie chaque action et ses valeurs. Le modèle ne touche jamais la base de données lui-même.

**Ce qui existe déjà et qu'on réutilise**
- La parole : `SpeechDictation.swift` enregistre puis envoie à `transcribe-audio` (Whisper chez Infomaniak). Il n'y a pas encore de texte en direct. À étudier : `SpeechAnalyzer` d'Apple, sur l'appareil, à partir d'iOS 26 (vérifier le français), avec une autre solution pour iOS 17 et 18.
- La parole vers les réponses du check-in : `checkin-extract` et `Core/Checkin/NoteExtraction.swift`. Une réponse déjà donnée par la personne n'est jamais écrasée.
- La parole vers la journée : `food-life-extract`.
- Les questions sur l'alimentation, avec cartes et barrières : `nutrition-coach` (construit, éteint, jamais testé avec un vrai modèle).
- Les actions : `habit_bank`, `habits`, `HomeRows.swift`.
- Le cercle : `Features/FoodLife/Day/`.

## 4. La fiche de chaque personne

Orbi doit savoir ce qu'il sait et ce qu'il ne sait pas encore. Pour chaque sujet (sommeil, stress, énergie, humeur, concentration, digestion, repas, mouvement, travail, objectifs, préférences) :

- **ce que l'on sait**, avec la source (dit par la personne, mesuré, écrit par le praticien) et la date ;
- **ce que l'on ne sait pas encore**, donc la prochaine question utile : une seule à la fois, au bon moment ;
- **ce qui a été essayé** : l'action, depuis quand, combien de jours faite ;
- **ce qui a suivi** : la courbe avant et pendant, dite comme une observation, jamais comme une preuve ;
- **ce qui l'aide**, d'après elle.

La personne peut lire sa fiche, corriger et effacer chaque ligne. Le praticien la voit de son côté. Propose les tables et les droits d'accès, puis attends mon accord : c'est la base de production partagée avec la clinique.

**Être proactif sans déranger** : une seule proposition à la fois, « Pas maintenant » respecté pour la journée, silence la nuit et pendant une séance, et un réglage pour rendre Orbi plus discret.

## 5. Les limites

FunctionAlps doit rester un outil de bien-être, pas un dispositif médical.

- Orbi **note, montre, rappelle et propose** des gestes de la banque d'actions ou du plan du praticien. Il ne diagnostique pas, n'explique pas la cause d'un symptôme, ne traite pas et ne donne aucune dose.
- Pour « j'ai mal au dos » : il note, il peut alléger la journée ou proposer un geste que la personne ou son praticien a déjà choisi, et il propose d'écrire au praticien. Il ne dit pas « ceci soigne votre dos ».
- Urgence, détresse, grossesse, trouble alimentaire, médicament, analyse de laboratoire : réponse fixe, écrite à l'avance, avant tout appel au modèle. Les listes sont dans `CoachGuard.swift` et `nutrition-coach/guard.ts`.
- Aucune phrase de santé inventée dans le code. Les nouvelles phrases sont validées par moi et par l'équipe clinique.
- Lis `AI_WELLNESS_REGULATORY_ARCHITECTURE` dans le dépôt clinique et fais la liste de ce qui doit être validé avant la mise en ligne.
- Orbi dit qu'il est une IA. Le micro n'écoute que quand on touche Orbi, et on le voit.

**Données** : les données des personnes vont chez Infomaniak et nulle part ailleurs. Les mesures des montres ne partent jamais vers un modèle. La voix en direct d'OpenAI (`gpt-live-1`) irait plus vite, mais elle enverrait des données de santé hors de ce cadre : ne l'utilise pas sans ma décision écrite. Aucun test payant sans me donner le prix d'abord.

## 6. Le style

Même langage que l'accueil : Orbi grand, titres en DM Serif, couleurs riches qui bougent, dessins blancs fins, peu de texte, écrit grand. Pas d'emoji, pas de cartes dans des cartes, pas de majuscules partout. Chaque signal garde son dessin (la barre pour l'énergie, les vagues pour le sommeil, les points pour l'humeur). Pendant qu'on parle, Orbi reste en haut et les cartes montent dessous une par une. Français et anglais, avec « vous ».

## 7. Dans quel ordre

1. **Le check-in du matin à la voix**, avec les cartes qui apparaissent en direct. C'est la preuve que l'idée marche.
2. **La journée** : déplacer, ajouter, cocher à la voix.
3. **La fiche de la personne** et la prochaine question utile.
4. **Les propositions** : évolution, actions, résultats.
5. **Le coach alimentation** rejoint Orbi : un seul Orbi partout.

## 8. Pour commencer, réponds-moi avec

1. Ce qui existe déjà et ce qui manque, vérifié dans le code.
2. La maquette des quatre scènes.
3. Le choix pour la parole en direct en français, avec la vitesse attendue et le coût par personne et par mois.
4. Les tables de la fiche.
5. Les questions que je dois trancher, avec ta recommandation pour chacune.
