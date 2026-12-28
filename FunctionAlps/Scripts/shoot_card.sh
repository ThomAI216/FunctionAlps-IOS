# Read by screenshots.yml ("[card-screens]") with its own shoot functions: the 14-day trial (2026-12-27).
trial() { D=$1; shift; LANG_CODE=${L:-en}; SIMCTL_CHILD_TZ="$TZONE"; export SIMCTL_CHILD_TZ
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$BUNDLE" -FATrackDay "$D" "${@:2}" -AppleLanguages "($LANG_CODE)" -AppleLocale "${LANG_CODE}_CH" >/dev/null
  sleep $(( 13 + SLOW )); xcrun simctl io "$UDID" screenshot --type=png "shots/$1.png"; echo "shot $1"; }
trial 4 c05-way -FAShowcase track -FAPage path
L=fr trial 10 c05-way-fr -FAShowcase track -FAPage path
# The other pages of the trial, when they change: TRIAL_ALL=1.
if [ -n "${TRIAL_ALL:-}" ]; then
trial 1 c01-welcome -FAShowcase track -FAPage welcome
trial 4 c02-home -FAShowcase track
for D in 1 2 3 4 5 7 9 13 14; do trial $D "c03-day$D" -FAShowcase track -FAPage day; done
for D in 4 13 14; do trial $D "c04-day$D-end" -FAShowcase track -FAPage day -FABottom 1; done
trial 4 c06-question -FAShowcase track-q -FAQuestionnaire foundation_d4_how_you_sleep -FAQStep 4
trial 1 c06-question1 -FAShowcase track-q -FAQuestionnaire foundation_d1_you_today -FAQStep 1
trial 2 c06-question-multi -FAShowcase track-q -FAQuestionnaire foundation_d2_how_you_eat -FAQStep 5
L=fr trial 4 c07-day4-fr -FAShowcase track -FAPage day
fi
