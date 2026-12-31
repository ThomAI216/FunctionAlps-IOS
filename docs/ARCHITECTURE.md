# Architecture — FunctionAlps native iOS

## 1. Position in the ecosystem
```
                      CM OS (Supabase: Postgres + Auth + Edge Functions + Storage)
                        ▲               ▲                ▲               ▲
   MEMBERS (web)  CLINICAL (web)   WEBSITE (web)    STUDIO (web)   ┌──── iOS (this) ────┐
   reads member   writes care plans  funnel           knowledge      │ replaces the Expo   │
   data           pushes to app                        library       │ patient app         │
                                                                     └─────────────────────┘
```
The iOS app is the **member's daily client**: the only writer of daily logs (meals,
check-ins), reader of the care plan pushed by clinicians, consumer of the library.
One account system (`auth.users`), one `patients`/`profiles` graph.

## 2. Layering (the rule everything else follows)
```
SwiftUI View            presentation only; switches on view-model state
   ↓
ViewModel (@Observable) per screen; owns loading/error/empty state; calls services
   ↓
Service                 MemberService, DashboardService, …; domain types in/out
   ↓
FunctionAlpsBackend     protocol of domain operations (currentMember, todaySummary, …)
   ↓
SupabaseBackend         the ONLY place that knows tables / RPCs / edge-function names
   ↓
PostgRESTClient · EdgeFunctionClient · SupabaseAuthClient   (plain URLSession, no SDK)
   ↓
CM OS
```
- Swapping CM OS for a FunctionAlps gateway (`api.functionalps.ch`, PRD §7/§40) means
  writing `GatewayBackend: FunctionAlpsBackend` and changing one line in
  `AppDependencies`. Features and view models do not change.
- We deliberately use **no Supabase Swift SDK**: the REST surface we need is four
  auth calls, PostgREST selects on the user's own rows, and edge-function POSTs.
  A vendor SDK in every feature is exactly the coupling PRD §6 forbids.

## 3. Authentication (PRD §17)
- `SupabaseAuthClient` — password grant, refresh grant, logout, user. GoTrue error
  bodies (new `error_code` and legacy `error`) map to `AppError`.
- `SessionManager` (actor) — persisted `AuthSession` in Keychain; `validAccessToken()`
  refreshes when < 60 s remain; a single in-flight refresh is shared so concurrent
  callers never double-rotate a refresh token; a rejected refresh clears the session.
- `AuthorizedRequester` — attaches the bearer, on 401 refreshes once and retries once.
- `AuthService` (main actor) — restore at launch (Keychain only, no network), sign in,
  sign out, `handleUnauthorized()` → flips `AppState.phase` exactly once.
- Face ID later unlocks the *local* session (PRD §18); it never replaces server auth.

## 4. Errors (PRD §43)
`AppError` is the whole vocabulary: offline · unauthorized · forbidden · notFound ·
validation · invalidCredentials · server · decoding · network · configuration · unknown.
`userMessage` is localized and safe; `debugDescription` goes to `os.Logger` only.

## 5. State
- `AppState.phase` (launching / signedOut / signedIn) is the only global state.
- Each screen's view model owns a `Loadable<T>`-style state. Shared in-memory caches are deliberately tiny and
  live in the service layer: `MemberCache` (inside `MemberService`: the resolved member / patient id, keyed by
  user id, 10 min TTL, one shared in-flight resolution, dropped on sign-out, profile writes and 401/403) and
  60 s staleness windows on Home / Trends / unlocks (`DataFreshness` is bumped by check-in and meal writes).
  Nothing is persisted; offline caching is Phase G — the seam is the service layer.
- Server is canonical; iOS holds a representation (PRD §12).

## 6. Design system (PRD §19)
`FAColor` / `FATypography` / `FASpacing` / `FACornerRadius` tokens; `FAButton`,
`FATextField`, `FACard`, `FASection`, `FAMetricCard`, `FAListRow`, `FALoadingState`,
`FAErrorState`, `FAEmptyState`, `FABrandMark`. Colour values mirror the Expo theme
(teal `#0D9488` brand — the Expo splash/notification colour) and are corrected from
the theme audit in `APP_MAP.md`.

