import SwiftUI

// What the kitchen pages share (plan, groceries, recipes, pantry, prep, budget), after the approved food mockups.

extension FuelGround.Look {
    /// The colour behind a meal without a photo. Never the colour of a macro.
    static func meal(_ type: MealLog.MealType) -> FuelGround.Look {
        switch type {
        case .breakfast: .energy
        case .lunch: .green
        case .snack: .minerals
        case .dinner, .other: .kcal
        }
    }

    static func recipe(tags: [String]) -> FuelGround.Look {
        let types: [MealLog.MealType] = [.breakfast, .snack, .lunch, .dinner]
        return .meal(types.first { tags.contains($0.rawValue) } ?? .lunch)
    }
}

/// The dish behind white words: its photo, darkened toward the foot, or the moving colour when there is none.
struct DishGround: View {
    let path: String?
    let look: FuelGround.Look

    var body: some View {
        ZStack {
            if let path, RecipePhoto.canShow(path) {
                Color(hex: 0x1B1A17)
                    .overlay { RecipePhoto(path: path) }
                    .clipped()
                LinearGradient(stops: [
                    .init(color: Color(hex: 0x14120E, opacity: 0.4), location: 0),
                    .init(color: Color(hex: 0x14120E, opacity: 0.08), location: 0.3),
                    .init(color: Color(hex: 0x14120E, opacity: 0.66), location: 0.62),
                    .init(color: Color(hex: 0x14120E, opacity: 0.88), location: 1),
                ], startPoint: .top, endPoint: .bottom)
            } else {
                FuelGround(look)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A page whose top is the dish itself, then the cream sheet over it. Pushed, or shown as a sheet with a down arrow.
struct DishScene<Trailing: View, Hero: View, Sheet: View>: View {
    let path: String?
    let look: FuelGround.Look
    var height: CGFloat = 430
    var backSymbol = "chevron.left"
    var backLabel: String? = nil
    /// Room above the back button: the status bar, or little in a sheet.
    var topInset: CGFloat = 56
    var bottom: CGFloat = FASpacing.navBarClearance
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let hero: Hero
    @ViewBuilder let sheet: Sheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    top
                    KitchenSheet(bottom: bottom) {
                        sheet
                        Color.clear.frame(height: 1).id(FuelSceneAnchor.bottom)
                    }
                }
                .steadyWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .ignoresSafeArea(edges: .top)
            #if DEBUG
            .task { await Showcase.scrollScene(proxy) }
            #endif
        }
        .clockVeil()
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                back
                Spacer(minLength: 0)
                trailing
            }
            Spacer(minLength: 24)
            hero
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, topInset)
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .background { DishGround(path: path, look: look).stretchesOnPull() }
    }

    private var back: some View {
        Button { dismiss() } label: {
            HStack(spacing: 6) {
                Image(systemName: backSymbol).font(.system(size: 16, weight: .semibold))
                if let backLabel { Text(backLabel).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1) }
            }
            .padding(.horizontal, backLabel == nil ? 0 : 14)
            .frame(minWidth: 44, minHeight: 44)
            .background(Color(hex: 0x14120E, opacity: 0.42), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
    }
}

/// The cream sheet that slides over a page's top.
struct KitchenSheet<Content: View>: View {
    var bottom: CGFloat = FASpacing.navBarClearance
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 32) { content }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, bottom)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)) }
            .reportsUnderClock()
            .padding(.top, -36)
    }
}

/// A dish as a wide card: photo or colour, the serif name, a line or two, and what one can do with it at the corner.
struct DishCard<Trailing: View>: View {
    let title: String
    let lines: [String]
    let path: String?
    let look: FuelGround.Look
    /// Said under the lines, with the amber dot.
    var warning: String? = nil
    var minHeight: CGFloat = 156
    let onOpen: () -> Void
    @ViewBuilder let trailing: Trailing

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 36, style: .continuous) }

    var body: some View {
        Button(action: onOpen) { label }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "plan.openRecipe.hint", defaultValue: "Opens the recipe"))
            .overlay(alignment: .bottomTrailing) {
                trailing.padding(.trailing, 16).padding(.bottom, 18)
            }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text(title).font(FATypography.display(22, relativeTo: .title3)).multilineTextAlignment(.leading)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(FATypography.sans(14, relativeTo: .subheadline)).multilineTextAlignment(.leading).opacity(0.94)
            }
            if let warning { PlanWarning(text: warning, onDeep: true) }
        }
        // The buttons stand at the corner: the words keep clear of them.
        .padding(.trailing, 104)
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .bottomLeading)
        .background { DishGround(path: path, look: look) }
        .clipShape(shape)
        .contentShape(shape)
    }
}

/// A round white button on a photo.
struct DishRoundButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 48
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if busy {
                    ProgressView().tint(HomeTheme.day.ink)
                } else {
                    Image(systemName: symbol).font(.system(size: size * 0.38, weight: .medium)).foregroundStyle(HomeTheme.day.ink)
                }
            }
            .frame(width: size, height: size)
            .background(Color.white.opacity(0.94), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(label)
    }
}

/// A small dish picture at the head of a row; nothing without a photo.
struct DishThumb: View {
    let path: String?
    var size: CGFloat = 64

