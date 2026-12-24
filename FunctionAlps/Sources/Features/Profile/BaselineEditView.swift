import SwiftUI
import UIKit

/// Baseline and energy (the Expo `ob-baseline?edit=1` → `ob-activity` → `ob-energy` in edit mode), on one page:
/// the number on the colour, then the body values, the activity and the save on the cream sheet.
/// One write, once all five inputs are known (never half a baseline on the row). Every number shown is the server's.
struct BaselineEditView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var member: Member?
    @State private var sex: MemberProfile.Sex?
    @State private var age = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var activity: ActivityLevel?
    @State private var touched: Set<String> = []
    @State private var saving = false
    @State private var saveError: String?
    @State private var savedKcal: Int?
    @FocusState private var focus: String?

    private var bodyOk: Bool {
        sex != nil && !age.isEmpty && !height.isEmpty && !weight.isEmpty
            && BaselineLogic.ageError(age) == nil && BaselineLogic.heightError(height) == nil && BaselineLogic.weightError(weight) == nil
    }

    private var kcal: Int? { savedKcal ?? member?.profile?.tdeeKcal.map(BaselineLogic.roundToNearest50) }

    /// Pushed on the profile's stack (not shown in a sheet): the back button can name the page behind.
    private var inProfile: Bool { router.tab == .profile && router.profilePath.last == .baseline }

    var body: some View {
        FuelScene(
            title: String(localized: "baseline.energy.compass", defaultValue: "Your energy compass"),
            look: .kcal,
            backLabel: inProfile ? String(localized: "tab.profile", defaultValue: "Profile") : nil
        ) {
            hero
        } sheet: {
            VStack(alignment: .leading, spacing: 0) {
                aboutYou
                week
                actions
                explanation
            }
        }
        .task {
            guard member == nil, let m = try? await dependencies.members.currentMember() else { return }
            member = m
            // Known values pre-filled — nobody is asked to re-type what FunctionAlps already has.
            sex = m.profile?.sex
            age = m.profile?.age.map { "\($0)" } ?? ""
            height = m.profile?.heightCm.map { formatNumber($0) } ?? ""
            weight = m.profile?.weightKg.map { formatNumber($0) } ?? ""
            activity = m.profile?.activityLevel.flatMap(ActivityLevel.init(rawValue:))
        }
    }

    private func formatNumber(_ v: Double) -> String { v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v) }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let kcal {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("~\(kcal.formatted())").font(.system(size: 76, weight: .light)).tracking(-2).monospacedDigit().contentTransition(.numericText())
                    Text(String(localized: "baseline.energy.unit", defaultValue: "kcal / day")).font(FATypography.sans(17, relativeTo: .body))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "baseline.energy.a11y", defaultValue: "About \(kcal) kilocalories per day"))
            }
            Text(String(localized: "baseline.energy.sub", defaultValue: "An estimate of your typical daily energy needs."))
                .font(FATypography.sans(15, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            if let p = member?.profile, let calories = p.targetCalories, calories > 0,
               let protein = p.targetProteinG, let carbs = p.targetCarbsG, let fat = p.targetFatG {
                BaselineMacros(calories: calories, protein: protein, carbs: carbs, fat: fat)
                    .padding(.top, 20)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            FineArt(.bloom).frame(width: 150, height: 150).opacity(0.55).offset(y: -40).allowsHitTesting(false)
        }
    }

    // MARK: Body values

    private var aboutYou: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "targets.about", defaultValue: "About you"))
            note(String(localized: "baseline.intro1", defaultValue: "We’ll start with a few basic measurements to estimate how much energy your body typically needs each day."))
                .padding(.top, 4)
            note(String(localized: "baseline.intro2", defaultValue: "This gives us useful context when looking at your meals."))
                .padding(.top, 4)

            Text(String(localized: "baseline.sex", defaultValue: "Biological sex"))
                .font(FATypography.sans(16, .semibold, relativeTo: .body))
                .padding(.top, 18)
            note(String(localized: "baseline.sex.helper", defaultValue: "Used to estimate your energy requirements."))
            HStack(spacing: 10) {
                FuelChip(title: String(localized: "baseline.female", defaultValue: "Female"), on: sex == .female) { sex = .female }
                FuelChip(title: String(localized: "baseline.male", defaultValue: "Male"), on: sex == .male) { sex = .male }
            }
            .padding(.top, 8)

            measure(
                String(localized: "baseline.age", defaultValue: "How old are you?"), text: $age, id: "age", placeholder: "42",
                unit: String(localized: "baseline.years", defaultValue: "years"), look: .vitamins, decimal: false,
                range: Double(BaselineLogic.ageRange.lowerBound)...Double(BaselineLogic.ageRange.upperBound),
                error: touched.contains("age") ? BaselineLogic.ageError(age) : nil
            )
            measure(
                String(localized: "profile.height", defaultValue: "Height"), text: $height, id: "height", placeholder: "172",
                unit: "cm", look: .minerals, decimal: true, range: BaselineLogic.heightRange,
                error: touched.contains("height") ? BaselineLogic.heightError(height) : nil
            )
            measure(
                String(localized: "baseline.weight", defaultValue: "Current weight"), text: $weight, id: "weight", placeholder: "68",
                unit: "kg", look: .protein, decimal: true, range: BaselineLogic.weightRange,
                error: touched.contains("weight") ? BaselineLogic.weightError(weight) : nil
            )
            note(String(localized: "baseline.later", defaultValue: "You can update any of this later in your profile."))
                .padding(.top, 12)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// One measure on its colour: the number (typed, decimals kept) over the slider.
    private func measure(_ label: String, text: Binding<String>, id: String, placeholder: String, unit: String,
                         look: FuelGround.Look, decimal: Bool, range: ClosedRange<Double>, error: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(label).font(FATypography.sans(17, relativeTo: .body))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    TextField("", text: text, prompt: Text(placeholder).foregroundStyle(Color.white.opacity(0.55)))
                        .keyboardType(decimal ? .decimalPad : .numberPad)
                        .focused($focus, equals: id)
                        .onChange(of: focus) { _, now in if now != id, !text.wrappedValue.isEmpty { touched.insert(id) } }
                        .font(.system(size: 42, weight: .light)).monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .tint(Color.white)
                        .frame(width: 130)
                        .frame(minHeight: 48)
                        .accessibilityLabel(label)
                    Text(unit).font(FATypography.sans(16, relativeTo: .body))
                }
                BaselineSlider(value: BaselineLogic.number(text.wrappedValue), range: range, label: label, unit: unit) { next in
                    focus = nil
                    touched.insert(id)
                    text.wrappedValue = formatNumber(next)
                }
            }
            .fuelGroundCard(look, padding: 18, radius: 26)
            if let error {
                Text(error).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ProfilePalette.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
        .padding(.top, 12)
    }

    // MARK: Activity

    private var week: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "baseline.week", defaultValue: "An ordinary week"))
                .padding(.top, 36)
            note(String(localized: "baseline.activity.intro", defaultValue: "This is the last piece of the estimate. Don’t overthink it · an ordinary week is the right answer, not your best one."))
                .padding(.top, 4)
            VStack(spacing: 0) {
                ForEach(Array(ActivityLevel.allCases.enumerated()), id: \.element.id) { i, level in
                    BaselineActivityRow(index: i, level: level, selected: activity == level) { activity = level }
                }
            }
            .padding(.top, 6)
            note(String(localized: "baseline.activity.footnote", defaultValue: "Pick the one that sounds most like a normal week."))
                .padding(.top, 10)
        }
    }

    // MARK: Save

    private var actions: some View {
        let ready: Bool = bodyOk && activity != nil
        return VStack(spacing: 10) {
            FuelButton(title: saving ? String(localized: "baseline.saving", defaultValue: "Saving…") : String(localized: "action.save", defaultValue: "Save"), busy: saving) {
                focus = nil
                Task { await save() }
            }
            .disabled(!ready || saving)
            .opacity(ready ? 1 : 0.45)
            if let saveError {
                Text(saveError).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(ProfilePalette.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if savedKcal != nil {
                quietButton(String(localized: "action.done", defaultValue: "Done")) { dismiss() }
            }
            if inProfile {
                quietButton(String(localized: "baseline.openTargets", defaultValue: "Open my targets")) { router.push(.nutritionTargets) }
            }
        }
        .padding(.top, 24)
    }

    private func quietButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.green)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func save() async {
        guard !saving, let member, let values = BaselineLogic.resolve(sex: sex, age: age, height: height, weight: weight, activity: activity) else { return }
        saving = true
        saveError = nil
        do {
            let profile = try await dependencies.profile.saveBaseline(patientId: member.patientId, values: values)
            // The DB trigger is the authority; the identical local formula stands in until it answers.
            let next: Int = profile?.tdeeKcal.map(BaselineLogic.roundToNearest50) ?? BaselineLogic.estimateKcal(values)
            let reread = try? await dependencies.members.currentMember()
            withAnimation {
                if let reread { self.member = reread }
                savedKcal = next
            }
        } catch {
            saveError = String(localized: "baseline.saveFailed", defaultValue: "We couldn't save that just now. Your answers are safe · try again.")
        }
        saving = false
    }

    // MARK: What the number means

    /// Closed until asked for; open once a save has just given a new number.
    @ViewBuilder
    private var explanation: some View {
        if kcal != nil {
            FuelDisclosure(title: String(localized: "baseline.energy.title", defaultValue: "Your estimated daily energy target"), startsOpen: savedKcal != nil) {
                VStack(alignment: .leading, spacing: 12) {
                    note(String(localized: "baseline.energy.p1", defaultValue: "Based on your profile and activity level, this is our current estimate of how much energy your body uses in a typical day."))
                    (Text(String(localized: "baseline.energy.p2a", defaultValue: "Think of it as a "))
                        + Text(String(localized: "baseline.energy.p2b", defaultValue: "compass, not a score.")).font(FATypography.sans(15, .semibold, relativeTo: .body))
                        + Text(" " + String(localized: "baseline.energy.p2c", defaultValue: "You don’t need to hit this number perfectly every day.")))
                        .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(String(localized: "baseline.energy.made", defaultValue: "We’re much more interested in what those calories are made of · and how you respond to them."))
                        .font(FATypography.sans(15, .semibold, relativeTo: .body))
                        .fixedSize(horizontal: false, vertical: true)
                    FuelFlow(spacing: 12) {
                        nutrient(String(localized: "macros.proteins", defaultValue: "Proteins"), FAColor.protein)
                        nutrient(String(localized: "macros.fats", defaultValue: "Fats"), FAColor.fat)
                        nutrient(String(localized: "macros.carbohydrates", defaultValue: "Carbohydrates"), FAColor.carbs)
                        nutrient(String(localized: "macros.fibres", defaultValue: "Fibres"), FAColor.kcal)
                    }
                    note(String(localized: "baseline.energy.alongside", defaultValue: "…alongside food quality, micronutrients, timing and meal composition."))
                    Text(String(localized: "baseline.energy.mostly", defaultValue: "And most importantly: how you feel, and the reactions or symptoms you notice around your food."))
                        .font(FATypography.sans(15, .semibold, relativeTo: .body))
                        .fixedSize(horizontal: false, vertical: true)
                    note(String(localized: "baseline.energy.change", defaultValue: "Your energy needs can also change over time depending on your activity, body composition and goals. This number gives us useful context for interpreting the rest of your nutrition."))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(savedKcal != nil)
            .padding(.top, 28)
        }
    }

    private func nutrient(_ label: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(label).font(FATypography.sans(15, relativeTo: .body))
        }
    }
}

/// The member's daily targets as the server holds them: one bar of three, then grams and share under it.
private struct BaselineMacros: View {
    let calories: Int
    let protein: Int
    let carbs: Int
    let fat: Int

    private struct Part: Identifiable {
        let name: String
        let grams: Int
        let share: Double
        let colors: [Color]
        var id: String { name }
    }

    private var parts: [Part] {
        func share(_ grams: Int, _ perGram: Int) -> Double { Double(grams * perGram) / Double(calories) }
        return [
            Part(name: MacroPageStyle.name("protein"), grams: protein, share: share(protein, 4), colors: [Color(hex: 0x9A2F78), Color(hex: 0xFF8A5C)]),
            Part(name: MacroPageStyle.name("carbs"), grams: carbs, share: share(carbs, 4), colors: [Color(hex: 0x1D4FC0), Color(hex: 0x9CCBFF)]),
            Part(name: MacroPageStyle.name("fat"), grams: fat, share: share(fat, 9), colors: [Color(hex: 0xC99A00), Color(hex: 0xFFE873)]),
        ]
    }

    var body: some View {
        let list: [Part] = parts
        let total: Double = max(0.01, list.reduce(0) { $0 + $1.share })
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "baseline.targets.line", defaultValue: "Your daily targets · \(calories.formatted()) kcal"))
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
            GeometryReader { geo in
                let room: CGFloat = max(0, geo.size.width - 16)
                HStack(spacing: 4) {
                    ForEach(list) { part in
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(LinearGradient(colors: part.colors, startPoint: .leading, endPoint: .trailing))
                            .frame(width: room * CGFloat(part.share / total))
                    }
                }
                .padding(4)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .frame(height: 20)
            .padding(.top, 10)
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 8) {
                ForEach(list) { part in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(part.name).font(FATypography.sans(15, relativeTo: .subheadline))
                        Text("\(part.grams) g").font(.system(size: 27, weight: .light)).monospacedDigit()
                        Text("\(Int((part.share * 100).rounded()))%").font(FATypography.sans(15, relativeTo: .subheadline))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 12)
        }
    }
}