- **Glass rule (owner, 2026-09-03):** every card on every screen — and the floating tab bar — is the see-through glass, and only that: `FACard` / `FAGlassSurface` (clear Liquid Glass on iOS 26, the web `GlassCard` "seethrough" veil before it). No `.regularMaterial`/`.ultraThinMaterial`, no tinted `.regular` glass (iOS 26 renders it as an opaque grey slab over a light wall), no solid card fills. New screens get the wall (`.faWall()`) + `FACard`s, nothing else.

- **Library data rule (2026-09-03):** the library is a SECOND CONSUMER of the members catalog — same tables and RPCs (`library_tracks`, `library_track_lessons`, `member_lesson_progress`, `member_library_list/get/stage`, `member_library_access`, `patient_track_priority`, `care_plans` + goals), read in parallel under the member's session. Only the catalog read may fail the tab (→ the labelled sample library, never an empty screen); every other read fails soft. The activation veils fail CLOSED (no row = every section veiled), the stage gate fails closed to `lead`. Rules live in `LibraryLogic` (pure, tested); `LibraryService` is the only IO.

- **Library home (owner, 2026-11-10):** the tab is built from `member_library_list` alone (the cards home: Foundation Track by day, For your habits, Watch, search). The list row's STUDIO tags are the contract (`day:N`, `minutes:N`, `foundation-track`, the pillar tag); the member's day is `member_track_status` through the shared `TrackService`; "read" is a `member_lesson_progress` row by slug. Habit cards (`habit_bank`, readable by members when active) feed Practice it, For your habits and Watch through `HabitsService` / `TrackService`. Rules live in `FoundationLibraryLogic` (pure, tested); views never touch a table.

- **YouTube in the app — the one web view (owner, 2026-11-10; rule 8 justification).** A habit's video can be a YouTube address (`habit_bank.resources`, `source: "youtube"`). YouTube's terms allow playing it only in YouTube's own player, and there is no native way to do that without a third-party package or leaving the app; so `YouTubePlayerView` is a minimal `WKWebView` (Apple's own framework — no package, no SDK) that loads the iframe embed page of that ONE video from `youtube-nocookie.com`: non-persistent data store (no cookies or storage survive the screen), every link and new window refused, nothing else loaded, only for a video the member tapped. Our own videos play with AVKit. This is not a wrapped web app (CLAUDE.md "Do not"): one embedded player on one screen. The screen alone may rotate (`PlayerOrientation`; the rest of the app stays portrait).

- **Show launch switch (owner, 2026-10-06):** `ShowFeature.comingSoon` (currently true) makes `ShowService` inert and the Library show a blurred "Coming soon" preview; see `docs/IOS_MIGRATION_MAP.md`. The rule below applies when it is false.

- **Living scenes (2026-12-29):** public read-only files, no sign-in (`Core/API/LivingFiles` owns the address; `bank.json` is the list and may change at any time (add, correct or withdraw a story without a release); every story file carries its fingerprint in its name and never changes; both made by CLINICAL `scripts/films/living/pack.py`; `LivingService` reads them with the system HTTP cache only, so a scene and its atlas never drift apart). The player's maths and state are pure (`LivingMotion` in `LivingClock.swift`, `LivingPlayback`, ported from the web's `player.js`: change both together); the drawing is one `.colorEffect` shader over a composed image (≤ 3000 px). No package, no web view; Orbi answers questions, the screen calls no model.
- **Show data rule (2026-10-03):** "The FunctionAlps Show" (Library → The show, `ShowEpisodeView`) reads the CLINICAL library API (`FA_CLINICAL_API_URL`) through `ClinicalAPIClient` — a second host, so it sends the member's bearer itself and never goes through `AuthorizedRequester` (a 401 there must not sign the member out). Every failure = no show data: the section hides and the rest of the Library is untouched. Experiment progress is the members web's own rows in `member_lesson_progress` (`show:<slug>:day:<n>`, track null) with the same rules applied client-side in `ShowLogic` (days in order, one per Zurich calendar day, the day must exist in the guide); the schedule maths (next live, the week, DST) run in Europe/Zurich, never in the phone's zone. Pure parts tested in `ShowLogicTests` / `ShowDecodingTests`. Reminders are local (`ShowReminders`, id prefix `show.exp.` so `LocalNotifications.apply` never wipes them).

