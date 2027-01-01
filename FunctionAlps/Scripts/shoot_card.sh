# Read by screenshots.yml ("[card-screens]") with its own shoot functions: the 14-day trial (2026-12-27).
trial() { D=$1; shift; LANG_CODE=${L:-en}; SIMCTL_CHILD_TZ="$TZONE"; export SIMCTL_CHILD_TZ
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$BUNDLE" -FATrackDay "$D" "${@:2}" -AppleLanguages "($LANG_CODE)" -AppleLocale "${LANG_CODE}_CH" >/dev/null
  sleep $(( 13 + SLOW )); xcrun simctl io "$UDID" screenshot --type=png "shots/$1.png"; echo "shot $1"; }
# The opening stopped at a second, the sign-in page, and a change of tab half-way (2026-12-28).
opening() { trial 1 "$1" -FAShowcase opening -FAPage "$2" -FAOpenAt "$3" -FAHour "$4"; }
# The entrance of the private beta, its demo, and the discovery (2027-01-01).
L=fr trial 1 e01-door-fr -FAShowcase entrance -FAPage door
trial 1 e02-door -FAShowcase entrance -FAPage door
L=fr trial 1 e03-code-fr -FAShowcase entrance -FAPage code
for n in 0 1 2 3; do L=fr trial 1 "e1$n-demo-fr" -FAShowcase entrance -FAPage "demo$n"; done
for n in 0 1 2 3 4 5 6 7; do L=fr trial 1 "e2$n-discovery-fr" -FAShowcase discovery -FAPage "$n"; done
trial 1 e30-discovery-goals -FAShowcase discovery -FAPage 5
# The opening, the sign-in page and the widgets, when they change: LOOK_ALL=1.
if [ -n "${LOOK_ALL:-}" ]; then
trial 1 p02-to-library -FAShowcase tab-change -FAPage library -FAHour 21
trial 1 v01-listening -FAShowcase orbi-listening -FAHour 20
trial 1 v02-listening-day -FAShowcase orbi-listening -FAHour 9
trial 1 v03-voice -FAShowcase orbi-voice -FAHour 20
trial 1 v04-newest -FAShowcase orbi-answer -FAHour 20
trial 1 v05-question -FAShowcase orbi-question -FAHour 9
L=fr trial 1 v06-listening-fr -FAShowcase orbi-listening -FAHour 20
opening o01-loose light 1.0 8
opening o02-light light 2.3 8
opening o03-glide light 2.9 8
opening o04-pills light 3.6 8
opening o05-wave light 4.6 8
opening o06-question light 6.0 8
opening o07-evening light 2.6 20
trial 4 t01-trial-day -FAShowcase track -FAPage day
trial 1 t02-home-day -FAShowcase home-day
trial 1 t03-supplements -FAShowcase home-supplements
trial 1 w01-day-wide -FAShowcase widgets -FAPage day-wide
trial 1 w02-day-circle -FAShowcase widgets -FAPage day-circle
trial 1 w03-day-arc -FAShowcase widgets -FAPage day-arc
trial 1 w04-orbi-medium -FAShowcase widgets -FAPage medium
trial 1 w05-orbi-large -FAShowcase widgets -FAPage large
L=fr trial 1 w06-day-wide-fr -FAShowcase widgets -FAPage day-wide
opening o08-back back 0.75 12
opening o09-crossing crossing 1.0 8
trial 1 l01-sign-in -FAShowcase sign-in -FAHour 8
trial 1 l02-sign-in-evening -FAShowcase sign-in -FAHour 20
trial 1 l03-email -FAShowcase sign-in -FAPage email -FAHour 8
trial 1 l04-password -FAShowcase sign-in -FAPage login -FAHour 20
trial 1 l05-sign-up -FAShowcase sign-in -FAPage signup -FAHour 12.5
L=fr trial 1 l06-sign-in-fr -FAShowcase sign-in -FAHour 16
trial 1 p01-tab-change -FAShowcase tab-change -FAHour 8
fi
# The other pages of the trial, when they change: TRIAL_ALL=1.
if [ -n "${TRIAL_ALL:-}" ]; then
trial 4 c05-way -FAShowcase track -FAPage path
trial 1 c01-welcome -FAShowcase track -FAPage welcome
trial 4 c02-home -FAShowcase track
for D in 1 2 3 4 5 7 9 13 14; do trial $D "c03-day$D" -FAShowcase track -FAPage day; done
for D in 4 13 14; do trial $D "c04-day$D-end" -FAShowcase track -FAPage day -FABottom 1; done
trial 4 c06-question -FAShowcase track-q -FAQuestionnaire foundation_d4_how_you_sleep -FAQStep 4
trial 1 c06-question1 -FAShowcase track-q -FAQuestionnaire foundation_d1_you_today -FAQStep 1
trial 2 c06-question-multi -FAShowcase track-q -FAQuestionnaire foundation_d2_how_you_eat -FAQStep 5
L=fr trial 4 c07-day4-fr -FAShowcase track -FAPage day
fi
