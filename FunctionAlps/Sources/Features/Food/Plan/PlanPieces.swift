import SwiftUI
import UIKit

// The pieces the plan, groceries, recipe and swap screens share, so they read as one family.

/// A recipe's picture, when the stored path is one the app can show (a web address).
/// A storage path has no reader yet, so it shows nothing rather than a placeholder.
struct RecipePhoto: View {
    let path: String

    static func canShow(_ path: String?) -> Bool {
        guard let path else { return false }
        if path.hasPrefix("https://") { return URL(string: path) != nil }
        #if DEBUG
        if bundled(path) != nil { return true }
        #endif
        return false
    }

    var body: some View {
        if path.hasPrefix("https://") {
            AsyncImage(url: URL(string: path)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color(hex: 0x1B1A17)
            }
        } else {
            #if DEBUG
            if let image = Self.bundled(path) { Image(uiImage: image).resizable().scaledToFill() }
            #endif
        }
    }

    #if DEBUG
    /// The screenshot build's sample recipes point at a picture shipped in the app.
    private static func bundled(_ path: String) -> UIImage? {
        let parts = path.split(separator: ".")
        guard parts.count == 2 else { return nil }
        return FAMedia.image(String(parts[0]), ext: String(parts[1]))
    }
    #endif
}

/// A photo strip across the top of a deep card, melting into it. Never takes a touch.
struct RecipePhotoBand: View {
    let path: String
    var height: CGFloat = 180

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay { RecipePhoto(path: path) }
            .clipped()
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A capsule button, on a deep card or on the light sheet.
struct PlanPill: View {
    let title: String
    var filled = true
    var onDeep = false
    var busy = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().controlSize(.small).tint(foreground) }
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(background, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled || busy)
        .opacity(disabled ? 0.5 : 1)
    }

    private var foreground: Color {
        if onDeep { return filled ? HomeTheme.day.ink : Color.white }
        return filled ? Color.white : HomeTheme.day.ink
    }

    private var background: Color {
        if onDeep { return filled ? Color.white : Color.white.opacity(0.16) }
        return filled ? HomeTheme.day.button : Color.white.opacity(0.85)
    }
}

/// The kcal and the macros of one serving on a deep card. A value with no data is left out.
struct PlanMacros: View {
    let kcal: Double?
    let nutrition: RecipeNutrition?
    var showsFibre = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let kcal {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(Int(kcal.rounded()))").font(FATypography.sans(40, relativeTo: .largeTitle)).monospacedDigit()
                    Text(String(localized: "recipe.kcal", defaultValue: "kcal")).font(FATypography.sans(14, relativeTo: .subheadline)).opacity(0.75)
                }
                .accessibilityElement(children: .combine)
            }
            if let nutrition {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { values(nutrition) }
                    VStack(alignment: .leading, spacing: 4) { values(nutrition) }
                }
            }
        }
    }

    @ViewBuilder
    private func values(_ n: RecipeNutrition) -> some View {
        if let v = n.proteinG { value(v, String(localized: "recipe.protein", defaultValue: "protein"), .protein) }
        if let v = n.carbsG { value(v, String(localized: "recipe.carbs", defaultValue: "carbs"), .carbs) }
        if let v = n.fatG { value(v, String(localized: "recipe.fat", defaultValue: "fat"), .fat) }
        if showsFibre, let v = n.fiberG { value(v, String(localized: "recipe.fiber", defaultValue: "fibre"), .fibre) }
    }

    private func value(_ grams: Double, _ label: String, _ tint: FuelTint) -> some View {
        let amount = GroceryLogic.number(grams, maxFraction: 0) + " g"
        return HStack(spacing: 6) {
            Circle().fill(tint.light).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(verbatim: amount).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).monospacedDigit()
            Text(label).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.75)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// A calm remark: an amber dot and words, never colour alone.
struct PlanWarning: View {
    let text: String
    var onDeep = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(FAColor.warning).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(text).font(FATypography.sans(13, relativeTo: .footnote))
                .foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink)
        }
    }
}

/// A failed action (a log, a tick), said on the page; a tap puts it away.
struct PlanNotice: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: 8) {
                PlanWarning(text: message).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
            }
            .frame(minHeight: 44)
            .fuelPane(radius: 18, padding: 14)
        }
        .buttonStyle(.plain)
    }
}

/// The hairline between the rows of a pane.
struct PlanHairline: View {
    var body: some View {
        Rectangle().fill(HomeTheme.day.ink.opacity(0.08)).frame(height: 1).accessibilityHidden(true)
    }
}

extension PlannedMeal {
    /// The practitioner's own moment name when it is none of the known types.
    var slotLabel: String {
        if let moment = moment?.nonBlank, PlanLogic.mealType(moment) == .other { return moment }
        return mealType.localizedName
    }

    var kcalLabel: String? {
        guard let kcal = recipe.kcalPerServing else { return nil }
        return String(localized: "plan.kcal", defaultValue: "\(Int(kcal.rounded())) kcal")
    }

    var swappedLabel: String? {
        guard swapped, let was = prescribedTitle else { return nil }
        return String(localized: "plan.swapped", defaultValue: "Swapped · instead of \(was)")
    }
}