- **Navigation rule (owner, 2026-09-04):** every screen hides the system navigation bar and draws its own `CenteredHeader`, which makes UIKit drop the edge swipe-back. `SwipeBackEnabler` (`.faSwipeBack()`) restores the interactive pop gesture on each tab's navigation controller, guarded so it never begins on a root screen. `MainTabView` applies it to the five roots and to every pushed route through `destination(_:)`, so a new route gets the gesture without doing anything; a screen presented as a sheet (capture, note editor) is dismissed with its own control, not the edge.

## 7. Environments (PRD §31)
`Config/{Development,Staging,Production}.xcconfig` → Info.plist → `AppEnvironment`.
Only non-secret values. Staging currently points at CM OS because no staging project
exists (flagged for the owner).

## 8. Security (PRD §30)
TLS only (`NSAllowsArbitraryLoads = false`), Keychain `AfterFirstUnlockThisDeviceOnly`,
no service-role or KEK material anywhere near the app, RLS + server-side ownership
checks are the authorization; the client never decides access.

## 9. Testing (PRD §44)
Swift Testing. Covered now: ISO-8601 decoding, `AppError` mapping, GoTrue client
(request shape, error shapes), `SessionManager` (restore, refresh, single-flight,
rejection, offline), `AuthorizedRequester` (401 retry, sign-out). Next: model
decoding fixtures from real rows, `MemberService`/`DashboardService` over
`MockTransport`.