/// The white line and knob on a measure's colour. The finger is `SliderTouch`, as on the check-in.
private struct BaselineSlider: View {
    let value: Double?
    let range: ClosedRange<Double>
    let label: String
    let unit: String
    let onSet: (Double) -> Void

    private static let knob: CGFloat = 32
    private static let margin: CGFloat = 12
    @State private var held = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var span: Double { range.upperBound - range.lowerBound }
    private var fraction: Double { min(1, max(0, ((value ?? range.lowerBound) - range.lowerBound) / span)) }

    var body: some View {
        GeometryReader { geo in
            let width: CGFloat = max(1, geo.size.width - Self.knob)
            let x: CGFloat = CGFloat(fraction) * width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.34)).frame(height: 6)
                Circle().fill(Color.white)
                    .frame(width: Self.knob, height: Self.knob)
                    .shadow(color: Color.black.opacity(0.2), radius: 5, y: 2)
                    .scaleEffect(held ? 1.12 : 1)
                    .opacity(value == nil ? 0.6 : 1)
                    .offset(x: x)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.75), value: held)
            // The whole bar, not only as wide as its longest piece: the finger's area below takes this size.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
            .overlay {
                SliderTouch(handles: [x + Self.knob / 2], margin: Self.margin) { held = $0 != nil } onMove: { _, at in
                    set(at - Self.knob / 2, width: width, from: x)
                }
                .padding(.horizontal, -Self.margin)
            }
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value.map { "\($0.formatted()) \(unit)" } ?? String(localized: "feel.a11y.none", defaultValue: "Not answered"))
        .accessibilityAdjustableAction { direction in
            let now: Double = value ?? range.lowerBound
            let next: Double = direction == .increment ? now + 1 : now - 1
            onSet(min(range.upperBound, max(range.lowerBound, next)))
        }
    }

    /// A touch that does not move the knob leaves the value as typed (decimals kept).
    private func set(_ x: CGFloat, width: CGFloat, from: CGFloat) {
        guard abs(x - from) >= 0.5 else { return }
        let part: Double = min(1, max(0, Double(x / width)))
        let next: Double = (range.lowerBound + part * span).rounded()
        guard next != value else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        onSet(next)
    }
}

