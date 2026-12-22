import SwiftUI
import UIKit

/// The two other ways to log, side by side under the scan card: a picture from the library, or saying it to Orbi.
struct FoodLogChoices: View {
    let onUpload: () -> Void
    let onDescribe: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            upload
            describe
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var upload: some View {
        Button(action: onUpload) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "photo").font(.system(size: 22, weight: .regular)).foregroundStyle(HomeTheme.day.green)
                    .frame(height: 44)
                    .accessibilityHidden(true)
                title(String(localized: "food.log.upload", defaultValue: "Upload a picture"))
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .fuelPane(padding: 18)
        }
        .buttonStyle(.plain)
    }

    private var describe: some View {
        Button(action: onDescribe) {
            VStack(alignment: .leading, spacing: 8) {
                FAOrbMark(size: 44)
                title(String(localized: "food.log.describe", defaultValue: "Describe"))
                Text(String(localized: "food.log.describeLine", defaultValue: "Tell me what you ate"))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .fuelPane(padding: 18)
        }
        .buttonStyle(.plain)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
            .multilineTextAlignment(.leading)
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
