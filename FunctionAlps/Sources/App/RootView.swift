import SwiftUI

/// Switches the whole UI on the auth phase. Feature views never check auth themselves.
struct RootView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            switch state.phase {
            case .launching:
                LaunchView().lightOnly()
            case .signedOut:
                LoginView().lightOnly()
            case .signedIn(let userId):
                // Access window → consents (18+ first) → onboarding → the tabs. Keyed by user so a
                // sign-out/sign-in never reuses another member's gate state.
                MemberGateView().id(userId)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.phase)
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

/// Native launch moment: brand mark on the wall colour (Sage Fog top), nothing else (PRD §22).
struct LaunchView: View {
    var body: some View {
        ZStack {
            FAColor.background.ignoresSafeArea()
            VStack(spacing: FASpacing.md) {
                FALogo(height: 96)
                ProgressView()
                    .tint(FAColor.brand)
                    .padding(.top, FASpacing.lg)
            }
        }
        .accessibilityLabel(String(localized: "app.loading", defaultValue: "Loading FunctionAlps"))
    }
}
