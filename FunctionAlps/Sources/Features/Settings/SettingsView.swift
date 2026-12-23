import SwiftUI
import UIKit

/// The Expo `profile-settings.tsx`: Language · Appearance · Account rows · Sign out · Delete account.
/// Language is the phone's own per-app setting (iOS owns it); Appearance offers the walls (Sage Fog, the photos).
/// Plain lines on the cream sheet, no icon tiles.
struct SettingsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @AppStorage(FAWalls.storageKey) private var wallKey: String = FAWalls.defaultKey
    @State private var confirmSignOut = false
    @State private var showDelete = false
    @State private var signingOut = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                look
                preferences
                account
                leaving
            }
            .padding(.horizontal, 20)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .background { ground.ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showDelete) { DeleteAccountSheet() }
    }

    /// The cream sheet; a member who picked a photo sees it here, so the choice shows at once.
    @ViewBuilder
    private var ground: some View {
        if FAWalls.resolved(wallKey) == FAWalls.resolved(FAWalls.defaultKey) {
            LinearGradient(colors: [HomeTheme.day.sheetTop, HomeTheme.day.sheetBottom], startPoint: .top, endPoint: .bottom)
        } else {
            SpotlightWallView()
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

    // Appearance — Sage Fog, then the owner's photo walls.
    private var look: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "settings.appearance", defaultValue: "Appearance"))
            HStack(spacing: 0) {
                ForEach(Array(FAWalls.all.enumerated()), id: \.element.key) { i, wall in
                    if i > 0 { Spacer(minLength: 4) }
                    WallSwatch(wall: wall, selection: $wallKey)
                }
            }
        }
        .padding(.top, 24)
    }

    private var preferences: some View {
        VStack(spacing: 0) {
            // Language — iOS keeps the per-app choice in Settings; this is the way there.
            ProfileRow(
                title: String(localized: "settings.language.row", defaultValue: "App language"),
                sub: String(localized: "settings.language.sub", defaultValue: "English or French · set in your phone's Settings"),
                value: CareTeamLogic.appIsFrench ? "Français" : "English",
                chevron: false
            ) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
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

/// One Appearance choice: a large round preview with a white rim, a tick when selected.
private struct WallSwatch: View {
    let wall: Wall
    @Binding var selection: String

    var body: some View {
        let active: Bool = FAWalls.resolved(selection) == wall
        Button { selection = wall.key } label: {
            Group {
                switch wall {
                case .gradient(let gradient):
                    GradientWallView(wall: gradient)
                case .photo(let photo):
                    if let thumb = PhotoWallImages.thumbnail(photo) {
                        Image(uiImage: thumb).resizable().scaledToFill()
                    } else {
                        Color(hex: photo.tint)
                    }
                }
            }
            .frame(width: 58, height: 58)
            .clipShape(Circle())
            .overlay { Circle().strokeBorder(Color.white, lineWidth: 3) }
            .overlay {
                if active {
                    Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(HomeTheme.day.green)
                        .padding(6).background(Color.white.opacity(0.85), in: Circle())
                }
            }
            .shadow(color: Color(hex: 0x16301F, opacity: 0.25), radius: 8, y: 6)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(wall.label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
