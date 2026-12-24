# The living ground

The four main pages stand on one ground each, from edge to edge, with no sheet over it (owner, 2026-12-23, approved pictures; the colours, "Top les couleurs"). Code: `DesignSystem/Ground/`, shaders: `DesignSystem/Shaders/LivingGround.metal`.

## Which page has what
| Page | Colour | Drawing on it |
|---|---|---|
| Home, and the check-in | the hour's (below) | by day none; in the evening and at night a few stars. Home alone has the mountain, which melts into the ground |
| Trends | navy, lighter further down, navy coming back in patches | the tide: one under the score's curve (`LivingTide`, placed by the page), then half as strong every 400 points down the page |
| Library | dark green | linked points as a sheet that breathes: strong from the top to about 440, then faint every 760 points |
| Food | dark red into orange | scattered points with dense clusters at the edges, and the app's own molecules between them; quiet behind the title, half as strong along the left where headings begin |

## Home by the hour (`LivingSky.at`)
- Light from 5:30 to 17:24, dark otherwise. `LivingHour.isDark` is the one place that says so: the ground, the inks, the picture, `HomeTheme`, the bottom bar and the status bar all ask it.
- Colours are read between the rows 6:24 pink, 8:00 orange, 10:12 pale blue and cream, 12:30 blue, 16:00 green; 18:24 purple, 21:00 and 23:30 night blue. After midnight the 23:30 row stays. The 10:12 row is not in the approved boards: straight from orange to blue the middle of the morning turned beige.
- Light patches that breathe: none at dawn, full (1.25) from 10:30, 0.35 in the dark.
- Clouds: 1 at dawn, gone at 8:00; 0.24 in the early evening, up to 0.62 at 21:00. Stars: 0.15 until about 19:10, 0.5 from 20:36; no star ever changes place.
- Inks: `page.ink` and `page.muted` keep 4.5 to 1 on every part of Home's ground (tested in `LivingGroundTests`). On Trends and Food the lightest patches leave white about 3 to 1: large words only, or small ones on `groundPane()`. The curve's days stand straight on Trends' ground because it is still dark that high up (`PageGroundTests`).

## Using it
- Scrolling page: `.livingGround(.trends)` once, on the content inside the ScrollView, after `steadyWidth()`.
- A page that does not scroll: the same, on a view that fills the screen. Home's ground without the mountain is the default; only `HomePage` passes `mountain: true`.
- Home's ground now: `HomeClock.page()` (it keeps the showcase's hour), or `LivingPage.home(at:)`.
- `LivingTide(height:)` reaches both edges of the screen by itself; its highest crest is at its upper edge.
- `.groundGlass(page)` is a pane; `.groundPane(grey: true)` is the same glass over a neutral grey, for things in several colours (`FoodDayCard`); `.groundPane()` and `.stands(on:)` (`GroundInk.swift`) are for small words and shared pieces.

## How it is drawn, and how it rests
- `LivingGroundModifier` reads where the content stands and pushes the colours back by as much, so they are as large as the screen and stand still; the scroll and the page's length go into the shader. One picture dot per point, scaled up.
- The drawings are separate views at fixed places (`LivingPlan.regions`), in Canvas, a few paths each (`LivingBins`). Off screen they are not there at all.
- `LivingClock` gives the time, 12 times a second (the mountain 8, and only at the hours with clouds). It stops off screen, under another page or tab, in the background, with Reduce Motion and in Low Power Mode; the last two show one still moment.

Pictures: `home-dawn`, `home-noon`, `home-dusk`, `home-night` in the showcase; `-FAPage 2` for further down the page.
