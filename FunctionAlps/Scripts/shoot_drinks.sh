# Read by screenshots.yml ("[drinks-screens]") with its own shoot functions: the drinks pages.
for D in "" "?none=1" "?touch=espresso" "?party=1" /red_wine /espresso /water.pull; do PAGE="life/drinks$D" shootfr "d-page$(echo "$D" | tr -c 'a-z0-9\n' '-')" nutrition-page 18; done
PAGE=life/drinks shoot d-page-en nutrition-page 18
PAGE=life/drinks BOTTOM=1 shootfr d-page-end nutrition-page 18
shootfr d-food food-drinks 18
shootfr d-day macros-quality 18
