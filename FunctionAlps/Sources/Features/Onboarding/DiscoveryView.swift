import Observation
import SwiftUI

@MainActor
@Observable
final class DiscoveryModel {
    let member: Member
    var draft: DiscoveryDraft { didSet { draft.save(userId: member.userId) } }
    private(set) var step: DiscoveryStep
    private(set) var saving = false
    private(set) var failed = false

    private let profile: ProfileService
    private let checkins: CheckinService
    private let backend: any FunctionAlpsBackend
    private let onFinished: () -> Void

    init(member: Member, dependencies: AppDependencies, onFinished: @escaping () -> Void) {
        self.member = member
        profile = dependencies.profile
        checkins = dependencies.checkins
        backend = dependencies.backend
        self.onFinished = onFinished
        var draft = DiscoveryDraft.load(userId: member.userId)
        if let known = member.profile {
            draft.sex = draft.sex ?? known.sex?.rawValue
            draft.activity = draft.activity ?? known.activityLevel
            if draft.age.isEmpty { draft.age = known.age.map { "\($0)" } ?? "" }
            if draft.height.isEmpty { draft.height = known.heightCm.map(Self.plain) ?? "" }
            if draft.weight.isEmpty { draft.weight = known.weightKg.map(Self.plain) ?? "" }
        }
        self.draft = draft
        // Left half-way: it opens where it was. The end is always reached again, so that it is saved.
        step = DiscoveryStep(rawValue: min(draft.step, DiscoveryStep.wake.rawValue)) ?? .hello
        #if DEBUG
        if let page = Showcase.nutritionPage, let index = Int(page), let shown = DiscoveryStep(rawValue: index) { step = shown }
        #endif
    }

    private static func plain(_ v: Double) -> String { v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v) }

    var firstName: String? { DiscoveryLogic.firstName(member.firstName) }
    var canGoOn: Bool { DiscoveryLogic.canGoOn(step, draft) }

    /// What the practice already holds goes into the fields still empty.
    func prefill() async {
        let read = await profile.intakeBaseline(patientId: member.patientId)
        let known = IntakeBaselineLogic.merge(profile: IntakeBaselineLogic.partial(fromProfile: member.profile), intake: IntakeBaselineLogic.baseline(from: read),
                                              capturedOn: read?.capturedOn).values
        var d = draft
        d.sex = d.sex ?? known.sex?.rawValue
        d.activity = d.activity ?? known.activity?.rawValue
        if d.age.isEmpty, let age = known.age { d.age = "\(age)" }
        if d.height.isEmpty, let height = known.heightCm { d.height = Self.plain(height) }
        if d.weight.isEmpty, let weight = known.weightKg { d.weight = Self.plain(weight) }
        if d != draft { draft = d }
    }

    func back() {
        guard let before = DiscoveryStep(rawValue: step.rawValue - 1) else { return }
        failed = false
        step = before
        draft.step = before.rawValue
    }

    func next() async {
        guard canGoOn, !saving else { return }
        if step == .wake {
            guard await save() else { return }
        }
        guard let after = DiscoveryStep(rawValue: step.rawValue + 1) else { return }
        step = after
        draft.step = after.rawValue
    }

    /// One touch answers and goes on, after the time to see it.
    func choose(_ path: WritableKeyPath<DiscoveryDraft, String?>, _ value: String) async {
        let here = step
        draft[keyPath: path] = value
        try? await Task.sleep(for: .milliseconds(380))
        if step == here { await next() }
    }

    /// The figures first: without them the app cannot open. Then day 1's answers, then the stamp.
    private func save() async -> Bool {
        guard let sex = draft.sex.flatMap(MemberProfile.Sex.init(rawValue:)), let activity = draft.activity.flatMap(ActivityLevel.init(rawValue:)),
              let values = BaselineLogic.resolve(sex: sex, age: draft.age, height: draft.height, weight: draft.weight, activity: activity) else {
            step = .body
            return false
        }
        saving = true
        failed = false
        defer { saving = false }
        do {
            _ = try await profile.saveBaseline(patientId: member.patientId, values: values)
            // Somebody already on day 1 keeps what they answered there.
            let begun = try await backend.trackResponses(patientId: member.patientId).contains { $0.questionnaireId == DiscoveryLogic.questionnaire }
            if !begun {
                _ = try await backend.saveTrackResponse(TrackResponseWrite(patientId: member.patientId, questionnaireId: DiscoveryLogic.questionnaire,
                                                                          answers: DiscoveryLogic.answers(draft), submit: false, at: Date()))
            }
            _ = try await profile.completeOnboarding(patientId: member.patientId)
            return true
        } catch {
            Log.auth.error("discovery: \(String(describing: error), privacy: .public)")
            failed = true
            return false
        }
    }

    func finish(checkin: Bool) {
        DiscoveryDraft.clear(userId: member.userId)
        AppDelegate.pendingRoute = checkin ? URL(string: "functionalps://checkin/\(checkins.currentSlot.rawValue)") : nil
        onFinished()
    }
}

