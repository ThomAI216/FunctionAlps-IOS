# The action cards on screen

Approved by the owner on 2026-12-24 ("Action cards is good for me like this"): seven pictures (the day, a card open, one being done, just
ticked, an action's own page, choosing one, the drawings). The data did not change: `habit_bank`, `habits`, `habit_completions`,
`track_activity`, `member_level_up`, the routine caps.

## Where things are
| What | Code |
|---|---|
| "Your actions" (`functionalps://actions`) | `Features/Actions/TodayActionsView`, `ActionDayList`, `ActionDayCard`, `ActionDoneCard`; the lines come from Home's `HomeRows` (`ActionItems`) |
| An action being done | `ActionDoingView`, `BreathCircle` |
| An action's own page | `ActionCardView`, `ActionPage`, `ActionLadderPath`, `ActionWeeksView`; a Foundation Track habit's page (`HabitPageView`) has the same head |
| Choosing one (`functionalps://bank`) | `ActionBankView`, `ActionPick`, `ActionAddMenu` |
| Which drawing, which colour | `Core/Actions/ActionSign`, `ActionLook` (pure, tested) |
| The drawings | `DesignSystem/Actions`: `ActionSignScene` (fifteen signs), `ActionScene` (days, breath curve, run, week, level, circle), shown by `ActionDrawing` |

## Rules
- **A drawing per kind of action** (`ActionSign`): from the words of the title in both languages, then the card's kind, then the pillar. An
  action that names none takes its family's. Its colour is its own where it stands out on the card, else white (`ink(on:)`).
- **A colour per signal** (`ActionSignal`: sleep, energy, focus, stress, mood, digestion): first what the practice says the action moves
  (`resources` kind `moves`), then the pillar and the title's words. It sorts and colours, it is never explained as an effect. To put a card
  under another signal, write its `moves` in CLINICAL.
- **One source for a breath** (`BreathPace`): the rhythm is read from the card's own steps. "In for 4 · hold 7 · out for 8" gives the
  circle and the curve those seconds; "a second, shorter breath in, then a long breath out" gives the approved sigh (3 s, 1 s, 5.6 s); numbers
  in the title ("4-7-8", "Box breathing, 4×4") count when the steps have none; a card that only follows the circle keeps the even 5 and 5; a card that says "at your own pace" and describes no rhythm
  has no words under the circle and no curve. The numbers on the curve are the numbers of the steps.
- **In place**, a card shows the first sentence of its why and **all** its steps (some are about safety); its page has the rest.
- **Start** counts for breathing cards, and for movement, mind and routine cards of 2 to 30 minutes. The cross records nothing. At the end a habit of the
  day is ticked, and the tick can be taken back.
- **Ticking** shows the days in a row and the next action from now on; "All your actions today" brings the list back.
- Every drawing goes through `LivingClock`: slower in Low Power Mode, still with Reduce Motion, at rest scrolled away and in the background
  (`docs/LIVING_GROUND.md`). White holds 4.5 to 1 anywhere on a card and on "To do" (`ActionCardContrastTests`).

## In the pictures, not in the data
- **Pause**: a habit has a `paused` status, but no member write for it. The page offers "Remove from my plan" for the member's own.
- **Changing the moment**: no member write either. The row says the moment and opens nothing.
- **A line of its own for the ladder's past dates**: only the current level has a date (`level_since`).

Showcase: `action-today`, `action-open`, `action-doing`, `action-done`, `action-level`, `action-pick`, `action-signs` (`ShowcaseActions`, on the
bank's real texts).
