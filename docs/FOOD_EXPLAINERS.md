# The food explainers: every sentence and where it comes from

Ten little films drawn in code (`Features/Explain/`), for the clinician's check. They explain; they promise nothing, name no illness
and give no amounts. Status: **not checked yet**. A sentence that changes here changes in `ExplainWords.swift` and in the string catalogue.

"Textbook" marks a fact that was not in our own texts before: please read those first.

The rings of the three score films are drawn with the weights of `supabase/functions/_shared/meals/meal-scores.ts`, for one invented
meal. The film's last sentence is the approved "describes" line, and "About this score" (`ScoreLegal`) is one tap away in the player.
If a weight changes, change `ExplainScoreRing` too.

A film waits on its page as a slim card; seen or put away, as one thin line. "How your food page works" then leaves its page. All of them are
in the Profile, "How this app works" (`ExplainShelf`).

## How your food page works

Comment marche votre page Repas

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | One picture, and your numbers fill in. | Une photo, et vos chiffres se remplissent. | A plate under the scanning light | Same words as `food.scan.line` |
| 2 | Each meal rises in orange. Digestion comes after it, in light green. | Chaque repas monte en orange. La digestion suit, en vert clair. | The day goes by, a hill for each meal | Describes the day's drawing; since 2026-12-24 it is on Home and on the day's page, no longer on the Food page |
| 3 | Three lines go with it: protein in pink, carbs in blue, fats in yellow. | Trois lignes l’accompagnent : les protéines en rose, les glucides en bleu, les lipides en jaune. | Three lines with their own small sign and travelling points | Describes the day's drawing; since 2026-12-24 it is on Home and on the day's page, no longer on the Food page |
| 4 | When your practitioner shares a meal plan, its recipes and your grocery list are here too. | Quand votre praticien partage un plan de repas, ses recettes et votre liste de courses sont ici aussi. | A week of plates; one opens into its recipe and a list that ticks itself | Describes the Food page (`plan.empty.message`) |

## How to read your day

Comment lire votre journée

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | Each meal adds to your day: energy, protein, carbs, fats and fibre. | Chaque repas s’ajoute à votre journée : énergie, protéines, glucides, lipides et fibres. | Three plates fill the ring and the four lines | `help.food.p2.text` |
| 2 | The lines show how close you are to your targets. | Les lignes montrent où vous en êtes par rapport à vos objectifs. | Four lines on their way to a mark | Describes the page |
| 3 | Tap one to open it: your week, day by day, and the foods it comes from. | Touchez une ligne pour l’ouvrir : votre semaine, jour par jour, et les aliments d’où elle vient. | A finger opens one line, seven days stand up | Describes the macro pages (week, foods) |

## What is protein?

Que sont les protéines ?

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | Proteins are long chains of small parts: the amino acids. | Les protéines sont de longues chaînes de petits éléments : les acides aminés. | Beads link into a chain | Textbook, not in our texts before (biochemistry) |
| 2 | Each chain folds into its own shape, and the shape gives it its job. | Chaque chaîne se replie dans une forme bien à elle, et cette forme lui donne son rôle. | The chain folds into a coil, two strands and a second coil | Textbook, not in our texts before (biochemistry) |
| 3 | Your body takes the proteins you eat apart into amino acids, and builds its own with them. | Votre corps défait les protéines que vous mangez en acides aminés, et construit les siennes avec. | A chain comes apart and becomes two others | `docs/foundation-cards/articles/d08-protein-at-every-meal-and-why-it-matters.md`: protein breaks into amino acids the body builds with |
| 4 | They repair and build muscle, and much more. | Elles réparent et construisent les muscles, et bien plus encore. | Beads close the gaps in muscle fibres | `docs/foundation-cards/articles/d08-protein-at-every-meal-and-why-it-matters.md`: "repair and build muscle, and much more" |
| 5 | You find them in eggs, fish, yoghurt, lentils and beans. | On en trouve dans les œufs, le poisson, le yaourt, les lentilles et les haricots. | Egg, fish, yoghurt, pod, a chain in each | `macroEdu.protein.source`: eggs, yogurt, salmon, lentils; beans as legumes |

## What are carbohydrates?

Que sont les glucides ?

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | Carbohydrates are sugars: some alone, some linked in long chains. | Les glucides sont des sucres : certains seuls, d’autres reliés en longues chaînes. | Sugar rings link into a chain | Textbook, not in our texts before (biochemistry) |
| 2 | Sugar on its own passes into the blood quickly. | Un sucre seul passe vite dans le sang. | Single rings cross the gut wall; a quick, high curve | `docs/foundation-cards/articles/d08-complex-or-refined-carbs-why-it-matters.md` |
| 3 | Starch still wrapped in its fibre is taken apart link by link, more slowly. | L’amidon encore entouré de ses fibres se défait maillon par maillon, plus lentement. | Rings leave a wrapped chain one by one; a low, long curve | `docs/foundation-cards/articles/d08-complex-or-refined-carbs-why-it-matters.md`: fibre slows things down. "Wrapped in its fibre" is on purpose: refined starch is quick too |
| 4 | Your brain and your muscles run on them. | Votre cerveau et vos muscles fonctionnent grâce à eux. | A nerve cell and a muscle taking up rings | `macroEdu.carbs.tagline`: "Your brain and muscles run on this" |
| 5 | Whole grains, legumes and whole fruit carry their fibre with them. | Les céréales complètes, les légumineuses et les fruits entiers gardent leurs fibres. | Wheat, pod, grains, apple | `docs/foundation-cards/articles/d08-complex-or-refined-carbs-why-it-matters.md` |

