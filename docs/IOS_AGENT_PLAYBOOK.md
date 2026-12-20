# iOS Agent Playbook — SwiftUI app, built without a Mac

A skill-style playbook for an AI coding agent that builds an iOS 17+ / Swift 6 / SwiftUI app,
possibly from Windows or Linux, with GitHub Actions as the only compiler.

## How to use this file (for the human)

1. Copy it into your repo, for example `docs/IOS_PLAYBOOK.md`.
2. In your agent's `CLAUDE.md` / `AGENTS.md`, add one line: "Before iOS work, read `docs/IOS_PLAYBOOK.md` → Skill 0 (Router), then only the skill your task needs."
3. The file is split into numbered skills. The agent should load Skill 0 and one other skill per task, not the whole file.
4. Replace the placeholders (`MyApp`, `<BUNDLE_ID>`, `<TEAM_ID>`, `<CERTS_REPO>`, `AppBackend`) with your own names once, at project start.
5. Labels used below: **[PROVEN]** = built and shipped in the app this was extracted from. **[STD]** = standard Apple guidance, not proven in that app. Treat [STD] items as "check against current Apple docs".

Stack assumed: iOS 17+, Swift 6 strict concurrency, SwiftUI only, `@Observable`, `NavigationStack` with typed routes, Swift Testing, XcodeGen, plain `URLSession`, no third-party packages.

---

## Skill 0 — Router and golden rules

### Which skill do I read?

| Task | Read |
|---|---|
| New project, `project.yml`, xcconfig, Info.plist, entitlements file | Skill 1 |
| "How do I build/test/see errors?" CI is red, CI minutes, simulator choice | Skill 2 |
| New feature, new service, where does code go, Swift 6 isolation error | Skill 3 |
| Login, tokens, Keychain, 401 handling, network client | Skill 4 |
| New screen, navigation, colours/glass, strings, accessibility | Skill 5 |
| Writing or fixing tests | Skill 6 |
| Push notifications, local reminders, notification taps, deep links | Skill 7 |
| HealthKit | Skill 8 |
| Signing, TestFlight, build numbers, screenshots, privacy manifest | Skill 9 |
| A weird error you cannot explain | "Traps we already paid for" (search the Symptom column first) |
| Spending too many tokens | "Token-saving habits" |

### The 10 golden rules (each with its reason)

1. **Views never touch the network.** View → ViewModel → Service → Backend facade → transport. Reason: swapping the backend later is one file, and views stay testable.
2. **Only the API layer knows endpoint, table or function names.** Reason: a rename or vendor swap touches one folder.
3. **Tokens live in the Keychain, never UserDefaults, never logs.** Reason: UserDefaults is readable in backups; logs get shared.
4. **No secret in any `.xcconfig`, Swift file or `Info.plist`.** The app ships only public URLs and publishable keys. Reason: everything in the bundle can be extracted.
5. **Every network screen renders loading / error / empty.** Unauthorized is handled once, globally. Reason: a blank screen is indistinguishable from a hang.
6. **Edit `project.yml`, then run `xcodegen generate`. Never hand-edit `*.pbxproj` or `.entitlements`.** Reason: generated files merge badly and drift from the spec.
7. **Capabilities need two things: an entitlement in `project.yml` AND the capability enabled on the App ID in the Apple developer portal.** Reason: the simulator CI build (signing off) passes; only the archive job fails.
8. **A wrapper's exit code is not a result.** Gate on the raw log ("BUILD SUCCEEDED", "TEST SUCCEEDED"). Reason: piped or wrapped build commands have returned green on real failures.
9. **A new test counts only after you have seen it fail for the right reason.** Reason: tests written against broken code pass vacuously.
10. **Batch fixes, then push once.** CI is your only compiler and macOS minutes cost 10× on private repos. Reason: each push is minutes of money and wall-clock time.

Also: no third-party package without a written justification; never change the bundle id after the first App Store Connect upload; no TestFlight upload without the owner's go; user-facing text goes through `String(localized:defaultValue:)`.

---

## Skill 1 — Project setup with XcodeGen

### First-30-minutes checklist

1. Write `project.yml` (template below). Add `*.xcodeproj/` to `.gitignore`. Run `xcodegen generate` (on CI, since you have no Mac).
2. Set `SWIFT_VERSION 6.0`, `SWIFT_STRICT_CONCURRENCY complete`, `SWIFT_UPCOMING_FEATURE_EXISTENTIAL_ANY YES` (so you write `any Protocol`), `STRING_CATALOG_GENERATE_SYMBOLS NO`.
3. Folder layout:
```
Sources/
  App/                      @main, AppDelegate, RootView, AppDependencies
  Core/{API,Authentication,Networking,Security,Errors,Utilities,Logging,Environment,<Domain>}
  Models/  Services/  Features/<Feature>/
  DesignSystem/{Tokens,Components}
  Resources/                Localizable.xcstrings, Assets.xcassets, Info.plist (generated)
Tests/{Core,Services,Support}
Config/                     Base/Development/Staging/Production.xcconfig, Local.xcconfig.example
```
4. Per-environment config → Info.plist keys → `AppEnvironment.fromBundle()` that **throws** if a value is missing. The app then shows a configuration-error screen instead of half-working.
5. Write `CLAUDE.md` with the golden rules above. Keep `docs/ARCHITECTURE.md` as a decision log (also where you justify any third-party package).
6. Create the CI workflow (Skill 2) before building features.
7. Decide the bundle id now. It cannot change after the first App Store Connect upload.

### `project.yml` template

```yaml
name: MyApp
options:
  deploymentTarget: { iOS: "17.0" }
  xcodeVersion: "26.0"
  createIntermediateGroups: true
configs: { Debug: debug, Staging: release, Release: release }
configFiles:
  Debug: Config/Development.xcconfig
  Staging: Config/Staging.xcconfig
  Release: Config/Production.xcconfig
settings:
  base:
    SWIFT_VERSION: "6.0"
    SWIFT_STRICT_CONCURRENCY: complete
    SWIFT_UPCOMING_FEATURE_EXISTENTIAL_ANY: YES
    STRING_CATALOG_GENERATE_SYMBOLS: NO
    CODE_SIGN_STYLE: Automatic          # the release lane flips to manual on CI
    MARKETING_VERSION: "0.1.0"
    CURRENT_PROJECT_VERSION: 1          # CI overwrites: latest TestFlight build + 1
    ENABLE_USER_SCRIPT_SANDBOXING: YES
    TARGETED_DEVICE_FAMILY: "1"
    ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
targets:
  MyApp:
    type: application
    platform: iOS
    sources: [{ path: Sources, excludes: ["**/.DS_Store"] }]
    info:                                # Info.plist is GENERATED from here
      path: Sources/Resources/Info.plist
      properties:
        ITSAppUsesNonExemptEncryption: false     # removes the export-compliance prompt at upload
        CFBundleIconName: AppIcon
        UIRequiresFullScreen: true               # needed if you do not declare all 4 orientations
        CFBundleLocalizations: [en, fr]
        CFBundleDevelopmentRegion: en
        NSCameraUsageDescription: "<one specific sentence: what, why, where data goes>"
        MY_API_BASE_URL: $(MY_API_BASE_URL)      # xcconfig value injected into Info.plist
    entitlements:                                # only what you actually use (see Skills 7, 8)
      path: Sources/Resources/MyApp.entitlements
      properties: {}
    settings:
      base: { PRODUCT_BUNDLE_IDENTIFIER: $(MY_BUNDLE_ID) }
      configs:
        Release: { EXCLUDED_SOURCE_FILE_NAMES: DebugOnlyFixture.json }   # keep debug fixtures out of shipped builds
    scheme: { testTargets: [MyAppTests], gatherCoverageData: true }
  MyAppTests:
    type: bundle.unit-test
    platform: iOS
    sources: [{ path: Tests }]
    dependencies: [{ target: MyApp }]
    settings: { base: { PRODUCT_BUNDLE_IDENTIFIER: $(MY_BUNDLE_ID).tests, GENERATE_INFOPLIST_FILE: YES } }
```