/// Orbi gets to know somebody. His first thread goes round as they answer: it is the progress bar.
struct DiscoveryView: View {
    @Environment(AppDependencies.self) private var dependencies
    let member: Member
    let onFinished: () -> Void
    @State private var model: DiscoveryModel?

    var body: some View {
        Group {
            if let model { DiscoveryPage(model: model) } else { LaunchView() }
        }
        .task {
            if model == nil { model = DiscoveryModel(member: member, dependencies: dependencies, onFinished: onFinished) }
            await model?.prefill()
        }
    }
}

private struct DiscoveryPage: View {
    @Bindable var model: DiscoveryModel
    @FocusState private var focus: String?

    private var page: LivingPage {
        switch model.step {
        case .hello, .body: .home(hour: 7)
        case .sex, .week: .home(hour: 9)
        case .activity, .goals: .home(hour: 12)
        case .wake: .home(hour: 16)
        case .done: .home(hour: 21)
        }
    }

    var body: some View {
        EntrancePage(page: page, woven: model.step.woven, onBack: model.step == .hello || model.step == .done ? nil : { model.back() }) {
            question
        } foot: {
            foot
        }
        .livingGround(page, bar: false)
        .animation(.easeInOut(duration: 0.35), value: model.step)
        .sensoryFeedback(.success, trigger: model.step == .done) { _, done in done }
    }

