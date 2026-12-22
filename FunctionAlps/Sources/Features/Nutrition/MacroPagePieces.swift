import SwiftUI

/// Small pieces shared by "Macros today", the macro pages and the targets page.
enum MacroPageStyle {
    static let hairline = Color(hex: 0x1A1A16, opacity: 0.08)

    static func unit(_ key: String) -> String { key == "kcal" ? "kcal" : "g" }

    static func name(_ key: String) -> String {
        switch key {
        case "protein": String(localized: "macros.protein", defaultValue: "Protein")
        case "carbs": String(localized: "macros.carbs", defaultValue: "Carbs")
        case "fat": String(localized: "macros.fats", defaultValue: "Fats")
        case "fibre": String(localized: "ob.nutrition.i2", defaultValue: "Fibre")
        default: String(localized: "macros.calories", defaultValue: "Calories")
        }
    }

    static func adjust(_ key: String) -> String {
        switch key {
        case "protein": String(localized: "macro.adjust.protein", defaultValue: "Adjust my protein")
        case "carbs": String(localized: "macro.adjust.carbs", defaultValue: "Adjust my carbs")
        case "fat": String(localized: "macro.adjust.fat", defaultValue: "Adjust my fats")
        case "fibre": String(localized: "macro.adjust.fibre", defaultValue: "Adjust my fibre")
        default: String(localized: "macro.adjust.kcal", defaultValue: "Adjust my calories")
        }
    }

    /// Each macro's own moving colour and white drawing.
    static func look(_ key: String) -> FuelGround.Look {
        switch key {
        case "protein": .protein
        case "carbs": .carbs
        case "fat": .fat
        case "fibre": .fibre
        default: .kcal
        }
    }

    static func instrument(_ key: String) -> FuelInstrument.Kind {
        switch key {
        case "protein": .beads
        case "carbs": .grain
        case "fat": .oil
        case "fibre": .strands
        default: .ticks
        }
    }

    /// What is left of a target, or how far past it, in neutral words.
    static func remaining(eaten: Double, target: Int, unit: String) -> String {
        let left: Int = target - Int(eaten.rounded())
        if left >= 0 { return String(localized: "macros.page.left", defaultValue: "\(left) \(unit) left") }
        let over: Int = -left
        return String(localized: "macros.page.above", defaultValue: "\(over) \(unit) above target")
    }
}

struct PaneDivider: View {
    var body: some View {
        Rectangle().fill(MacroPageStyle.hairline).frame(height: 1).accessibilityHidden(true)
    }
}

extension View {
    /// White content on a card of moving colour, as wide as the page.
    func fuelGroundCard(_ look: FuelGround.Look, padding: CGFloat = 20, radius: CGFloat = 34) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .foregroundStyle(Color.white)
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FuelGround(look) }
            .clipShape(shape)
            .contentShape(shape)
    }
}

/// A title that opens its content in place, so a page shows the essential first.
struct FuelDisclosure<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let content: Content
    @State private var open: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(title: String, subtitle: String? = nil, startsOpen: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
        _open = State(initialValue: startsOpen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { open.toggle() }
            } label: {
                header
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? String(localized: "fuel.expanded", defaultValue: "Expanded") : String(localized: "fuel.collapsed", defaultValue: "Collapsed"))
            if open {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 16)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                .rotationEffect(.degrees(open ? 180 : 0))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 14)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// The catalogue's explanation of one macro, as disclosure rows.
struct MacroEducationRows: View {
    let entry: MacroEducation.Entry
    let tint: FuelTint
    var whyStartsOpen = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelDisclosure(title: String(localized: "macro.detail.why", defaultValue: "What it is and why it matters"), startsOpen: whyStartsOpen) {
                paragraph(entry.why)
            }
            PaneDivider()
            FuelDisclosure(title: String(localized: "targets.edu.sources", defaultValue: "Best sources")) {
                FlowLayout(spacing: 8) {
                    ForEach(entry.bestSources, id: \.self) { source in
                        Text(source).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(tint.main.opacity(0.12), in: Capsule())
                    }
                }
            }
            PaneDivider()
            FuelDisclosure(title: String(localized: "targets.edu.timing", defaultValue: "Timing")) {
                paragraph(entry.timing)
            }
            PaneDivider()
            FuelDisclosure(title: String(localized: "targets.edu.myths", defaultValue: "Common myths")) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(entry.myths, id: \.self) { paragraph($0) }
                }
            }
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2).lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The meal's photo, or a plain glyph.
struct MealThumb: View {
    let meal: MealLog
    var size: CGFloat = 48
    @Environment(AppDependencies.self) private var dependencies
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(hex: 0x1A1A16, opacity: 0.05)
            if let image {
                Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false)
            } else {
                Image(systemName: "fork.knife").font(.system(size: 15, weight: .medium)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
        .task(id: meal.photoPath) {
            guard let path = meal.photoPath, image == nil else { return }
            if let url = try? await dependencies.meals.photoURL(path: path), let (data, _) = try? await URLSession.shared.data(from: url) {
                image = UIImage(data: data)
            }
        }
    }
}

/// One of today's meals on "Macros today": what it holds, and its nutrient score.
struct MealSummaryRow: View {
    let meal: MealLog
    let nutrientScore: NutritionMath.MealNutrientScore?

    var body: some View {
        HStack(spacing: 12) {
            MealThumb(meal: meal)
            VStack(alignment: .leading, spacing: 3) {
                Text(meal.displayName).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink).lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(figures).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .multilineTextAlignment(.leading)
                Text(score).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink2)
                    .multilineTextAlignment(.leading)
                if let nutrientScore {
                    Text(String(localized: "micros.basedOn", defaultValue: "based on \(nutrientScore.included) of \(nutrientScore.total) nutrients"))
                        .font(FATypography.sans(11, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var figures: String {
        let time = Format.time(meal.loggedAt)
        guard let kcal = meal.totalCalories else { return time }
        let energy = String(localized: "macros.kcal", defaultValue: "\(Int(kcal.rounded())) kcal")
        return "\(time) · \(energy)"
    }

    private var score: String {
        let label = String(localized: "macros.meal.nutrients", defaultValue: "Nutrients")
        let value: String = nutrientScore.map { "\($0.score)" } ?? String(localized: "micros.noData", defaultValue: "No data")
        return "\(label) \(value)"
    }
}