Rules:
- Regenerate after **any** yml change and after adding or removing Swift files.
- Extra Info.plist keys go in `info.properties`. `INFOPLIST_KEY_*` build settings cover only a subset.
- The app icon is a 1024×1024 image in the `AppIcon` asset catalog, plus `CFBundleIconName`. Missing icon = upload rejected.

### xcconfig layering and secrets

```
Base.xcconfig           bundle id, helpers, and:  #include? "Local.xcconfig"
Development|Staging|Production.xcconfig     #include "Base.xcconfig" + environment values
Local.xcconfig          git-ignored; holds only DEVELOPMENT_TEAM. Commit Local.xcconfig.example.
```
- CI writes the local file: `printf 'DEVELOPMENT_TEAM = %s\n' "$APPLE_TEAM_ID" > Config/Local.xcconfig`.
- xcconfig treats `//` as a comment, so URLs break. Workaround: `MY_SCHEME = https:/$()/` then `MY_API_URL = $(MY_SCHEME)host.example.com`.
- Only public URLs and **publishable/anon** client keys may live in xcconfig or Info.plist. No service keys, no private keys, no `.p8`.
- `.gitignore` minimum:
```
*.xcodeproj/
DerivedData/
build/
*.p8
*.p12
*.cer
*.mobileprovision
Config/Local.xcconfig
Config/Secrets.xcconfig
fastlane/*.json
```
- Real secrets live only in GitHub Actions secrets (names listed in Skill 9) and in your server's secret store.

---

## Skill 2 — Build and test without a Mac

### The loop