    @ViewBuilder private var question: some View {
        switch model.step {
        case .hello:
            EntranceTitle(text: model.firstName.map { String(localized: "discovery.hello.named", defaultValue: "Hello, \($0). I am Orbi.") }
                          ?? String(localized: "discovery.hello", defaultValue: "Hello. I am Orbi."),
                          line: String(localized: "discovery.hello.line", defaultValue: "I am an AI. I guide you step by step, in writing. Let's get to know each other, in a few short questions."))
            Text(String(localized: "discovery.hello.team", defaultValue: "The FunctionAlps team can see what you note here, to help you."))
                .font(FATypography.sans(16, relativeTo: .callout)).opacity(0.9)
        case .body:
            EntranceTitle(text: String(localized: "discovery.body.title", defaultValue: "A few measures."),
                          line: String(localized: "discovery.body.line", defaultValue: "To estimate your energy, nothing else."))
            number(String(localized: "discovery.body.age", defaultValue: "Age"), $model.draft.age, "age", String(localized: "baseline.years", defaultValue: "years"), BaselineLogic.ageError)
            number(String(localized: "profile.height", defaultValue: "Height"), $model.draft.height, "height", "cm", BaselineLogic.heightError)
            number(String(localized: "baseline.weight", defaultValue: "Current weight"), $model.draft.weight, "weight", "kg", BaselineLogic.weightError)
        case .sex:
            EntranceTitle(text: String(localized: "discovery.sex.title", defaultValue: "Female or male?"),
                          line: String(localized: "discovery.sex.line", defaultValue: "The energy estimate depends on it."))
            choices([("female", String(localized: "baseline.female", defaultValue: "Female")), ("male", String(localized: "baseline.male", defaultValue: "Male"))], model.draft.sex, \.sex)
        case .week:
            EntranceTitle(text: String(localized: "discovery.week.title", defaultValue: "What do your weeks look like?"))
            choices(DiscoveryLogic.weeks.map { ($0, DiscoveryLogic.name(week: $0)) }, model.draft.week, \.week)
        case .activity:
            EntranceTitle(text: String(localized: "ob.activity.title", defaultValue: "How active are you usually?"))
            VStack(spacing: 10) {
                ForEach(ActivityLevel.allCases) { level in
                    answer(level.title, level.body, on: model.draft.activity == level.rawValue) { Task { await model.choose(\.activity, level.rawValue) } }
                }
            }
        case .goals:
            EntranceTitle(text: String(localized: "discovery.goals.title", defaultValue: "What would you like to improve?"),
                          line: String(localized: "discovery.goals.line", defaultValue: "Three at most."))
            FuelFlow(spacing: 8) {
                ForEach(DiscoveryLogic.goals, id: \.self) { goal in
                    FuelChip(title: DiscoveryLogic.name(goal: goal), on: model.draft.goals.contains(goal), onDeep: page.dark) {
                        model.draft.goals = DiscoveryLogic.toggled(goal, in: model.draft.goals)
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: model.draft.goals)
        case .wake:
            EntranceTitle(text: String(localized: "discovery.wake.title", defaultValue: "Around what time do you get up?"),
                          line: String(localized: "discovery.wake.line", defaultValue: "I will write to you after that, not before."))
            DatePicker(String(localized: "discovery.wake.title", defaultValue: "Around what time do you get up?"), selection: wake, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
        case .done:
            EntranceTitle(text: model.firstName.map { String(localized: "discovery.done.named", defaultValue: "Look, \($0).") }
                          ?? String(localized: "discovery.done", defaultValue: "Look."),
                          line: String(localized: "discovery.done.line", defaultValue: "You have just woven this thread. I am missing thirteen."))
        }
    }

    @ViewBuilder private var foot: some View {
        if model.failed {
            Text(String(localized: "baseline.saveFailed", defaultValue: "We couldn't save that just now. Your answers are safe · try again."))
                .font(FATypography.sans(16, .medium, relativeTo: .callout)).multilineTextAlignment(.center)
        }
        switch model.step {
        case .sex, .week, .activity: EmptyView()
        case .done:
            FuelButton(title: String(localized: "discovery.done.start", defaultValue: "My first check-in"), onDeep: true) { model.finish(checkin: true) }
            EntranceLink(title: String(localized: "discovery.done.alone", defaultValue: "I'll look on my own")) { model.finish(checkin: false) }
        default:
            FuelButton(title: String(localized: "action.continue", defaultValue: "Continue"), busy: model.saving, onDeep: page.dark) {
                focus = nil
                Task { await model.next() }
            }
            .disabled(!model.canGoOn)
            .opacity(model.canGoOn ? 1 : 0.5)
        }
    }

    private var wake: Binding<Date> {
        Binding {
            let parts = model.draft.wake.split(separator: ":").compactMap { Int($0) }
            return Calendar.current.date(bySettingHour: parts.first ?? 7, minute: parts.last ?? 0, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            model.draft.wake = String(format: "%02d:%02d", parts.hour ?? 7, parts.minute ?? 0)
        }
    }

    private func choices(_ options: [(key: String, name: String)], _ chosen: String?, _ path: WritableKeyPath<DiscoveryDraft, String?>) -> some View {
        VStack(spacing: 10) {
            ForEach(options, id: \.key) { option in
                answer(option.name, nil, on: chosen == option.key) { Task { await model.choose(path, option.key) } }
            }
        }
    }

    private func answer(_ name: String, _ line: String?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(FATypography.sans(18, .semibold, relativeTo: .body))
                if let line { Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.85) }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(on ? Color.white : page.ink)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(on ? HomeTheme.day.button : Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func number(_ name: String, _ text: Binding<String>, _ id: String, _ suffix: String, _ error: (String) -> String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(name).font(FATypography.sans(18, .medium, relativeTo: .body))
                Spacer(minLength: 8)
                TextField("", text: text)
                    .keyboardType(id == "age" ? .numberPad : .decimalPad).multilineTextAlignment(.trailing)
                    .font(.system(size: 24, weight: .light)).monospacedDigit().frame(maxWidth: 110)
                    .focused($focus, equals: id)
                    .accessibilityLabel(name + ", " + suffix)
                Text(suffix).font(FATypography.sans(16, relativeTo: .callout)).opacity(0.8).frame(minWidth: 44, alignment: .leading).accessibilityHidden(true)
            }
            .padding(.horizontal, 18).frame(minHeight: 58)
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { focus = id }
            if focus != id, !text.wrappedValue.isEmpty, let wrong = error(text.wrappedValue) {
                Text(wrong).font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(Color(hex: 0x8E1F17)).padding(.leading, 18)
            }
        }
    }
}
