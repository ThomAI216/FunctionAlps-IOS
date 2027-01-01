import SwiftUI

@main
struct FunctionAlpsApp: App {
    /// APNs token + notification taps (UIKit's two remaining jobs).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var dependencies: AppDependencies?
    @State private var configurationError: String?

    init() {
        #if DEBUG
        if Showcase.isOn {
            _dependencies = State(initialValue: AppDependencies.showcase())
            AppDelegate.pendingRoute = Showcase.route
            return
        }
        #endif
        do {
            let live = try AppDependencies.live()
            _dependencies = State(initialValue: live)
            // A line ticked on a widget, or "Talk to Orbi" in Control Center, can launch the app before any screen exists.
            let widgets = live.widgets
            OrbiRelay.send = { await widgets.send() }
            OrbiRelay.talk = { if let link = widgets.talkLink { AppDelegate.open(link) } }
            // HealthKit background delivery must be re-armed at every launch (iOS wakes the app for new samples).
            let wearables = live.wearables
            Task { @MainActor in await wearables.armBackgroundDeliveryIfConnected() }
            // A supplement reminder's "Taken" button can launch the app in the background, before any screen exists.
            let supplements = live.supplements
            Task { @MainActor in AppDelegate.supplements = supplements }
        } catch {
            _configurationError = State(initialValue: String(describing: error))
        }
    }

    var body: some Scene {
        WindowGroup {
            if let dependencies {
                RootView()
                    .environment(dependencies)
                    .environment(dependencies.state)
                    .tint(FAColor.brand)
                    #if DEBUG
                    .overlay {
                        if Showcase.screen == .bonAppetit { BonAppetitView(phrase: BonAppetit.phrases[0], onDone: {}, holds: true) }
                        if Showcase.screen == .widgets { OrbiWidgetsShowcase() }
                        if Showcase.screen == .orbiGlobe { OrbiGlobeShowcase() }
                        if Showcase.screen == .actionSigns { ActionSignsShowcase() }
                        if Showcase.screen == .signIn { LoginView().environment(dependencies).environment(dependencies.state) }
                        if Showcase.screen == .entrance {
                            EntranceView(known: false, place: Showcase.entrancePlace).environment(dependencies).environment(dependencies.state)
                        }
                        if let rule = Showcase.morningEndRule { MorningEndView(rule: rule, onAction: { _ in }, onContinue: {}, holds: true) }
                        if Showcase.screen == .supplementWheel { ShowcaseSupplementWheel().environment(dependencies).environment(dependencies.state) }
                    }
                    #endif
            } else {
                // A build with missing xcconfig values must fail loudly, never ship half-configured.
                FAErrorState(
                    title: "Configuration error",
                    message: configurationError ?? "Unknown",
                    retryTitle: nil,
                    retry: nil
                )
            }
        }
    }
}