1. Edit Swift/YAML locally. Nothing compiles locally (no Xcode, no simulator, no signing).
2. Push to a branch that matches the workflow trigger (`main`, `feat/**`, or your agent's branch prefix). The workflow runs `xcodegen generate → xcodebuild build → xcodebuild test`.
3. Read the result with `gh` (below), fix, batch the fixes, push again. Repeat until green. Typical failures: compile errors, Swift 6 isolation errors, test-target compile errors.
4. Ship: push the tested commit to a `release/testflight` branch; fastlane archives, signs and uploads (Skill 9). Pushing a branch is the agent-drivable trigger; some agent git proxies block tags and cannot press "Run workflow".

Because you cannot compile locally: write small slices, run CI often, grep for an existing helper/extension/type name before adding one (duplicates break the build), and mark things "built, unverified by local build" in docs when that is true.

### Reading logs cheaply (standard `gh` usage)

```bash
gh run list --branch <branch> --limit 5                        # run id + status
gh run view <run-id> --json status,conclusion,jobs             # which job/step failed
gh run view <run-id> --log-failed | grep -E "error:|Fatal error|Expectation failed|✘" | head -50
gh run download <run-id> -n xcodebuild-logs -D /tmp/logs       # full log + Tests.xcresult
gh api repos/<owner>/<repo>/actions/runs/<run-id>/jobs         # step conclusions as JSON
gh api repos/<owner>/<repo>/actions/jobs/<job-id>/logs         # raw log of one job
```
Design the workflow so the first read is cheap: grep `error:` into the step output, and upload the full log as an artifact (7 days) for the deep read. Keep build and test as separate steps so you know which phase broke.

### Workflow essentials (`.github/workflows/ios.yml`)

```yaml
on:
  push: { branches: ["main", "feat/**", "release/testflight"] }   # NO `paths:` filter on push (see below)
  pull_request:
  workflow_dispatch: { inputs: { testflight: { type: boolean, default: false } } }
concurrency: { group: ios-${{ github.ref }}, cancel-in-progress: true }
defaults: { run: { working-directory: . } }
jobs:
  changes:                       # 20-second Linux job that gates the expensive macOS job
    runs-on: ubuntu-latest
    outputs: { code: ${{ steps.filter.outputs.code }} }
    steps:
      - uses: actions/checkout@v4
        with: { fetch-depth: 0 }
      - id: filter
        run: |
          # code=true unless every changed file is under docs/ or is *.md.
          # Fall back to code=true when: event != push, BEFORE is empty/zeros, or BEFORE is not in the clone.
          ...
  build-and-test:
    needs: changes
    if: needs.changes.outputs.code == 'true' && github.ref != 'refs/heads/release/testflight'
    runs-on: macos-15
    timeout-minutes: 40
```

Steps inside `build-and-test`:
```bash
# 1. Select the newest installed Xcode 26.x (App Store Connect requires the iOS 26 SDK for uploads)
sudo xcode-select -s "$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)"; xcodebuild -version
# 2. Generate
brew install xcodegen
printf 'DEVELOPMENT_TEAM = %s\n' "${APPLE_TEAM_ID:-}" > Config/Local.xcconfig && xcodegen generate
# 3. Pick a simulator by what exists. Never hardcode a device name.
NAME=$(xcrun simctl list devices available | grep -oE 'iPhone 1[6-9][^(]*' | head -1 | sed 's/ *$//')
NAME=${NAME:-iPhone 16}
# 4. Build. Assert on the LOG, not the pipe's exit code.
mkdir -p build; set -o pipefail
xcodebuild build -project MyApp.xcodeproj -scheme MyApp -configuration Debug \
  -destination "platform=iOS Simulator,name=$NAME" -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO -skipMacroValidation | tee build/xcodebuild-build.log | grep -E "error:|BUILD" || true
grep -q "BUILD SUCCEEDED" build/xcodebuild-build.log
# 5. Test: same flags + -resultBundlePath build/Tests.xcresult ; assert "TEST SUCCEEDED".
#    If it did not succeed, `tail -n 400` the UNFILTERED log first, then fail (bash -e would exit before you print it).
```
- Upload `build/*.log` and `build/Tests.xcresult` with `actions/upload-artifact@v4` and `if: always()`.
- `-skipMacroValidation` avoids Swift-macro trust errors in CI.
- The simulator job needs no secrets: `CODE_SIGNING_ALLOWED=NO` works with an empty team id.
- No dependency cache was needed because there were no packages. Add caching only if you add packages.

### Cost control

- macOS minutes bill at 10× on private repos (the free tier is roughly 200 macOS minutes). Options: make the repo public, or keep pushes few.
- Gate docs-only pushes with the Linux `changes` job. Use `cancel-in-progress`. One push per batch of fixes.
- Do not run the simulator job on the release branch: the release job archives the same commit (doubled minutes).
- A **`paths:` filter on `push`** can silently skip a push with an empty diff (a new branch equal to main), swallowing a release trigger. Filter inside a job instead.
- If jobs fail with "no runner assigned" or never start, you probably ran out of macOS minutes.

### "A wrapper's exit code is not a result"

A command piped through `tee`/`grep`, or wrapped by an output-filtering tool, can return 0 on a real failure. Three defences: `set -o pipefail`, write the unfiltered log to a file, then `grep -q "BUILD SUCCEEDED"` / `"TEST SUCCEEDED"` on the file. If neither string is present, treat it as failed, even with exit 0. A crashed test process prints no `✘`, so filtered output looks silent: print the log tail on failure.

---

## Skill 3 — Architecture

### Layering

```
View            presentation only; switches on view-model state
 ↓
ViewModel       @MainActor @Observable, one per screen; owns Loadable state + UI flags
 ↓
Service         domain types in/out; caching, freshness, orchestration
 ↓
AppBackend      protocol of domain operations ("todaySummary", "documents")
 ↓
ConcreteBackend the ONLY place that knows table / endpoint / function names
 ↓
RestClient · FunctionClient · AuthClient     all built on one HTTPTransport protocol
```
Swapping vendors = one new `AppBackend` implementation + one line in the composition root.
Business calculations stay on the server; Swift only formats.

### Skeletons

```swift
// Transport seam (also the test seam)
protocol HTTPTransport: Sendable { func send(_ r: HTTPRequest) async throws -> HTTPResponse }
struct HTTPRequest: Sendable, Equatable {
  var method: String; var url: URL; var headers: [String: String]; var body: Data?
}
struct URLSessionTransport: HTTPTransport { /* maps offline URLErrors → AppError.offline, others → .network */ }

// Backend facade. Add NEW methods in an `extension AppBackend` with a default implementation
// so existing test stubs keep compiling.
protocol AppBackend: Sendable { func items(ownerId: String) async throws -> [Item] }

// Service: single-flight load
@MainActor @Observable final class ItemService {
  private(set) var state: Loadable<[Item]> = .loading
  @ObservationIgnored private var inflight: Task<Void, Never>?
  private let backend: any AppBackend
  init(backend: any AppBackend) { self.backend = backend }

  func load(force: Bool = false) async {
    if let running = inflight { await running.value; if !force { return } }
    let t = Task { [weak self] in
      guard let self else { return }            // NOT `await self?.fetch()` (type becomes Task<()?, Never>)
      await self.fetch()
    }
    inflight = t; await t.value; inflight = nil
  }
  private func fetch() async { /* set state = .loaded / .empty / .failed */ }
}

// ViewModel: thin wrapper over service state + UI-only flags
@MainActor @Observable final class ItemsViewModel {
  var filter: Filter = .all
  private let service: ItemService
  init(service: ItemService) { self.service = service }
  var state: Loadable<[Item]> { service.state }
  func load(force: Bool = false) async { await service.load(force: force) }
}
```

### Composition root

`AppDependencies` is a `@MainActor @Observable` class built once. It builds transport → session manager → authorized requester → clients → backend → services, and is injected with `.environment(dependencies)`.
- Static factories: `live()`, `preview(signedIn:)`, and `#if DEBUG showcase()` (fake backend + in-memory session, used for screenshots).
- Wire cross-cutting closures at the end: `auth.onSessionEnded = { await items.invalidate(); … }` so sign-out drops every per-user cache.
- Services keyed by user: on each load ask "who is signed in?" and drop any state held for someone else. Singletons outlive sign-out.

### Errors

One `enum AppError: Error, Equatable, Sendable`: `offline, unauthorized, forbidden, notFound, validation(message:), invalidCredentials, server(status:), decoding(detail:), network(detail:), configuration(detail:), unknown(detail:)`.
- `userMessage`: localized, safe, never technical. `debugDescription`: logs only.
- `static fromStatus(_:body:)`: 401/403/404 mapped directly, 400/409/422 → `validation` (use the server's message), 5xx → `server`.
- Fail-soft vs fail-closed: secondary reads fail soft (section hides, error logged); permission/gating reads fail **closed** (error = "no access"); only the primary read fails the screen. Write the choice in the doc comment.

### Swift 6 strict concurrency patterns that worked

- View models, UI-facing services, `AppState`, `AuthService`, `AppRouter`, `AppDependencies`: `@MainActor @Observable final class`.
- Token/session owner: `actor SessionManager`. Pure logic: `struct`/`enum` with static funcs, `Sendable`, no isolation (testable synchronously).
- DTOs and domain models: `struct X: Sendable, Equatable, Decodable`. Backend protocols: `protocol X: Sendable`. Stateless structs are `Sendable` for free.
- Inject a clock into every time-dependent type: `now: @escaping @Sendable () -> Date = { Date() }`.
- Request builders are `@Sendable (String) throws -> HTTPRequest` (token → request) so a retry can rebuild with a fresh token.
- `JSONDecoder` is a class: expose `static var decoder: JSONDecoder { … }` (fresh per call), never a shared `static let`.
- Test doubles shared across tasks: `final class X: @unchecked Sendable` with `NSLock`; use `lock.withLock { }` (bare `lock()/unlock()` is unavailable in async contexts).
- Stored task/cache properties on an `@Observable` class that must not trigger UI: `@ObservationIgnored`.
- Logging context parameters: take `StaticString`, not `String`, for `os` log calls.
- A pure static helper that a `@MainActor` view calls, with a non-Sendable closure parameter: mark the helper `@MainActor`. Pure helpers called from sync tests off-main: mark `nonisolated`.
- UIKit is needed only for: the APNs token, notification taps, orientation lock. Use `@UIApplicationDelegateAdaptor`.
- Callbacks that wake the app before any screen exists: hand the service to a static on `AppDelegate` via `Task { @MainActor in … }`.

---

## Skill 4 — Auth and networking

### Keychain session store

```swift
protocol SessionStore: Sendable {
  func load() throws -> AuthSession?; func save(_ s: AuthSession) throws; func clear() throws
}
// Production: KeychainSessionStore. Tests/previews: InMemorySessionStore (@unchecked Sendable + NSLock).
```
- Keychain item: generic password, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (readable by background refresh, never in backups or on other devices).
- Write = `SecItemUpdate`; on `errSecItemNotFound` → `SecItemAdd`.
- A corrupt or old-format blob: delete it and return `nil`. It must never brick launch.
- Never log tokens. Log at most 8 characters of a user id.

### Actor session manager with single-flight refresh

```swift
actor SessionManager {
  private(set) var session: AuthSession?
  private var inflightRefresh: Task<AuthSession, Error>?

  func restore() -> AuthSession? { /* Keychain only, NO network: fast launch, works offline */ }

  func validAccessToken(leeway: TimeInterval = 60) async throws -> String {
    guard let cur = session ?? restore() else { throw AppError.unauthorized }
    return cur.isExpiring(within: leeway, now: now()) ? try await refresh(from: cur).accessToken : cur.accessToken
  }
  func forceRefresh() async throws -> String { /* used after a 401 */ }

  private func refresh(from cur: AuthSession) async throws -> AuthSession {
    if let t = inflightRefresh { return try await t.value }   // SINGLE-FLIGHT
    let t = Task { [auth] in try await auth.refresh(refreshToken: cur.refreshToken) }
    inflightRefresh = t; defer { inflightRefresh = nil }
    do { let fresh = try await t.value; try persist(fresh); return fresh }
    catch let e as AppError {
      if case .offline = e { throw e }          // offline keeps the session
      clearLocal(); throw AppError.unauthorized // a rejected token clears it
    } catch { clearLocal(); throw AppError.unauthorized }
  }
  func signOut() async { /* best-effort server logout, ALWAYS clearLocal() */ }
}
```
Why single-flight: refresh tokens usually rotate. Two concurrent refreshes make the second use an already-spent token and kill the session. Why offline must not sign out: a flaky connection would log users out.

### Retry once on 401

```swift
struct AuthorizedRequester: Sendable {
  func send(_ build: @Sendable (String) throws -> HTTPRequest) async throws -> HTTPResponse {
    let r1 = try await transport.send(try build(try await sessions.validAccessToken()))
    guard r1.status == 401 else { return r1 }
    let r2 = try await transport.send(try build(try await sessions.forceRefresh()))   // refresh once, retry once
    if r2.status == 401 { await sessions.clearLocal(); throw AppError.unauthorized }
    return r2
  }
}
```

### Restore at launch and the single sign-out path

```swift
@MainActor @Observable final class AuthService {      // the ONLY thing that flips AppState.phase
  var onSessionEnded: (@MainActor () async -> Void)?
  func restore() async { phase = (await sessions.restore()).map { .signedIn(userId: $0.userId) } ?? .signedOut }
  func signOut() async { await sessions.signOut(); await onSessionEnded?(); state.phase = .signedOut }
  func handleUnauthorized() async { await sessions.clearLocal(); await onSessionEnded?(); state.phase = .signedOut }
}
// AppState.Phase: launching, signedOut, signedIn(userId:)
// RootView switches on phase; .task { await auth.restore() }; the signed-in subtree gets .id(userId)
// so a new user never inherits the previous user's gate state.
```
Services rethrow `.unauthorized` (`if case .unauthorized = error { throw error }`) and swallow other errors only for fail-soft secondary reads.

### Networking details

- `HTTPRequest.json(...)` encodes with `convertToSnakeCase`; pass `snakeCase: false` for camelCase endpoints. Decode with `.convertFromSnakeCase` plus a custom ISO-8601 strategy that accepts fractional seconds (databases emit them).
- Every client method: `guard response.isSuccess else { throw AppError.fromStatus(...) }`; decode through one `JSON.decode` that wraps failures as `.decoding`.
- Writes ask the server to return the row(s); zero rows returned = failure, not success.
- Timeouts: 30 s request, 120 s resource. `waitsForConnectivity = false`. Send a User-Agent with the app version.
- ATS stays on (`NSAllowsArbitraryLoads: false`). Accept only `https` URLs from config.
- Row DTOs (`*Rows.swift`) are separate from domain models. Give them an explicit `CodingKeys`. Do not name a nested coding enum `Key` inside a `KeyedDecodingContainer` extension (it shadows the associated type).
- A second API host (different backend): its own client that sends its bearer itself and does **not** go through the 401 → sign-out path.

### Sign-in options (proven pattern)

- Password grant: always go to the password step. Do not branch sign-in vs sign-up on an "email exists?" lookup; servers close it (enumeration leak). Normalise emails (trim, lowercase) in one `EmailNormalizer`.
- Google: `ASWebAuthenticationSession` + PKCE with a custom URL scheme (the caller keeps the verifier, the code is exchanged).
- Sign in with Apple: native flow → id-token exchange with the raw nonce. Needs the capability on the App ID (Skill 9).
- Ownership and access are decided by the server (row-level security). The client never decides access and never sends an id it did not get from the backend for this user. Cached ids are caches, corrected from the server.
- If the same mailbox can produce two auth identities (different OAuth spelling), have the server return an explicit 409, and show a dedicated screen with Sign out. Do not map it to a generic "no connection".

---

## Skill 5 — SwiftUI screens

### Loadable state and state views

```swift
enum Loadable<V: Sendable & Equatable>: Sendable, Equatable { case loading, loaded(V), empty, failed(AppError) }
```
Design-system views (name them with your own prefix): `AppLoadingState(message:)`, `AppErrorState(title:message:retry:)` (icon + text + "Try again"; message = `error.userMessage`), `AppEmptyState(title:message:systemImage:)`.

```swift
struct ItemsView: View {
  @Environment(AppDependencies.self) private var deps
  @State private var model: ItemsViewModel?
  var body: some View {
    Group { if let model { content(model) } else { AppLoadingState() } }
      .task { if model == nil { model = ItemsViewModel(service: deps.items) }; await model?.load() }
  }
  @ViewBuilder private func content(_ m: ItemsViewModel) -> some View {
    switch m.state {
    case .loading: AppLoadingState()
    case .failed(let e): AppErrorState(title: "…", message: e.userMessage) { Task { await m.load(force: true) } }
    case .empty: ScrollView { AppEmptyState(title: "…", message: "…", systemImage: "tray") }
                   .refreshable { await m.load(force: true) }     // empty stays pull-to-refresh-able
    case .loaded: list(m)
    }
  }
}
```
Unauthorized is not a per-screen state (Skill 4: one global path to the login screen).
Keep `@ViewBuilder` closures free of branching side effects. Compute values outside the builder. If the compiler says "unable to type-check this expression in reasonable time", split it into named `let`s.

### Typed navigation

- One global `enum Route: Hashable` (cases carry ids or small Hashable payloads).
- `@MainActor @Observable AppRouter` holds one `[Route]` path per tab, the selected `tab`, and one-shot "pending" values consumed once then set to `nil`.
- Each tab: `NavigationStack(path: $router.homePath) { Root().navigationDestination(for: Route.self) { destination($0) } }`, with ONE `destination(_:)` switch shared by all tabs. Adding a route = one case + one switch arm.
- Helpers: `push(_:)` on the selected tab; `replace(with:)` to swap a finished flow screen so Back does not return into it; `openTab(...)` pops the stack and switches tab.
- Deep links and notification taps: `scheme://thing/<id>` → one `AppRouter.open(URL)` → a Route or a pending value. The destination screen consumes the pending value after its load finishes (`if case .loading = state { return }`), then clears it so Back does not re-open.
- Hiding the navigation bar for a custom header kills the edge swipe-back. Add a small `UIViewControllerRepresentable` that restores `interactivePopGestureRecognizer` (do not let it begin on the root), applied once in `destination(_:)`.
- Refresh on foreground: `@Environment(\.scenePhase)` + `.onChange`.

### Design tokens and one glass recipe

Tokens are enums with statics, one file each, and views use semantic names only:
- `AppColor`: `brand, accent, background, surface, ink, inkSecondary, inkMuted, separator, success, warning`, plus `Color(hex:)`.
- `AppTypography`: `.custom(name, size:, relativeTo: textStyle)` so Dynamic Type scales; semantic ramp `largeTitle, title, headline, body, callout, caption`. Register fonts in `UIAppFonts`.
- `AppSpacing` (xs…xl) and `AppCornerRadius`.
- Components: `AppButton`, `AppTextField`, `AppCard`, `AppListRow`, a glass-surface modifier, a wall/background modifier, the three state views.

Glass rule (a design decision that avoided repeated rework): **one surface recipe for every card and the tab bar.**
- iOS 26: `.glassEffect(.clear, in: shape)` over a white frost veil + hairline rim + soft shadow, inside `if #available(iOS 26.0, *)`.
- iOS 17–25 fallback: white veil gradient + sheen + rim. Never an opaque material.
- Banned: `.regularMaterial` / `.ultraThinMaterial`, tinted `.regular` glass (renders opaque grey over light backgrounds), solid fills, and **nested glass** (a second `glassEffect` inside a card gives a milky slab; use an `inset` variant: faint fill + hairline).
- Frost amount depends on the background behind it. Make it a function of the background, not per screen.
- A new screen = background modifier + cards, nothing else.

### Localization

- Every user-facing string: `String(localized: "feature.screen.element", defaultValue: "English text")`. Interpolation inside `defaultValue:` works (`"\(n) items"`).
- Catalog `Resources/Localizable.xcstrings`: source language `en`, each key has `en` and `fr` units (add the languages you ship), `state: translated`.
- Localize `AppError.userMessage` and formatters too.
- Time-zone-sensitive business logic uses an explicit zone, never the phone's.
- No invented domain wording in Swift: copy it from the reference app or the backend.
- Usage-description strings (permissions) can be localized in `InfoPlist.xcstrings` [STD].

### Accessibility checklist

- [ ] Fonts via `relativeTo:` (Dynamic Type). No fixed heights on text containers.
- [ ] Decorative icons `.accessibilityHidden(true)`; icon-only buttons have `.accessibilityLabel`.
- [ ] Loading state: `.accessibilityElement(children: .combine)` + a label.
- [ ] Status never by colour alone: pair it with text or an icon.
- [ ] Sheets have an explicit dismiss control. Tap targets ≥ 44 pt.
- [ ] Do not rely on blur for legibility (reduce transparency); the frost veil keeps text readable.

---

## Skill 6 — Testing with Swift Testing

Setup: `import Testing`, `@testable import MyApp`. The test target must import everything it uses (for example `import CoreGraphics`), or the whole target fails to compile.

### Fakes via protocol seams

- `MockTransport: HTTPTransport, @unchecked Sendable`: `NSLock`, `enqueue(status:json:)`, `enqueue { req in … throw AppError.offline }`, records `requests`, optional `delayNanoseconds` to overlap concurrent calls, returns status 599 "no scripted response" when the queue is empty, exposes `requestCount`.
- `Fixtures` enum: `environment`, `tokenJSON(access:refresh:)`, `session(expiresAt:)`.
- `StubBackend: AppBackend, @unchecked Sendable` with settable vars (`items`, `itemsFail`) to drive services into loaded / empty / failed.
- `InMemorySessionStore` and injected clocks (`now:`).
- Put business rules in pure `enum XLogic { static func … }` so they test without any mock. Model timers and clocks as value-type state machines fed timestamps (a locked phone catches up on foreground).

### Example test (single-flight refresh)

```swift
@Suite("SessionManager") struct SessionManagerTests {
  @Test func concurrentCallersShareOneRefresh() async throws {
    let transport = MockTransport(); transport.delayNanoseconds = 50_000_000
    transport.enqueue(status: 200, json: Fixtures.tokenJSON(access: "a2", refresh: "r2"))
    transport.enqueue(status: 200, json: Fixtures.tokenJSON(access: "a3", refresh: "r3"))
    let m = makeManager(store: InMemorySessionStore(session: .expiring(in: 10)), transport: transport)
    async let a = m.validAccessToken(); async let b = m.validAccessToken()
    let (ta, tb) = try await (a, b)
    #expect(ta == "a2" && tb == "a2")
    #expect(transport.requestCount == 1)
  }
  @Test func noSessionThrowsUnauthorized() async {
    await #expect(throws: AppError.unauthorized) { _ = try await emptyManager().validAccessToken() }
  }
}
// UI-state services: @Suite @MainActor struct …
// if case .empty = s.state {} else { Issue.record("expected .empty, got \(s.state)") }
```

### What is worth covering

Date decoding (fractional seconds), `AppError` mapping, auth request/error shapes, session restore/refresh/single-flight/rejection/offline, the 401 retry, per-service loaded/empty/failed, "another user never sees the previous user's cache", backend request shape (assert the query items you send), and every pure logic enum.

### See the test fail first

1. Write the test.
2. Break the code under test on purpose (or comment out the fix), push, confirm CI reports the expected `✘` / "Expectation failed".
3. Restore, push, confirm green. Batch this with other work so it is one extra push, not three.

Gotchas: do not nest `#require` inside another `#require` (recursive macro expansion; split into separate statements). Tests must not touch `@MainActor` constants off the main actor: run the test `@MainActor` or make the helper `nonisolated`. Compare against plain expected words, not format strings. When reference data changes, update expected counts in a commit whose message says why.

---

## Skill 7 — Push notifications end to end

Decide first: **local reminders only** (no server, no APNs key, no capability needed) versus **remote push**. Start local. It is much cheaper. Remote push needs a server that can sign APNs requests.

Important: the simulator CI build has signing off, so entitlement and capability errors appear only in the archive/TestFlight job. Plan for that.

### A. Remote push, step by step

1. **Developer portal (human, once):** Identifiers → your App ID → Capabilities → tick *Push Notifications* → Save. Do this **before** pushing code that carries the entitlement.
2. **APNs auth key (human, once):** Keys → `+` → tick *Apple Push Notifications service* → Register → download the `.p8` **once** (it cannot be re-downloaded). Note the Key ID. You also need the Team ID.
   Store on your server as secrets (names): `APNS_TEAM_ID`, `APNS_KEY_ID`, `APNS_KEY_P8` (base64 on one line: `base64 -i AuthKey_X.p8 | tr -d '\n'`), `APNS_TOPIC` (= bundle id). Never paste the `.p8` in chat or commit it.
3. **Entitlement in `project.yml`:**
```yaml
    entitlements:
      path: Sources/Resources/MyApp.entitlements
      properties:
        aps-environment: production      # see "Sandbox vs production" below
```
4. **Ask permission at a meaningful moment** (first useful action, or a Settings toggle), never at launch. Register for remote notifications only if granted:
```swift
func askIfNeeded() async {
  let center = UNUserNotificationCenter.current()
  guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
  _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
  if await center.notificationSettings().authorizationStatus == .authorized {
    UIApplication.shared.registerForRemoteNotifications()   // main actor
  }
}
// Also refresh the authorization status on every foreground: the user may change it in Settings.
```
5. **Delegate adaptor and token callback:**
```swift
@main struct MyApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  var body: some Scene { WindowGroup { RootView() } }
}
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  @MainActor static var notifications: NotificationService?     // assigned once dependencies exist
  func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    UNUserNotificationCenter.current().delegate = self           // MUST be set before launch finishes (cold-start taps)
    return true
  }
  func application(_ a: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken t: Data) {
    Task { @MainActor in Self.notifications?.deviceTokenReceived(t) }
  }
  func application(_ a: UIApplication, didFailToRegisterForRemoteNotificationsWithError e: Error) { /* log it */ }
}
```
6. **Upload the token:** hex-encode it (`token.map { String(format: "%02x", $0) }.joined()`) and upsert it on the user's row with `apns_environment`, app version, time zone, platform. Keep it as `pendingToken` and flush once the user id is known (the token can arrive before sign-in completes). Upload on every launch and foreground; tokens rotate.
```swift
#if DEBUG
let apnsEnvironment = "sandbox"
#else
let apnsEnvironment = "production"
#endif
```
7. **Server skeleton** (Deno/TypeScript, token-based auth, HTTP/2 to APNs):
```ts
// ES256 provider JWT from the .p8. APNs rejects tokens older than 1 h and over-frequent refreshes: cache ~50 min.
async function apnsJwt() {
  const pem = atob(P8_B64).replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), c => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const header = b64url(JSON.stringify({ alg: "ES256", kid: KEY_ID }));
  const claims = b64url(JSON.stringify({ iss: TEAM_ID, iat: Math.floor(Date.now() / 1000) }));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key,
                new TextEncoder().encode(`${header}.${claims}`)));   // WebCrypto returns raw r||s, which JWS ES256 wants
  return `${header}.${claims}.${b64url(sig)}`;
}
const host = row.apns_environment === "sandbox" ? "https://api.sandbox.push.apple.com" : "https://api.push.apple.com";
const res = await fetch(`${host}/3/device/${token}`, {
  method: "POST",
  headers: { authorization: `bearer ${await apnsJwt()}`, "apns-topic": BUNDLE_ID, "apns-push-type": "alert",
    "apns-priority": "10", "apns-expiration": String(Math.floor(Date.now() / 1000) + 86400),
    ...(collapseId && { "apns-collapse-id": collapseId.slice(0, 64) }) },
  body: JSON.stringify({ aps: { alert: { title, body }, sound: "default", "thread-id": threadId, category },
                         route: "myapp://some/path", notification_id: id }),
});
if (res.ok) markDelivered(id);
else {
  const reason = (await res.json().catch(() => ({}))).reason;
  if (res.status === 410 || ["BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"].includes(reason)) clearStoredToken();
}
```
   Server design points that worked:
   - Trigger path: a database trigger calls the function with a shared-secret header. The function skips platform JWT verification but **fails closed** on the secret. Add a ~15-minute sweep for rows never delivered.
   - Per-category opt-outs and quiet hours (evaluated in the user's time zone) are checked server-side.
   - **Content-free payload** (generic title/body; the `route` carries the meaning) when the data is sensitive.
   - Idempotency via a `delivered_at` column. Delete the token on 410 / `BadDeviceToken` / `Unregistered` / `DeviceTokenNotForTopic`.
   - Any code that writes a notification row must either go through the push trigger or carry a `route`; otherwise nothing is sent or nothing opens. The app can derive a fallback route from the row's kind (`NotificationRouting.route(data:)`).
8. **Test on a real device only** (push does not work in CI simulator flows). Trigger from the real backend path and confirm both the row and the banner.

### Sandbox vs production

- Debug builds run from Xcode with dev signing get a **sandbox** token. TestFlight and App Store builds get a **production** token. Sending a token to the wrong host returns `BadDeviceToken`.
- The app reports its environment via `#if DEBUG` and the server picks the host from the stored value. The YAML may hardcode `aps-environment: production`; with automatic/Xcode signing the value is rewritten by the profile for dev builds [STD]. Do not read that as "debug is broken".
- Topic = bundle id. A mismatch gives `DeviceTokenNotForTopic`.
- Verify the final path with a TestFlight build (production token), not only a debug build.

### B. Taps, actions, foreground — use the completion-handler delegate forms

Swift 6 traps if you use the `async` delegate methods on a main-actor class (the notification centre calls from its own queue; the executor check crashed on tap). Use completion handlers, mark them `nonisolated`, read `userInfo` on the calling queue, call the completion handler immediately, then hop to the main actor:

```swift
nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
    withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
  done([.banner, .sound, .list])
}
nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
    withCompletionHandler done: @escaping () -> Void) {
  let action = r.actionIdentifier
  let route = (r.notification.request.content.userInfo["route"] as? String).flatMap(URL.init(string:))
  done()                                                     // answer the centre first
  Task { @MainActor in Self.handle(action: action, route: route) }
}
@MainActor static var router: AppRouter? { didSet { flushPending() } }
@MainActor static var pendingRoute: URL?
@MainActor static func handle(action: String, route: URL?) {
  guard let route else { return }
  if let router { Task { await Task.yield(); router.open(route) } }   // let SwiftUI finish the foreground transition
  else { pendingRoute = route }                                      // cold start: UI not ready; RootView drains it
}
```
- **Deep link** = custom-scheme URL (`myapp://feature/id`) parsed by ONE router (`AppRouter.open(URL)`), which pushes typed routes. The same router serves notification taps, universal links and `onOpenURL`.
- **Cold start:** keep `pendingRoute`, `pendingNotificationId` and a pending-actions queue. Replay them in the `didSet` of the static that receives the router or service. Action buttons that act without UI (for example "Taken") must work on cold start in the background, hence the queue.
- Pushes without a `route`: a pure, tested `NotificationRouting.route(data:)` maps the stored row's kind to a route. Fallback = just open the app.
- `await Task.yield()` before `router.open` avoids changing navigation in the middle of a background → foreground commit.
- Clear a delivered banner when the user does the thing in-app: `removeDeliveredNotifications(withIdentifiers:)`. Call `setBadgeCount(0)` on foreground.

### C. Local reminders — a pure planner plus a thin scheduler

- `NotificationPlanner.plan(prefs:state:) -> [Planned]` is pure and unit-tested. A `Planned` carries id, kind, fireAt, title, body, route, threadId, extras. Rules live here: never remind for something already done; quiet hours shift or drop; user preferences.
- `LocalNotifications.apply(plan)` makes the pending set equal the plan: list pending ids, remove stale, add missing. **Prefix every id** (`app.`) so you never touch foreign requests. Use a separate prefix for one-off snoozes and exclude them from the stale sweep.
- Re-plan on every foreground and after every state change (log, check-in, toggle). Use calendar triggers with `repeats: false`, rebuilt each time: `UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)`. iOS keeps at most 64 pending requests, so plan only a few days ahead [STD].
- Retired reminder kinds: keep the enum case so `apply()` still recognises and clears requests an older build left pending.
- Categories and actions: register with `setNotificationCategories` at init. Action `options: []` runs in the background without opening the app (for example "Later" = snooze +30 min); `.foreground` opens the app.
- `userInfo` carries `route`, `kind` and small string extras; `threadIdentifier` groups.

---

## Skill 8 — HealthKit

Everything here is [PROVEN] unless marked. Dev reality: HealthKit cannot be tested in CI, so test the pure mapping code in CI and the rest on a real device.

1. **Portal (human):** enable the HealthKit capability on the App ID **first**. `match` regenerates profiles but cannot add capabilities; otherwise the archive fails with "Provisioning profile doesn't include the com.apple.developer.healthkit entitlement".
2. **Entitlements (`project.yml`):**
```yaml
      properties:
        com.apple.developer.healthkit: true
        com.apple.developer.healthkit.access: []              # empty = no clinical records
        com.apple.developer.healthkit.background-delivery: true   # needs no UIBackgroundModes entry
```
3. **Usage strings (`info.properties`):** `NSHealthShareUsageDescription` is required. Be specific: list the data types, why, and say whether anything is written back. `NSHealthUpdateUsageDescription` only if you write; the app extracted here set it to a "does not write" sentence to satisfy validation when both entitlement keys were declared [STD: add only if the build requires it]. A missing key crashes on the request.
4. **Authorization:**
```swift
guard HKHealthStore.isHealthDataAvailable() else { return }   // false on some iPads and simulators
try await store.requestAuthorization(toShare: [], read: types)
```
   Apple shows the sheet once per type set; later calls return immediately.
5. **Read denial is invisible by design.** HealthKit never tells you whether read access was granted; a denied type just returns no data. So "connected" must be **your own recorded flag** (set when the user taps Connect). Never infer it from query results. When data is empty, show a hint to open Health → Sharing.
6. **Queries (modern async API):**
   - Daily aggregates: `HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type:predicate:), options: .cumulativeSum` or `.discreteAverage, anchorDate: startOfDay(end), intervalComponents: DateComponents(day: 1))` then `.result(for: store)`. Counts, energy, distance → `cumulativeSum`. Heart rate, HRV, SpO2, weight → `discreteAverage`.
   - Samples: `HKSampleQueryDescriptor(predicates: [.categorySample(...)] or [.workout(...)], sortDescriptors: [SortDescriptor(\.startDate)])`.
   - Units: `percent()` returns 0–1 (×100 for SpO2 and body fat); heart rate `count()/minute()`; HRV SDNN `secondUnit(with: .milli)`.
   - Sleep: map `HKCategoryValueSleepAnalysis` (`inBed`, `awake`, `asleepCore/Deep/REM/Unspecified`, and handle `@unknown default`). Third-party apps often write only `inBed`/`unspecified`. Group samples into nights by a gap (> 3 h = new night). Keep provenance (`sample.uuid`, `sourceRevision.source.bundleIdentifier`) so server-side upserts are idempotent.
   - Apple Watch data lives in the phone's HealthKit: reading the store covers the Watch without a Watch app.
7. **Background delivery:**
   - One `HKObserverQuery` per type + `store.enableBackgroundDelivery(for:frequency:)`.
   - **Always call the observer's `completion()`**, or delivery stops.
   - Steps are capped at hourly.
   - **Re-arm at every launch** (in `App.init`) if the user previously connected.
   - Coalesce overlapping sync calls (wake-ups arrive in bursts).
   - Does not run in the Simulator; test on a device.
8. **Do not:** write to Health unless you need to; send raw HealthKit data to third parties or AI without explicit consent; infer "connected" from data; compute clinical or health scores in Swift (do it server-side, Swift formats); put health values in push text or logs; invent clinical wording in Swift.
9. **Consent before collect (good pattern):** show the Connect button only once the current privacy-policy version (read from your backend) covers it; before that, show a "coming" message.
10. Unit-test the pure mapping (night assembly, provenance) with plain structs.

### Other permissions (same pattern)

Camera, microphone, speech recognition and Health each need a specific, honest `*UsageDescription` (what, why, where data goes). Request lazily at the point of use, never at launch. Handle "denied" by explaining and linking to `UIApplication.openSettingsURLString`. Missing key = crash on request. Other capabilities follow the same two-part rule (entitlement + portal): Sign in with Apple `com.apple.developer.applesignin: [Default]`; universal links `com.apple.developer.associated-domains: [applinks:<domain>]` plus an `apple-app-site-association` JSON file at `/.well-known/` on your site (no redirect, appID `<TEAM_ID>.<BUNDLE_ID>`) [STD for the association file]. Add capabilities one at a time, each with a product reason.

---

## Skill 9 — Signing, TestFlight and release

### One-time human setup (browser only)

1. developer.apple.com → Identifiers → create an explicit App ID `<BUNDLE_ID>` with every capability you use (Push, HealthKit, Sign in with Apple, Associated Domains).
2. appstoreconnect.apple.com → My Apps → New App (same bundle id) → create a TestFlight **internal** group.
3. Users and Access → Integrations → App Store Connect API → generate a Team key with role *App Manager*. Download the `.p8` once. Note the Key ID and Issuer ID.
4. Create an empty **private** repo `<CERTS_REPO>` and a GitHub personal access token with repo scope.
5. Add repository secrets (**names only here**):
   `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` (`base64 -w0 AuthKey_X.p8`), `MATCH_GIT_URL`, `MATCH_GIT_BASIC_AUTHORIZATION` (base64 of `user:PAT`), `MATCH_PASSWORD` (a new passphrase you choose).
6. The team **Account Holder** must have accepted the latest Program License Agreement (App Store Connect / developer portal banner). Until then `match` and every API call fail with "PLA Update available". Only the Account Holder can fix it; push again afterwards.

No Apple ID or 2FA is involved: auth is the App Store Connect API key. Certificates are stored encrypted in the private repo, so a throwaway CI runner can sign.

### fastlane files

`Gemfile`: `source "https://rubygems.org"` / `gem "fastlane"`.
`Appfile`: `app_identifier("<BUNDLE_ID>")`, `team_id(ENV["APPLE_TEAM_ID"])`.
`Matchfile`: `git_url(ENV["MATCH_GIT_URL"])`, `storage_mode("git")`, `type("appstore")`, `readonly(false)`.

```ruby
lane :beta do
  setup_ci                                              # temporary keychain on the runner
  api_key = app_store_connect_api_key(
    key_id: ENV.fetch("ASC_KEY_ID"), issuer_id: ENV.fetch("ASC_ISSUER_ID"),
    key_content: ENV.fetch("ASC_KEY_P8_BASE64"), is_key_content_base64: true,
    duration: 1200, in_house: false)
  match(type: "appstore", api_key: api_key, app_identifier: [BUNDLE_ID], readonly: false, force: true)
  update_code_signing_settings(path: PROJECT, use_automatic_signing: false, team_id: ENV.fetch("APPLE_TEAM_ID"),
    targets: ["MyApp"], code_sign_identity: "Apple Distribution", bundle_identifier: BUNDLE_ID,
    profile_name: ENV.fetch("sigh_#{BUNDLE_ID}_appstore_profile-name"))
  latest = (latest_testflight_build_number(api_key: api_key, app_identifier: BUNDLE_ID, initial_build_number: 0) rescue 0)
  increment_build_number(build_number: latest + 1, xcodeproj: PROJECT)     # build number lives in CI, not in git
  build_app(project: PROJECT, scheme: "MyApp", configuration: "Release", export_method: "app-store",
            output_directory: "build", xcargs: "-skipMacroValidation")
  upload_to_testflight(api_key: api_key, app_identifier: BUNDLE_ID,
    skip_waiting_for_build_processing: false, wait_processing_timeout_duration: 2400,
    uses_non_exempt_encryption: false,
    distribute_external: false)   # true (+ groups: [...]) only on the owner's explicit go
end
```
CI job: `brew install xcodegen; gem install bundler; bundle install;` write `Local.xcconfig`; `xcodegen generate; bundle exec fastlane beta`, with the secrets passed as env vars and `FASTLANE_SKIP_UPDATE_CHECK=1`. Only this job needs secrets.

- Automatic signing in the yml for development; the lane switches the project to manual + the match profile at build time. `match` is overkill on one Mac you own but is the way to sign on an ephemeral runner.
- `match(readonly: false)` is needed for the first run (it creates the certificate). `force: true` refreshes the profile after a capability change, but cannot add the capability itself (portal first).

### Build numbers and versions

- Never store the build number in git. Always `latest_testflight_build_number + 1`. Never reuse a number.
- `MARKETING_VERSION` is bumped by hand when the feature set changes.
- Expire bad builds in App Store Connect; old builds are not auto-expired.

### Release trigger (agent-drivable)

`git push origin main:release/testflight` (or `workflow_dispatch` with `testflight=true`). The agent cannot re-run a job, so push again after fixing a secret or agreement problem. Keep the simulator job off this branch.
Rule: do not upload to TestFlight without the owner's go.

### Distribution

- **Internal testers** (up to 100 team members, no review) get builds automatically.
- **External groups** need Beta App Review and an explicit `distribute_external`. Keep it opt-in per run (for example a marker in the tip commit message read by CI). In the source project, members stayed on an old build for several builds because only internal distribution had been happening; make that a visible, deliberate choice.
- Archive requirements that bit us: iOS 26 SDK (Xcode 26.x), 1024² icon + `CFBundleIconName`, `UIRequiresFullScreen: true` when portrait-only, `ITSAppUsesNonExemptEncryption: false`.

### Screenshots automation (no Mac, [PROVEN])

- A separate workflow triggered only when the pushed commit message contains a marker such as `[screens]`, or by `workflow_dispatch` with an input. Use `concurrency: { cancel-in-progress: false }` (queue, never cancel; an unrelated later push would otherwise kill a running shoot).
- The app has a **Debug-only showcase mode**: launch argument `-AppShowcase <screen-name>` renders fixture data for any screen with no network or login. Exclude the fixtures from Staging/Release via `EXCLUDED_SOURCE_FILE_NAMES`.
- Runner steps: select Xcode → xcodegen → pick an `iPhone 1x Pro` UDID from `simctl list` → build Debug for `-destination id=<UDID>` → `simctl boot` + `bootstatus -b` → `simctl ui <UDID> appearance light` → `simctl status_bar <UDID> override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3` → `simctl install`.
```bash
shoot(){ xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
  SIMCTL_CHILD_TZ="$TZONE" xcrun simctl launch "$UDID" "$BUNDLE" -AppShowcase "$2" -AppleLanguages "(en)" -AppleLocale "en_US"
  sleep "${3:-9}"; xcrun simctl io "$UDID" screenshot --type=png "shots/$1.png"; }
```
- `SIMCTL_CHILD_<VAR>` passes environment variables into the launched app (used to fake a time zone). Other language: `-AppleLanguages "(fr)" -AppleLocale fr_CH`. Large sets: a TSV (`name<TAB>args`) plus a loop script.
- Upload `shots/*.png` as an artifact (14 days), download with `gh run download`, then **look at them**: it is the agent's only way to see the UI. Tune the per-shot sleep (8–14 s; slower on data-heavy screens).

### Privacy manifest and App Privacy labels

- **[STD, not proven in the source repo]** Apple requires a `PrivacyInfo.xcprivacy` for apps and SDKs that use "required-reason" APIs (UserDefaults, file timestamps, system boot time, disk space). If you use UserDefaults, declare it under `NSPrivacyAccessedAPITypes` (UserDefaults reason code `CA92.1`) and list collected data under `NSPrivacyCollectedDataTypes`. Having no third-party SDKs keeps it short. Add the file under `Sources/Resources` (XcodeGen picks it up) before the first review.
- **[STD]** App Privacy "nutrition labels" are filled in manually in App Store Connect by the owner. Make them match what the code actually collects before every release.
- In the source app the labels declared health/fitness data as *App Functionality*, linked to identity, no tracking [PROVEN as a decision, filled by hand].
- Keep health data off analytics and ad paths.

### Optional / not worth the time

Xcode-integrated agent tooling and XcodeBuildMCP only matter if a Mac appears. Cloud Mac rental, Codemagic or Xcode Cloud are alternatives with bigger free tiers. A Windows Swift toolchain can type-check Foundation-only code, not SwiftUI. "No CI before the first manual upload" was the original plan; in practice CI-first (match on the runner) worked on the first push.

---

## Traps we already paid for

| Symptom | Cause | Fix |
|---|---|---|
| App Store Connect rejects upload: "SDK version issue" | Built with an older Xcode/SDK | Select `Xcode_26*` on the runner (`xcode-select`) |
| `match` / API calls fail "PLA Update available" | Apple agreement not accepted | Account Holder accepts it in the portal/App Store Connect; push again |
| `match` finds no certificate on first CI run | `readonly: true` | `readonly: false`; later runs reuse; `force: true` after capability changes |
| Archive fails: profile lacks `com.apple.developer.healthkit` / `aps-environment` / associated-domains / Sign in with Apple | Capability not enabled on the App ID; simulator CI has signing off so it never showed | Enable the capability in the portal before pushing the entitlement; comment this next to each entitlement in `project.yml` |
| Upload rejected: missing icon / orientations / export-compliance prompt | No 1024² icon or `CFBundleIconName`; not all orientations declared; encryption key absent | Icon in `AppIcon` catalog + `CFBundleIconName`; `UIRequiresFullScreen: true`; `ITSAppUsesNonExemptEncryption: false` |
| A push to a new branch skipped CI, swallowing the release trigger | `paths:` filter on `push` with an empty diff | No path filter; gate inside a Linux job that falls back to `code=true` |
| Same commit compiled twice on release | Simulator job also ran on the release branch | `if: github.ref != 'refs/heads/release/testflight'` |
| Jobs fail "no runner assigned" | macOS minutes exhausted (10× on private repos) | Public repo or fewer pushes; docs-only skip; one release path |
| Agent cannot create a tag or press "Run workflow" | Git proxy blocks tags | Trigger releases by pushing branch `release/testflight` |
| Piped `xcodebuild` looks green though it failed | Pipe/wrapper exit code | `set -o pipefail`, `tee` a log, `grep -q "BUILD SUCCEEDED"` / `"TEST SUCCEEDED"` |
| Filtered output silent on failure; crashed test prints no `✘` | Test process crashed | On failure print `tail -n 400` of the unfiltered log before the final assertion |
| Log too large to read | Full xcodebuild output | grep `error:` live; upload the full log as an artifact |
| Screenshot job cancelled by an unrelated push | `cancel-in-progress: true` on that workflow | `cancel-in-progress: false`; trigger by a commit-message marker |
| Testers stuck on an old build | Builds went only to internal testers | External distribution is a deliberate flag; expire old builds in App Store Connect |
| Debug fixtures shipped in TestFlight | Fixtures compiled into Release | `EXCLUDED_SOURCE_FILE_NAMES` per Release/Staging config |
| Secret or key leaked | Key file or secret in repo/xcconfig | `.gitignore` for `*.p8 *.p12 *.mobileprovision Local/Secrets.xcconfig`; secrets only in CI secrets; app holds only the publishable key |
| Duplicate `.p8` needed | APNs/ASC keys cannot be re-downloaded | Download once, store in a secret manager, record the Key ID |
| Hand-edited `.pbxproj`/`.entitlements` drifts | Generated files edited manually | Everything in `project.yml`, then `xcodegen generate` |
| Tapping a notification crashed the app | `async` `UNUserNotificationCenterDelegate` methods trap on Swift 6's executor check (main-actor class, delegate called on its own queue) | Completion-handler forms, `nonisolated`, read `userInfo` on the calling queue, call the handler at once, hop to `@MainActor` with `Task` (also for `willPresent`) |
| Tap during background→foreground changes navigation mid-commit; tap on cold start before UI exists | Router not ready / transition in flight | `await Task.yield()` before `router.open`; hold `pendingRoute` / pending ids until the router is assigned |
| Notification action button on cold start does nothing | Action ran before the service existed | Queue actions; flush in the `didSet` of the static service reference |
| Stale reminders remain after a feature was retired | Pending requests from older builds | Keep the retired `Kind` case so `apply()` still clears them |
| Reminder fires for something already done / in quiet hours | Rules scattered in UI code | Pure tested planner; filter again server-side for push |
| Push never arrives / opens nothing | Row written server-side already marked delivered, and no `route` | Writers use the push trigger or carry a route; app derives a fallback route from kind |
| `BadDeviceToken` / dead tokens keep failing | Sandbox token sent to production host (or vice versa); stale token | Store `apns_environment` with the token; delete on 410 / `BadDeviceToken` / `Unregistered` / `DeviceTokenNotForTopic` |
| HealthKit shows "not connected" or empty | Read permission cannot be queried | Own "connected" flag; empty-state message pointing to Health → Sharing |
| HealthKit background delivery silently stops | Observers not re-registered at launch, or `completion()` not called | Re-arm in `App.init` when connected; always call `completion()`; coalesce syncs |
| `Task { [weak self] in await self?.fetch() }` can't be stored as `Task<Void, Never>` | Type is `Task<()?, Never>` | `guard let self else { return }` inside the task |
| `sending 'x' risks causing data races` | Non-isolated static UI helper takes a non-Sendable closure and hands it to a View | Mark the helper `@MainActor` like the views |
| Sync test trapped at runtime calling a view's static | View statics are MainActor; test ran off-main | Mark the pure helper `nonisolated`, or run the test `@MainActor` |
| `async let` captures a local declared after it | Order of declaration | Declare the local before the `async let` |
| Coding-key enum named `Key` breaks decoding extension | Shadows `KeyedDecodingContainer.Key` | Use a unique name (`TrackKey`) |
| Redeclaration build error | Same private extension (`String.nilIfEmpty`) in several files; or a local type name clash | One shared helper with a distinct name; prefix feature types; grep before adding |
| `@ViewBuilder` closure fails to compile | Branching/side effects inside the builder (for example `#if DEBUG` override) | Compute outside the builder |
| Single-expression function with several statements fails | Implicit return rules | Add explicit `return` |
| "Unable to type-check in reasonable time" | Huge SwiftUI expression | Split into named `let`s |
| Whole test target fails to compile | Missing import (for example `CoreGraphics`); or nested `#require` (recursive macro expansion) | Import in the test file; split the `#require`s |
| Swift 6: shared `static let JSONDecoder` crosses isolation | `JSONDecoder` is a class | Computed `static var decoder` |
| `NSLock.lock()` unavailable in async context | Swift 6 concurrency rule | `lock.withLock { }` in a sync helper |
| Swift 6: `os` log call rejects a `String` context | Log APIs want a compile-time constant | Take `StaticString` |
| Logged out when offline at refresh | Any refresh error cleared the session | Offline keeps the session; only a rejected token clears it (with a test) |
| Two concurrent refreshes invalidate the session | Rotating refresh tokens | One in-flight `Task` shared inside the actor |
| Hiding the nav bar killed swipe-back | Custom header screens | `SwipeBackEnabler` in the shared destination builder |
| Cards look grey or milky | Nested `glassEffect`, tinted `.regular` glass, or materials | One glass-surface recipe; `inset` variant for inner panes |
| Returning users sent to sign-up | Server closed the "email exists" lookup | Always go to the password step |
| Same mailbox, two auth users → 403 read as "no connection" | OAuth spelling differs per provider | Server returns explicit 409 "existing identity"; app shows a dedicated screen with Sign out; re-confirm id with the server |
| Test expectations drift when reference data changes | Hardcoded counts | Update the counts in a commit whose message says why |
| Server-side deploy command hangs in CI | Interactive prompt | Pass the CLI's non-interactive flag (for example `--yes`) |

---

## Token-saving habits for the agent

1. Read Skill 0, then **one** skill. Do not load this whole file or the whole repo.
2. Never blind-scan the repo. Open `docs/ARCHITECTURE.md`, then the one feature folder you will touch. Search with grep for a symbol before reading files.
3. Before adding a helper, extension, type or string key, grep for it. Duplicate names are the most common avoidable CI failure.
4. Don't re-read a file you just edited. The edit tool reports failures.
5. CI is slow and costs money: finish a whole slice, self-review for the known traps above, then push once. Fix every error from one CI run before pushing again.
6. Read CI output narrowly: `--log-failed | grep -E "error:|✘"` first; download the full log artifact only if that is not enough. Never paste a full log into your context.
7. Build and test are separate steps, so a green build with a red test is a test-only fix.
8. Prefer a pure `enum Logic` with tests over UI code you cannot run. It is the only part you can verify automatically.
9. Match existing patterns: copy a sibling screen/service rather than inventing a new structure.
10. Keep files small (under about 500 lines). Smaller files mean cheaper edits and fewer merge conflicts.
11. Do not do release, signing, or capability work unless the task needs it; do not run release pushes without the owner's go.
12. When a human step is required (portal capability, key download, agreement, secrets), stop and list exactly what the human must do, then continue with the rest. Do not retry the CI in a loop hoping it resolves.
13. Update the architecture/migration doc once per slice, not per commit.