## What are fats?

Que sont les lipides ?

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | Fats are long chains too: the fatty acids, held three by three. | Les lipides sont aussi de longues chaînes : les acides gras, réunis trois par trois. | Three chains on one holder | Textbook, not in our texts before (triglycerides) |
| 2 | Straight chains pack tight, like butter. Kinked ones stay loose, like olive oil. | Les chaînes droites se serrent, comme dans le beurre. Les chaînes coudées restent souples, comme dans l’huile d’olive. | Straight chains side by side over butter, bent ones apart over oil | Textbook, not in our texts before (packing of saturated and cis unsaturated chains). Butter and olive oil are examples: both hold a mix |
| 3 | Every cell of your body is wrapped in a thin double layer of fats. | Chaque cellule de votre corps est entourée d’une fine double couche de lipides. | From a whole cell into its double layer | Textbook, not in our texts before (cell membrane) |
| 4 | Your body cannot make the omega-3 called ALA: food has to bring it. From ALA it makes only a little EPA and DHA, so oily fish counts. | Votre corps ne sait pas fabriquer l’oméga-3 appelé ALA : il doit venir de l’alimentation. Il n’en tire qu’un peu d’EPA et de DHA : les poissons gras comptent donc. | The last three steps are counted: 1, 2, 3 | Textbook, not in our texts before (ALA is essential; the body makes only small amounts of EPA and DHA from it), and `nutrientGroup.fatty_acids.description`. The chain drawn is ALA |
| 5 | Olive oil, nuts, avocado and oily fish bring mostly kinked chains. | L’huile d’olive, les noix, l’avocat et les poissons gras apportent surtout des chaînes coudées. | Olive, walnut, avocado, fish | Textbook, not in our texts before; foods from `macroEdu.fat.source` |

## What is fibre?

Que sont les fibres ?

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | Fibre is the part of plants your body cannot fully digest. | Les fibres sont la partie des végétaux que votre corps ne peut pas digérer entièrement. | A leaf, its strands under a lens | `docs/foundation-cards/articles/d08-complex-or-refined-carbs-why-it-matters.md`: fibre cannot be fully digested |
| 2 | The rest of your meal is taken up on the way. Fibre travels on. | Le reste du repas est absorbé en chemin. Les fibres, elles, continuent. | The gut: the grains leave, the strands go on | Textbook, not in our texts before (small intestine) |
| 3 | In the large intestine, it feeds the bacteria that live there. | Dans le gros intestin, elles nourrissent les bactéries qui y vivent. | Bacteria come and shorten the strands | `docs/foundation-cards/articles/d08-complex-or-refined-carbs-why-it-matters.md`: "feeds the bacteria in your gut" |
| 4 | They turn it into short chains, a fuel for the cells of your gut wall. | Elles en font des chaînes courtes, un carburant pour les cellules de la paroi de l’intestin. | Chains of two, three and four carbons reach the cells, which light up | Textbook, not in our texts before (short-chain fatty acids, butyrate for the cells of the colon) |
| 5 | Vegetables, fruit, legumes, whole grains, nuts and seeds each bring different fibres. | Légumes, fruits, légumineuses, céréales complètes, noix et graines : chacun apporte des fibres différentes. | Five plants, each with strands of its own | `macroEdu.fibre.why`: "Vegetables, fruit, legumes, whole grains, nuts and seeds each bring different fibres" |

## How the Plants & Fibre score works

Comment marche le score Végétaux & fibres

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | This score looks at the plants in a meal, from 0 to 100. | Ce score regarde les végétaux d’un repas, de 0 à 100. | A plate in the ring | `meal-scores.ts` |
| 2 | First, how much fibre the meal contains. | D’abord, la quantité de fibres du repas. | Strands gather | `meal-scores.ts`: fibre, 45 % of the score |
| 3 | Then, how many different plants. The first ones add the most. | Ensuite, le nombre de végétaux différents. Les premiers comptent le plus. | Six plants, counted | `meal-scores.ts`: variety, 35 %, each new plant adds less |
| 4 | Last, how much of the plate is plants. | Enfin, la part de l’assiette qui est végétale. | The part of the plate that is plants | `meal-scores.ts`: share of plants, 20 % |
| 5 | This score describes the food, not your digestion or gut health. | Ce score concerne l’alimentation, et non votre digestion ni votre santé intestinale. | The plate and the filled ring | `scoreS.digestion.describes`, unchanged |