/// One activity choice as a line: the tick, the words, and how much of a week it is.
private struct BaselineActivityRow: View {
    let index: Int
    let level: ActivityLevel
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(selected ? HomeTheme.day.green : HomeTheme.day.green.opacity(0.4))
                VStack(alignment: .leading, spacing: 2) {
                    Text(level.title).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(level.body).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<5, id: \.self) { j in
                        Capsule().fill(HomeTheme.day.green.opacity(j <= index ? 1 : 0.2))
                            .frame(width: 4, height: CGFloat(8 + j * 5))
                    }
                }
                .accessibilityHidden(true)
            }
            .profileRowLine()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The onboarding's activity cards: they rise in one after another (55 ms apart) and give a little when selected.
struct ActivityCard: View {
    let index: Int
    let level: ActivityLevel
    let selected: Bool
    let action: () -> Void
    @State private var entered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(level.title).font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                    Spacer()
                    if selected { Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(FAColor.forestSoft) }
                }
                Text(level.body).font(FATypography.sans(13, relativeTo: .subheadline)).foregroundStyle(ProfilePalette.muted).lineSpacing(4).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 14).padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Color(hex: 0x4A8A5C, opacity: 0.13) : ProfilePalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(selected ? FAColor.forestSoft : ProfilePalette.hairline, lineWidth: selected ? 2 : 1) }
            .scaleEffect(selected ? 1.015 : 1)
            .opacity(entered ? 1 : 0)
            .offset(y: entered ? 0 : 14)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
        .onAppear {
            withAnimation(.easeOut(duration: 0.26).delay(Double(index) * 0.055)) { entered = true }
        }
    }
}
