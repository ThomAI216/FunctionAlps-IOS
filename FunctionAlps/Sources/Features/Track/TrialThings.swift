import SwiftUI

/// A thing to do, with its words and what a tap on it does.
@MainActor
struct TrialThing: Identifiable {
    let thing: TrialDo
    let face: TrialDayFace
    let track: TrackService
    let sex: MemberProfile.Sex?

    nonisolated var id: String { thing.id }
    var action: TrackAction? { thing.kind == .action ? face.day.actions.first { $0.key == thing.key } : nil }
    var card: ActionCardRow? { action?.habitBankId.flatMap { track.cards[$0] } }
    private var content: ActionCardContent? { card.map { ActionCardLogic.content(card: $0, habit: nil, locale: face.locale) } }
    var pick: (session: TrialSession, others: [TrialSession])? { thing.pick(sex: sex) }

    var title: String {
        if let action { return TrackLogic.actionTitle(action, card: card, locale: face.locale) }
        if thing.kind == .workout, thing.lead, let session = pick?.session { return Self.name(session, locale: face.locale) }
        return TrackLogic.text(thing.titleEn, thing.titleFr, locale: face.locale) ?? ""
    }

    var note: String? {
        if let note = TrackLogic.text(thing.noteEn, thing.noteFr, locale: face.locale) { return note }
        if let action { return TrackLogic.text(action.howEn, action.howFr, locale: face.locale) }
        if thing.kind == .workout, !thing.lead, let session = pick?.session { return Self.name(session, locale: face.locale) }
        return nil
    }

    var minutes: Int? { thing.minutes ?? pick?.session.minutes }

    /// A guided time in the app (the breath, a timer): the action's own card says so.
    var doing: ActionDoing? {
        guard let card, let content, let minutes = ActionDay.timer(content) else { return nil }
        return ActionDoing(id: thing.tick, title: title, look: ActionLook.of(card), minutes: minutes, pace: BreathPace.guide(content), breath: content.kind == .breath)
    }

    static func name(_ session: TrialSession, locale: String) -> String { TrackLogic.text(session.titleEn, session.titleFr, locale: locale) ?? session.titleEn }
}

/// "Do today": every thing with its mark, and one tap to do it.
struct TrialThingsPane: View {
    let face: TrialDayFace
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var sex: MemberProfile.Sex?
    @State private var doing: ActionDoing?

    var body: some View {
        let things = face.plan.things.filter { $0.kind != .keep }.map { TrialThing(thing: $0, face: face, track: dependencies.track, sex: sex) }.filter { !$0.title.isEmpty }
        if !things.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "trial.do.title", defaultValue: "Do today")).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.84))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 2)
                ForEach(things) { row($0) }
            }
            .modifier(TrialPane())
            .task { if sex == nil { sex = (try? await dependencies.members.currentMember())?.profile?.sex } }
            .fullScreenCover(item: $doing) { task in
                ActionDoingView(doing: task) { Task { await dependencies.track.markDone(key: task.id, day: face.day.day) } }
            }
        }
    }

    private func row(_ item: TrialThing) -> some View {
        let done = TrialLogic.isDone(item.thing, day: face.day.day, on: face.date, record: TrialDayFace.record(dependencies))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 4) {
                Button { Task { await dependencies.track.toggle(key: item.thing.tick, day: face.day.day) } } label: {
                    TrialMark(done: done, tones: face.theme.tones).frame(width: 40, height: 48, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? String(localized: "plan.a11y.done", defaultValue: "Done: \(item.title)")
                                         : String(localized: "plan.a11y.markDone", defaultValue: "Mark as done: \(item.title)"))
                Button { open(item) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(FATypography.sans(17, .medium, relativeTo: .body))
                            if let note = item.note { Text(note).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.8)) }
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let minutes = item.minutes { Text(TrialWords.minutes(minutes)).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.84)).fixedSize() }
                        Image(systemName: item.doing != nil || item.thing.kind == .workout ? "play.fill" : "chevron.right")
                            .font(.system(size: 13, weight: .semibold)).opacity(0.85).accessibilityHidden(true)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if item.thing.lead, let others = item.pick?.others, !others.isEmpty { choices(others) }
        }
        .padding(.vertical, 5)
    }

    private func choices(_ sessions: [TrialSession]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(sessions) { session in
                Button { router.push(.training(session.id)) } label: {
                    Text([String(localized: "trial.or", defaultValue: "Or") + " " + TrialThing.name(session, locale: face.locale), session.minutes.map(TrialWords.minutes)].compactMap { $0 }.joined(separator: " · "))
                        .font(FATypography.sans(14, .medium, relativeTo: .footnote))
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .overlay { Capsule().strokeBorder(Color.white.opacity(0.4), lineWidth: 1) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 44)
    }

    private func open(_ item: TrialThing) {
        if let task = item.doing { doing = task; return }
        switch item.thing.kind {
        case .action: router.push(.habit(item.thing.key))
        case .checkin: router.openCheckin()
        case .meal: if let url = URL(string: "functionalps://food?capture=1") { router.open(url) }
        case .drinks: router.push(.foodLife(.drinks))
        case .workout: if let session = item.pick?.session { router.push(.training(session.id)) }
        case .keep: break
        }
    }
}