## How the Fat Quality score works

Comment marche le score Qualité des graisses

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | This score looks at where the fat comes from, not at how much there is. | Ce score regarde d’où viennent les graisses, pas leur quantité. | A drop changes size, the ring does not; threads lead to the foods | `meal-scores.ts`: the amount of fat is not in the formula |
| 2 | Nuts, olive oil and oily fish lift it most. Fried food and processed meat lift it least. | Les noix, l’huile d’olive et les poissons gras le font monter le plus. La friture et la charcuterie, le moins. | Three foods rise, two sink | `meal-scores.ts`: source, 55 % |
| 3 | Then, the share of unsaturated fat: the kinked chains. | Ensuite, la part de graisses insaturées : les chaînes coudées. | Bent chains sorted from straight ones | `meal-scores.ts`: unsaturated share, 35 % |
| 4 | Omega-3 adds a little more. | Les oméga-3 ajoutent encore un peu. | A fish and an omega-3 | `meal-scores.ts`: omega-3, 10 % |
| 5 | This score describes the meal, not your cholesterol or cardiovascular risk. | Ce score évalue le repas, et non votre taux de cholestérol ou votre risque cardiovasculaire. | The plate and the filled ring | `scoreS.inflammation.describes`, unchanged |

## How the Carb Quality score works

Comment marche le score Qualité des glucides

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | This score asks how much of the carbohydrate still comes with its fibre. | Ce score regarde quelle part des glucides vient encore avec ses fibres. | A chain wrapped in strands | `meal-scores.ts` |
| 2 | First, how much fibre there is for the carbohydrate. | D’abord, la quantité de fibres par rapport aux glucides. | Strands come to three chains | `meal-scores.ts`: fibre to carbohydrate, 40 % |
| 3 | Then, how much comes from whole foods: grains, legumes, vegetables, fruit. | Ensuite, la part qui vient d’aliments entiers : céréales complètes, légumineuses, légumes, fruits. | Four whole foods | `meal-scores.ts`: carbohydrate from whole foods, 35 % |
| 4 | Last, an estimate of the sugar in sweetened foods. The sugar inside whole fruit does not count. | Enfin, une estimation du sucre des aliments sucrés. Le sucre d’un fruit entier ne compte pas. | Sugar falls into a drink and the ring goes down; the apple is left out | `meal-scores.ts`: sweetened foods, 25 %. An estimate from the kind of food; sugar in whole fruit, vegetables and plain dairy is left out |
| 5 | This is a food-composition estimate, not a measurement or prediction of your individual blood glucose response. | Il s’agit d’une estimation de la composition alimentaire, et non d’une mesure ou d’une prévision de votre réponse glycémique individuelle. | The plate and the filled ring | `scoreS.glycemic.describes`, unchanged |

## What are vitamins and minerals?

Que sont les vitamines et les minéraux ?

| | English | French | The drawing | Source |
|---|---|---|---|---|
| 1 | Vitamins are small molecules. Minerals are elements, like iron and zinc. | Les vitamines sont de petites molécules. Les minéraux sont des éléments, comme le fer et le zinc. | Vitamin C beside iron, zinc, calcium and magnesium | Textbook, not in our texts before; vitamin C and the four elements are the drawings of their own pages |
| 2 | You need far less of them than of protein, carbs or fats. | Il vous en faut bien moins que de protéines, de glucides ou de lipides. | Seven bright grains in a field of hundreds | Textbook, not in our texts before |
| 3 | Many of them help enzymes, the small tools that run your body's reactions. | Beaucoup aident les enzymes, les petits outils qui font tourner les réactions de votre corps. | An enzyme works once its small piece is in | `nutrientGroup.vitamins.why`: "cofactors in hundreds of enzymatic reactions" |
| 4 | Iron, for example, holds the oxygen your blood carries. | Le fer, par exemple, retient l’oxygène que transporte votre sang. | Oxygen on the iron of haem, red blood cells | `nutrient.iron.description`: haemoglobin carries oxygen |
| 5 | Your body cannot make most of them: they come from food. | Votre corps ne sait pas en fabriquer la plupart : ils viennent de l’alimentation. | Citrus C, fish D, leaf Mg, almond E, lentils Fe (foods of the catalogue) | `nutrientGroup.vitamins.description`: "must come from food" |

## Open for the clinician

- Fats, sentence 4: is "your body cannot make it" fine for a film about omega-3 in general, or should it say ALA?
- Carbohydrates, sentence 3: starch without its fibre (white bread) is quick as well. The film says "still wrapped in its fibre".
- The score page says that two things count for Plants & Fibre; the calculation has three (the share of plants is the third). The film
  follows the calculation.