## 10. Decisions log
| Date | Decision | Why |
|---|---|---|
| 2026-09-02 | XcodeGen, not hand-made pbxproj / Tuist | reviewable spec, smallest tool, agent-friendly |
| 2026-09-02 | No Supabase Swift SDK | PRD §6; REST surface is tiny; migration seam |
| 2026-09-02 | Bundle id `com.functionalps.patient` (proposed) | ships as an update to the existing App Store record; owner to confirm before first upload |
| 2026-09-02 | Password login only in v0.01 | the Expo app's Google OAuth needs a native redirect + ASWebAuthenticationSession; Phase A |
| 2026-09-02 | Milestone 1 reads only the member's own rows under RLS + calls existing edge functions | zero backend change for the proof (PRD §22) |
| 2026-09-25 | **Member-facing = iOS only.** No more web app for members: new member features ship in this repo, not in `FunctionAlps-MEMBERS` (web) or the Expo app (owner) | one client to keep true; the Expo app and MEMBERS become references/legacy; CLINICAL, STUDIO and WEBSITE stay web (the practice's tools and the funnel) |
| 2026-10-03 | The show is read from CLINICAL's public library API (a second host next to CM OS), progress written to `member_lesson_progress` like the web | the members dashboard already consumes these two routes and rows; no schema change, one rulebook for web and phone |
| 2026-09-25 | Lab results are read through ONE function, `get_member_lab_results()`, never through table selects | the approval edge lives in the database (a `security_invoker` view had widened member RLS on every table it joined — CLINICAL lesson); a named-column contract fails loudly when it drifts |
| 2026-11-10 | Library home as cards; YouTube played by a minimal `WKWebView` embed for that one video | the approved first-release library; YouTube has no native player, and a package would break rule 8 (justification in §6, "YouTube in the app") |
| 2026-10-02 | **Camera rep counting runs on the phone** (FunctionMotionKit: Apple Vision 2D pose → 1€ smoothing → per-exercise state machines), an explicit exception to rule 9 | it is sensor signal processing, not a health calculation: the brief's privacy model (docs/MOTION_TRACKING.md §19) forbids sending frames anywhere, so the counting cannot be server-side. Only the structured result (reps, duration, tracking confidence, `detector_version`) will leave the phone. No third-party package: Vision and AVFoundation are system frameworks; MediaPipe stays out until a foot exercise proves Vision insufficient |
| 2026-10-02 | FunctionMotionKit is a folder of the app target (`Sources/MotionKit/`), not a framework target | `fastlane beta` re-signs only the `FunctionAlps` target for distribution; an embedded framework would need its own signing setup. The boundary is kept by convention instead: everything outside `Camera/` and `AppleVisionPoseProvider.swift` is Foundation-only and must stay so (detectors never import Vision) |
| 2026-12-22 | A set's joints can leave the phone only as a file the member shares by hand (`MotionTrack`, joints and timings, no picture) | the thresholds must be tuned on real people before anything is stored on the server; saving to CM OS needs its own table, consent text and the owner's go |
| 2026-12-23 | The app and its widgets share one Keychain item (`OrbiShelf`), not an App Group file | the lines name supplements and habits: the Keychain is encrypted, stays on the phone, and needs no new capability in the developer portal. The session stays in the app's own group: the widget cannot read it |

## Training sessions: player clock, muscle map, no packages (2026-12-15)

- **The clock is pure.** `IntervalEngine` is a value-type state machine fed timestamps (`at:`); remaining time is computed from them, so a locked phone catches up exactly (`SessionPlayerModel.catchUp()` on foreground). The only timer is a 200 ms ticker in the view model. `Countdown` (timestamp based) is shared with the breathing pacer.
- **The muscle map is SwiftUI, not an image.** `BodyMapData` is generated by `Scripts/gen_body_map_swift.mjs` from CLINICAL's `body-map-data.ts` (react-native-body-highlighter, MIT, notice kept in the file); `SVGPath` is a ~200-line path-data parser (M L H V C S Q T A Z, arcs to cubics) so no SVG package is needed. `Canvas` fills the regions with theme tokens.
- **Tutorial video** reuses `YouTubePlayerView` (see the YouTube decision above) and AVKit; nothing loads until the member taps play.
- **No third-party package was added** (rule 8).

## Opening, sign-in, page changes (owner, 2026-12-28)

- **One scene from launch to Home**: `OpeningOverlay` lies over `RootView` (launch, member gate, Home's first read). `OpeningScript` holds every
  moment and decides when it lands, gives way or ends (tested); `OpeningStage` runs it; `OpeningDots` is the pure maths.
  First cold start of a day: `light` (the hour's light, the mountain out of its mist, then the day's circle from grey pills to its colours,
  left to right (`DialWake`), and only then Orbi's question; Home takes touches after about 3 s); later starts: `back` (about 2 s); after signing
  in: `crossing`; Reduce Motion or VoiceOver: `fade`; accessibility text sizes: never `light`.
- **It can never hold the app**: sign-in, consent, onboarding, an error, a link, a widget, Orbi or 9 seconds make it give way; a touch does too.
  Home's pieces (`.arrives(...)`) are hidden only while the overlay is there. It lands on the measured frames of the real orbs (`.tellsOpening`).
- The system's launch colour (`LaunchBackground`) is fixed, so every start begins on the same deep green, not on the hour's colour.
- **Sign-in** (`LoginView`, `SignInLook`): Home's picture and ground of the hour; a step with typing pales the picture.
- **Between tabs** (`TabDrift`): a picture of the old page fades, the new page's content comes in beside its ground. Real waits show
  `FAGatheringOrb` (in `FALoadingState`), never for a read under a quarter of a second.
- Pictures: `-FAShowcase opening -FAPage light|back|crossing -FAOpenAt <s> -FAHour <h>`, `sign-in`, `tab-change` (`Scripts/shoot_card.sh`).
- **Tasks** (`TaskOrb`, `TaskOrbMath`, owner, 2026-12-28): loose dots until done, the weave once done, in the ground's own colour (`TaskTones`). The
  nearer its hour (`TaskOrbMath.rush`), the livelier and brighter; a share between 0 and 1 weaves that share of the dots. On Home's day, the
  trial's steps, the supplements, the day's page. A busy main button shows the small gathering orb. The words beside it always say it too.

## The widgets' grounds and "Your day" (owner, 2026-12-28)

- **Grounds** (`DayScenery`): ridges, silk, sea of dots, the library's relief, constellation, and northern lights at night; one per light of the day,
  changing daily. They are pictures (`WidgetArt.xcassets`, `day-<kind>-<light>-<m|l>`), drawn over the whole widget: iOS takes a widget's own
  background away on a clear or tinted Home Screen, a full-colour picture stays. White words reach 4.5:1 where they stand. Orbi's widgets have
  them too, and Home's clouds as well.
- **"Your day"** has two widgets: the circle (`YourDay`) and the arc (`YourDayArc`, new). Wide: the day and a short list, no Orbi. Large: three
  things to do and one thin Talk button in the middle. No time left, no drawing of a muscle: the orb in the middle weaves with the day's actions.
- **One list** (`YourDaySnapshot.items`): the moment, what comes, what is still open, what is done. Ticks work on the widget (`OrbiTickIntent`).
- Never rename the kinds in `YourDayKind`: the phone would empty the widgets people already have.

