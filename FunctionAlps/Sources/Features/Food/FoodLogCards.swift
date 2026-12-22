import SwiftUI
import UIKit

/// The top of the Food tab, the same height on its three pages so the tabs under it never move: a ground that fills it,
/// and what stands on it.
struct FoodHero<Ground: View, Content: View>: View {
    static var height: CGFloat { 430 }

    @ViewBuilder let ground: Ground
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(Color.white)
            .padding(.horizontal, 20).padding(.top, 64).padding(.bottom, 58)
            .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .bottomLeading)
            .background { ground }
            .clipped()
    }
}

/// "Scan your lunch": the plate under the scan line, edge to edge. The whole picture opens the camera.
struct FoodScanHero: View {
    let onScan: () -> Void

    private var title: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case ..<11: String(localized: "food.scan.breakfast", defaultValue: "Scan your breakfast")
        case 11..<15: String(localized: "food.scan.lunch", defaultValue: "Scan your lunch")
        case 15..<18: String(localized: "food.scan.snack", defaultValue: "Scan your snack")
        default: String(localized: "food.scan.dinner", defaultValue: "Scan your dinner")
        }
    }

    var body: some View {
        // The tile writes a small caption at its foot: it falls under the cut, the serif title stands in its place.
        HomeScanTile(title: title, fades: false, action: onScan)
            .frame(height: 474)
            .frame(height: 430, alignment: .top)
            .clipped()
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { words }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var words: some View {
        HStack(alignment: .bottom, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(FATypography.display(34, relativeTo: .largeTitle))
                Text(String(localized: "food.scan.line", defaultValue: "One picture, and your numbers fill in")).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "camera").font(.system(size: 25, weight: .regular)).foregroundStyle(HomeTheme.day.ink)
                .frame(width: 64, height: 64)
                .background(Color.white, in: Circle())
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20).padding(.top, 60).padding(.bottom, 56)
        .background {
            LinearGradient(colors: [Color(hex: 0x14120E, opacity: 0), Color(hex: 0x14120E, opacity: 0.82)], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Today · Plan · Groceries as words, the chosen one in a soft shade.
struct FoodTabs: View {
    let selection: FoodSection
    let onSelect: (FoodSection) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(FoodSection.allCases) { section in tab(section) }
        }
        .padding(.leading, selection == FoodSection.allCases.first ? -6 : -18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tab(_ section: FoodSection) -> some View {
        let on = section == selection
        return Button { onSelect(section) } label: {
            Text(section.title).font(FATypography.sans(17, on ? .semibold : .regular, relativeTo: .body))
                .foregroundStyle(on ? HomeTheme.day.ink : HomeTheme.day.muted)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background { if on { Capsule().fill(HomeTheme.day.ink.opacity(0.07)) } }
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
            Image(systemName: "photo").font(.system(size: 18, weight: .regular)).foregroundStyle(HomeTheme.day.green)
        }
    }

    private var describe: some View {
        card(title: String(localized: "food.log.describe", defaultValue: "Describe"),
             line: String(localized: "food.log.describeLine", defaultValue: "Tell me what you ate"), action: onDescribe) {
            FAOrbMark(size: 28)
        }
    }

    private func card<Mark: View>(title: String, line: String?, action: @escaping () -> Void, @ViewBuilder mark: () -> Mark) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                mark().frame(width: 28, height: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    if let line {
                        Text(line).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "food.camera.off", defaultValue: "The camera is off for FunctionAlps. You can allow it in Settings."))
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Text(String(localized: "track.reminders.settings", defaultValue: "Open Settings"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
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

    var body: some View {
        if !favorites.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "food.favorites.title", defaultValue: "Or log a favorite again"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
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
                    Text(favorite.name).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink).lineLimit(1)
                    if let kcal = favorite.kcal {
                        Text(Format.kcal(kcal)).font(FATypography.sans(11, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(HomeTheme.day.chip, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "food.favorites.logAgain", defaultValue: "Log \(favorite.name) again"))
    }
}

/// A past meal: photo, name, time, its energy and macros, how it felt, log again and favorite.
/// Deleting lives on meal detail.
struct LogMealCard: View {
    let meal: MealLog
    let reaction: MealReaction?
    let isFavorite: Bool
    let when: String
    let onRelog: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink(value: Route.meal(meal.id)) {
                HStack(alignment: .top, spacing: 14) {
                    if meal.photoPath != nil {
                        MealPhotoView(path: meal.photoPath, width: 72, height: 72, cornerRadius: 18)
                            .allowsHitTesting(false)
                    }
                    summary
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            actions
        }
        .fuelPane(radius: 24, padding: 16)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(meal.displayName)
                .font(FATypography.sans(16, .semibold, relativeTo: .headline))
                .foregroundStyle(HomeTheme.day.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(meal.source == .plan ? when + " · " + String(localized: "food.meal.fromPlan", defaultValue: "from your plan") : when)
                .font(FATypography.sans(12, relativeTo: .caption))
                .foregroundStyle(HomeTheme.day.muted)
            statusOrMacros
            MealReactionLine(reaction: reaction, size: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button(action: onRelog) {
                HStack(spacing: 6) {
                    Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                    Text(String(localized: "food.meal.logAgain", defaultValue: "Log again"))
                        .font(FATypography.sans(13, .semibold, relativeTo: .footnote))
                }
                .foregroundStyle(HomeTheme.day.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(HomeTheme.day.chip, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "food.favorites.logAgain", defaultValue: "Log \(meal.displayName) again"))
            Spacer(minLength: 0)
            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isFavorite ? FuelTint.carbs.deep : HomeTheme.day.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite
                ? String(localized: "food.meal.unfavorite.a11y", defaultValue: "Remove \(meal.displayName) from favorites")
                : String(localized: "food.meal.favorite.a11y", defaultValue: "Add \(meal.displayName) to favorites"))
        }
    }

    @ViewBuilder
    private var statusOrMacros: some View {
        switch meal.status {
        case .queued, .identifying, .pricing:
            status(String(localized: "meal.status.analyzing", defaultValue: "Analysing…"), "sparkles", HomeTheme.day.green)
        case .needsInput:
            status(String(localized: "meal.status.needsInput", defaultValue: "Needs your input"), "questionmark.circle", HomeTheme.day.streak)
        case .failed:
            status(String(localized: "meal.status.failed", defaultValue: "Analysis failed"), "exclamationmark.circle", FAColor.danger)
        case .complete:
            LogMacroLine(kcal: meal.totalCalories, protein: meal.totalProteinG, carbs: meal.totalCarbsG, fat: meal.totalFatG)
        }
    }

    private func status(_ text: String, _ symbol: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(color)
    }
}
