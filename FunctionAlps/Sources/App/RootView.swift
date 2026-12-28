import SwiftUI

/// Switches the whole UI on the auth phase. Feature views never check auth themselves.
struct RootView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The app's opening, over everything until Home stands.
    @State private var opening = OpeningStage()

    var body: some View {
        Group {
            switch state.phase {
            case .launching:
                LaunchView().preferredColorScheme(.dark)
            case .signedOut:
                LoginView().lightOnly()
            case .signedIn(let userId):
                // Access window → consents (18+ first) → onboarding → the tabs. Keyed by user so a
                // sign-out/sign-in never reuses another member's gate state.
                MemberGateView().id(userId)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.phase)
        .environment(opening)
        .overlay {
            if let script = opening.script, let begun = opening.begun {
                OpeningOverlay(stage: opening, script: script, begun: begun).id(begun).transition(.opacity)
            }
        }
        .task(id: opening.begun) { await opening.run() }
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            opening.open(still: reduceMotion || voiceOver, largeText: typeSize.isAccessibilitySize)
        }
        .onChange(of: state.phase, initial: true) { old, phase in
            switch phase {
            case .launching: break
            case .signedOut: opening.giveWay()
            case .signedIn: if old == .signedOut { opening.cross(still: reduceMotion || voiceOver) }
            }
        }
        // Here rather than on the tabs: a widget touched while the app is closed sends its link before they exist.
        .onOpenURL { AppDelegate.open($0) }
        .task {
            // Orbi's last 24 hours: what is older goes, also when nobody opens him.
            OrbiLogStore.shared.sweep()
            await dependencies.auth.restore()
        }
    }
}

extension View {
    /// Pages drawn in dark ink on cream keep that look on a phone set to dark: there their glass turned grey under dark words (28 December 2026).
    func lightOnly() -> some View { environment(\.colorScheme, .light).preferredColorScheme(.light) }
}
