import SwiftUI
import UIKit

/// The words at the top of the Food tab, on the page's own dark red: its name, the day, then Today · Plan · Groceries. Under them the page
/// stays free for a while: that is where the molecules float (owner, 2026-12-23).
struct FoodPageTop: View {
    let selection: FoodSection
    let onSelect: (FoodSection) -> Void

    static let free: CGFloat = 84

    /// "Wednesday 23 December", with a capital in every language.
    private var today: String {
        let text = Date().formatted(.dateTime.weekday(.wide).day().month(.wide))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "tab.food", defaultValue: "Food")).font(FATypography.display(36, relativeTo: .largeTitle))
                .padding(.trailing, 56)   // the profile orb
                .accessibilityAddTraits(.isHeader)
            Text(today).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(LivingPage.food.muted)
            FoodTabs(selection: selection, onSelect: onSelect).padding(.top, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 8)
        .padding(.bottom, Self.free)
    }
}

/// The first card of the plan and of the groceries: a ground that fills it, and what stands on it.
struct FoodHero<Ground: View, Content: View>: View {
    var minHeight: CGFloat = 320
    @ViewBuilder let ground: Ground
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(Color.white)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .bottomLeading)
            .background { ground }
            .modifier(DeepCardRim(radius: 34))
    }
}

/// Today · Plan · Groceries as words, the chosen one on white.
struct FoodTabs: View {
    let selection: FoodSection
    let onSelect: (FoodSection) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(FoodSection.allCases) { section in tab(section) }
        }
        .padding(.leading, selection == FoodSection.allCases.first ? 0 : -14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tab(_ section: FoodSection) -> some View {
        let on = section == selection
        return Button { onSelect(section) } label: {
            Text(section.title).font(FATypography.sans(17, on ? .semibold : .regular, relativeTo: .body))
                .foregroundStyle(on ? HomeTheme.day.ink : Color.white)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background { if on { Capsule().fill(Color.white).padding(.vertical, 3) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The two other ways to log, small under the scan card: a picture from the library, or saying it to Orbi.
struct FoodLogChoices: View {
    let onUpload: () -> Void
    let onDescribe: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.groundInk) private var ground

    var body: some View {
        let layout = typeSize >= .xxxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            upload
            describe
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var upload: some View {
        card(title: String(localized: "food.log.upload", defaultValue: "Upload a picture"), line: nil, action: onUpload) {
            Image(systemName: "photo").font(.system(size: 18, weight: .regular)).foregroundStyle(ground.way)
        }
    }

    private var describe: some View {
        card(title: String(localized: "food.log.describe", defaultValue: "Describe"),
             line: String(localized: "food.log.describeLine", defaultValue: "Tell me what you ate"), action: onDescribe) {
            FAOrbMark(size: 28, tone: ground.orb)
        }
    }

    private func card<Mark: View>(title: String, line: String?, action: @escaping () -> Void, @ViewBuilder mark: () -> Mark) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                mark().frame(width: 28, height: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(ground.ink)
                    if let line {
                        Text(line).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(ground.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity, alignment: .leading)
            .fuelPane(radius: 20, padding: 12)
        }
        .buttonStyle(.plain)
    }
}

/// Shown while the camera permission is refused: says so, and leads to where it can be allowed.
struct FoodCameraOffPane: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "food.camera.off", defaultValue: "The camera is off for FunctionAlps. You can allow it in Settings."))
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ground.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Text(String(localized: "track.reminders.settings", defaultValue: "Open Settings"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(ground.way)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .fuelPane(radius: 22, padding: 16)
    }
}

/// "Or log a favorite again": a row of chips; renders nothing until the first favorite exists.
struct FavoritesStrip: View {
    let favorites: [FavoriteMeal]
    let onLog: (FavoriteMeal) -> Void
    @Environment(\.groundInk) private var ground

    var body: some View {
        if !favorites.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "food.favorites.title", defaultValue: "Or log a favorite again"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(ground.ink)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(favorites) { favorite in chip(favorite) }
                    }
                }
            }
            .fuelPane(padding: 16)
        }
    }

    private func chip(_ favorite: FavoriteMeal) -> some View {
        Button { onLog(favorite) } label: {
            HStack(spacing: 8) {
                if favorite.photoPath != nil {
                    MealPhotoView(path: favorite.photoPath, width: 32, height: 32, cornerRadius: 16)
                        .allowsHitTesting(false)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(favorite.name).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(ground.ink).lineLimit(1)
                    if let kcal = favorite.kcal {
                        Text(Format.kcal(kcal)).font(FATypography.sans(11, relativeTo: .caption2)).foregroundStyle(ground.muted)
                    }
                }
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(ground.way)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(ground.onDark ? Color.white.opacity(0.16) : HomeTheme.day.chip, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "food.favorites.logAgain", defaultValue: "Log \(favorite.name) again"))
    }
}