    var body: some View {
        if let path, RecipePhoto.canShow(path) {
            Color.clear
                .frame(width: size, height: size)
                .overlay { RecipePhoto(path: path) }
                .clipShape(RoundedRectangle(cornerRadius: size * 0.31, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// The round tick of a list.
struct KitchenTick: View {
    let on: Bool
    @Environment(\.groundInk) private var ground

    private var fill: Color { ground.onDark ? Color.white : HomeTheme.day.button }
    private var check: Color { ground.onDark ? HomeTheme.day.ink : Color.white }

    var body: some View {
        ZStack {
            Circle().fill(on ? fill : Color.clear)
            Circle().strokeBorder(on ? fill : ground.way.opacity(ground.onDark ? 0.7 : 0.45), lineWidth: 1.5)
            if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(check) }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

/// A page one line away: its name, what it holds now, an arrow. No card.
struct KitchenLink: View {
    let title: String
    let line: String
    let route: Route
    @Environment(\.groundInk) private var ground

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(ground.ink)
                    Text(line).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ground.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(ground.way)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Orbi and a question, with no card around it.
struct KitchenAsk: View {
    let question: String
    let line: String
    let route: Route
    @Environment(\.groundInk) private var ground

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 14) {
                FAOrbMark(size: 96, tone: ground.orb)
                VStack(alignment: .leading, spacing: 6) {
                    Text(question).font(FATypography.display(23, relativeTo: .title3)).foregroundStyle(ground.ink)
                    Text(line).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ground.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A quiet line of text on the sheet.
struct KitchenNote: View {
    let text: String
    @Environment(\.groundInk) private var ground
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(ground.ink2)
            .lineSpacing(3)
            .groundShade()
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ground.inset)
    }
}

/// Loading, failed and empty inside a page whose title is already there.
struct KitchenProblem: View {
    let title: String
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelHeading(title)
            KitchenNote(message)
            if let retry {
                PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false, action: retry)
                    .frame(maxWidth: 200)
            }
        }
    }
}

/// The energy and macros of a dish or a day, on the moving colour of the calories. A value with no data is left out.
struct DishNumbers: View {
    let kcal: Double?
    /// "kcal a person", "of 1,850 kcal"
    let kcalLabel: String
    let protein: Double?
    let carbs: Double?
    let fat: Double?
    let fibre: Double?

    private struct Part: Identifiable { let id: Int; let label: String; let grams: Double; let tint: FuelTint }

    private var parts: [Part] {
        var out: [Part] = []
        if let protein { out.append(Part(id: 0, label: String(localized: "macros.protein", defaultValue: "Protein"), grams: protein, tint: .protein)) }
        if let carbs { out.append(Part(id: 1, label: String(localized: "macros.carbs", defaultValue: "Carbs"), grams: carbs, tint: .carbs)) }
        if let fat { out.append(Part(id: 2, label: String(localized: "macros.fats", defaultValue: "Fats"), grams: fat, tint: .fat)) }
        if let fibre { out.append(Part(id: 3, label: String(localized: "kitchen.fibre", defaultValue: "Fibre"), grams: fibre, tint: .fibre)) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let kcal {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: Kitchen.whole(kcal)).font(.system(size: 48, weight: .light)).tracking(-1.5).monospacedDigit()
                    Text(kcalLabel).font(FATypography.sans(16, relativeTo: .body))
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityElement(children: .combine)
            }
            if !parts.isEmpty {
                HStack(alignment: .top, spacing: 16) { ForEach(parts) { column($0) } }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Color.white)
        .background { FuelGround(.kcal) }
        .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func column(_ part: Part) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(part.label).font(FATypography.sans(14, relativeTo: .subheadline))
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: Kitchen.whole(part.grams)).font(.system(size: 28, weight: .light)).tracking(-0.8).monospacedDigit()
                Text(verbatim: "g").font(FATypography.sans(13, relativeTo: .footnote))
            }
            FuelLine(fraction: 1, tint: part.tint).padding(.top, 6)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The words and numbers the kitchen pages share.
enum Kitchen {
    static func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }

    /// "2", "1.5"
    static func portions(_ value: Double) -> String { GroceryLogic.number(value, maxFraction: 1) }

    static func portionsText(_ value: Double) -> String {
        if abs(value - 1) < 0.01 { return String(localized: "kitchen.portion.one", defaultValue: "1 portion") }
        let amount = portions(value)
        return String(localized: "plan.portions", defaultValue: "\(amount) portions")
    }

    /// Every estimated price says "about", in whole francs.
    static func about(_ chf: Double) -> String {
        let amount = whole(max(1, chf))
        return String(localized: "kitchen.chf.about", defaultValue: "about \(amount) CHF")
    }

    static func aboutPortion(_ chf: Double) -> String {
        let price = about(chf)
        return String(localized: "kitchen.chf.aboutPortion", defaultValue: "\(price) a portion")
    }

    static func paid(_ chf: Double) -> String { GroceryLogic.number(chf, maxFraction: 2) + " CHF" }

    static func atHome(_ have: Int?, of needed: Int?) -> String? {
        guard let have, let needed, needed > 0 else { return nil }
        if have >= needed { return String(localized: "kitchen.home.all", defaultValue: "All of it at home") }
        return String(localized: "kitchen.home.some", defaultValue: "\(have) of \(needed) at home")
    }

    static func place(_ place: PantryItem.Place) -> String {
        switch place {
        case .fridge: String(localized: "kitchen.place.fridge", defaultValue: "Fridge")
        case .freezer: String(localized: "kitchen.place.freezer", defaultValue: "Freezer")
        case .cupboard: String(localized: "kitchen.place.cupboard", defaultValue: "Cupboard")
        }
    }

    /// "Monday and Wednesday"
    static func days(_ dates: [String]) -> String { dates.map { PlanDates.weekday($0) }.formatted(.list(type: .and)) }

    static var french: Bool { ConsentLogic.locale() == "fr" }

    static func message(_ error: any Error) -> String {
        (error as? AppError)?.userMessage ?? AppError.unknown(detail: "kitchen").userMessage
    }

    static func appError(_ error: any Error) -> AppError { (error as? AppError) ?? .unknown(detail: String(describing: error)) }
}
