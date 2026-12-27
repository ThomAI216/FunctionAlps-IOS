# Read by screenshots.yml ("[card-screens]") with its own shoot functions: the large cards and their drawings (2026-12-27).
for C in mood mood-2 mood-5 mood-6 sleep-1 stress focus-2 digestion-2; do PAGE=$C shoot "c1-$C" signal-about-energy-middle 15; done
for C in mood focus digestion stress score; do PAGE=$C-feels shoot "c2-$C-feels" signal-about-energy-middle 15; done
shoot c3-plate signal-about-energy-bottom 14
PAGE=profile BOTTOM=1 shoot c4-profile nutrition-page 14
PAGE=help BOTTOM=1 shoot c4-help nutrition-page 13
PAGE=guide shoot c4-guide nutrition-page 13
PAGE=documents shoot c4-documents nutrition-page 13
PAGE=notifications shoot c4-notifications nutrition-page 13
PAGE=messages shoot c4-messages nutrition-page 13
shoot c5-bon-appetit bon-appetit 10
PAGE=life BOTTOM=1 shoot c5-kitchen nutrition-page 14
PAGE=supplements/add shoot c5-supplement nutrition-page 13
PAGE=plants BOTTOM=1 shoot c6-score score-page 15
PAGE=plants shoot c6-science score-science 14
shoot c6-macros macros 13
shoot c6-targets nutrition-targets-bottom 14
shoot c7-track track-summary 14
