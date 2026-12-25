# Read by screenshots.yml ("[card-screens]") with its own shoot functions: Home's check-in card and the check-in button on Trends.
PAGE=due shootfr c1-morning home-copper 14
PAGE=due BOTTOM=1 shootfr c2-morning-card home-copper 15
shootfr c3-evening home-dusk 14
BOTTOM=1 shootfr c4-evening-card home-dusk 15
BOTTOM=1 shoot c5-evening-card-en home-night 15
shootfr c6-trends trends 14
shoot c7-trends-en trends 14
for S in energy sleep focus mood digestion stress; do PAGE=$S shootfr "c8-trends-$S" trends-energy-open 15; done
xcrun simctl ui "$UDID" content_size accessibility-large
PAGE=due BOTTOM=1 shootfr c9-morning-large home-copper 15
xcrun simctl ui "$UDID" content_size large
