import SwiftUI

/// The Expo `profile-settings.tsx`: Language · Account rows · Sign out · Delete account.
/// The language is chosen here and applies at the next opening (`AppLanguage`).
/// Plain lines on the cream sheet, no icon tiles.
struct SettingsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var confirmSignOut = false
    @State private var showDelete = false
    @State private var signingOut = false
    @State private var language = AppLanguage.chosen()
    @State private var pickLanguage = false
    @State private var sayReopen = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                preferences
                account
                leaving
            }
            .padding(.horizontal, 20)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .background { FloatGround().ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showDelete) { DeleteAccountSheet() }
        .alert(String(localized: "settings.language.row", defaultValue: "App language"), isPresented: $sayReopen) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        } message: {
            Text(String(localized: "settings.language.reopen", defaultValue: "Close FunctionAlps and open it again for everything to change."))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { dismiss() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                    Text(String(localized: "tab.profile", defaultValue: "Profile")).font(FATypography.sans(16, .medium, relativeTo: .body))
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            Text(String(localized: "settings.title", defaultValue: "Settings"))
                .font(FATypography.display(36, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(HomeTheme.day.ink)
        .padding(.top, 6)
    }

    private var preferences: some View {
        VStack(spacing: 0) {
            ProfileRow(
                title: String(localized: "settings.language.row", defaultValue: "App language"),
                sub: String(localized: "settings.language.sub", defaultValue: "English or French"),
                value: language.name,
                chevron: false
            ) { pickLanguage = true }
            .confirmationDialog(String(localized: "settings.language.row", defaultValue: "App language"), isPresented: $pickLanguage, titleVisibility: .visible) {
                ForEach(AppLanguage.allCases, id: \.self) { option in
                    Button(option.name) { choose(option) }
                }
                Button(String(localized: "common.cancel", defaultValue: "Cancel"), role: .cancel) {}
            }
            // Notifications — the member owns every reminder.
            ProfileRow(
                title: String(localized: "settings.notifications", defaultValue: "Notifications"),
                sub: String(localized: "settings.notifications.sub", defaultValue: "Check-ins, meals, how you feel, your practitioner")
            ) { router.profilePath.append(.notifications) }
            // Devices — Apple Health covers the Apple Watch and anything that syncs into Health.
            ProfileRow(
                title: String(localized: "settings.wearables", defaultValue: "Apple Health & Apple Watch"),
                sub: String(localized: "settings.wearables.sub", defaultValue: "Steps, sleep, heart rate and recovery"),
                last: true
            ) { router.profilePath.append(.wearables) }
        }
        .padding(.top, 22)
    }

    private func choose(_ option: AppLanguage) {
        guard option != language else { return }
        option.choose()
        language = option
        sayReopen = option != AppLanguage.running
    }

    private var account: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "settings.account", defaultValue: "Account"))
                .padding(.bottom, 4)
            ProfileRow(title: String(localized: "settings.messages", defaultValue: "Messages")) { router.profilePath.append(.messages) }
            ProfileRow(title: String(localized: "settings.privacy", defaultValue: "Privacy & data")) { router.profilePath.append(.privacy) }
            ProfileRow(title: String(localized: "settings.help", defaultValue: "Help & FAQ"), last: true) { router.profilePath.append(.help) }
        }
        .padding(.top, 30)
    }

    private var leaving: some View {
        VStack(spacing: 6) {
            // Sign out
            Button { confirmSignOut = true } label: {
                HStack(spacing: 8) {
                    if signingOut { ProgressView().tint(HomeTheme.day.green) }
                    Text(String(localized: "profile.signOut", defaultValue: "Sign out")).font(FATypography.sans(16, .semibold, relativeTo: .headline))
                }
                .foregroundStyle(HomeTheme.day.green)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .confirmationDialog(String(localized: "profile.signOut.confirm", defaultValue: "Sign out of FunctionAlps?"), isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button(String(localized: "profile.signOut", defaultValue: "Sign out"), role: .destructive) {
                    Task { signingOut = true; await dependencies.auth.signOut(); signingOut = false }
                }
                Button(String(localized: "common.cancel", defaultValue: "Cancel"), role: .cancel) {}
            }

            // Delete account (GDPR / nFADP)
            Button { showDelete = true } label: {
                Text(String(localized: "settings.deleteAccount", defaultValue: "Delete my account & data"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(ProfilePalette.red)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(String(localized: "settings.versionLine", defaultValue: "FunctionAlps v\(AppInfo.version) (\(AppInfo.build))"))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
                // Hidden way into the camera movement test while its numbers are being checked on real phones.
                .onLongPressGesture(minimumDuration: 1.2) { router.profilePath.append(.motionLab) }
        }
        .padding(.top, 32)
    }
}
