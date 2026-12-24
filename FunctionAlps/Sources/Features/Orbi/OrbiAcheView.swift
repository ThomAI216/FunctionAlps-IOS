import SwiftUI

/// The fixed form about an ache (`OrbiAche`, docs/orbi.md). An answered question folds to its line and opens again with a tap. The exercises and the
/// notice are the same for everybody, there from the start: nothing here depends on an answer. Only the button sends.
struct OrbiAcheView: View {
    let model: OrbiModel
    let ref: String
    let form: OrbiAche
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var again: Step?
    @Environment(\.groundInk) private var inks

    private enum Step: Int, CaseIterable { case since, start, signs }

    private var editable: Bool { form.sending == .notSent || form.sending == .failed }

    private func answered(_ step: Step) -> String? {
        switch step {
        case .since: form.since?.title
        case .start: form.start?.title
        // The last one takes several answers: it stays open.
        case .signs: nil
        }
    }

    private var current: Step { again ?? Step.allCases.first { answered($0) == nil } ?? .signs }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(form.area.title).font(FATypography.display(30, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            words(OrbiAche.first)
            if editable || form.sending == .sending { questions } else { sent }
            mobility
            words(OrbiAche.notice).padding(.horizontal, 4)
        }
        .foregroundStyle(inks.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The three questions

    private var questions: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Step.allCases, id: \.self) { step in
                if step == current { open(step) } else if let answer = answered(step) { line(step, answer) }
            }
            if form.sending == .failed {
                words(String(localized: "orbi.ache.failed", defaultValue: "It didn't send. Try again.")).padding(.top, 16)
            }
            FuelButton(title: String(localized: "orbi.ache.send", defaultValue: "Send to my team"), busy: form.sending == .sending) {
                Task { await model.sendAche(ref) }
            }
            .disabled(!form.complete || form.sending == .sending)
            .opacity(form.complete ? 1 : 0.5)
            .padding(.top, 22)
            words(String(localized: "orbi.ache.nothing", defaultValue: "Nothing leaves without you.")).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.top, 10)
        }
    }

    private func title(_ step: Step) -> String {
        switch step {
        case .since: OrbiAche.sinceQuestion
        case .start: OrbiAche.startQuestion
        case .signs: OrbiAche.signsQuestion
        }
    }

    private func line(_ step: Step, _ answer: String) -> some View {
        VStack(spacing: 0) {
            Button { move { again = step } } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(title(step)).font(FATypography.sans(15.5, relativeTo: .callout))
                    Text(answer).font(FATypography.sans(15.5, .semibold, relativeTo: .callout)).multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.vertical, 10).frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!editable)
            .accessibilityElement(children: .combine)
            OrbiRule()
        }
    }

    private func open(_ step: Step) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title(step)).font(FATypography.display(26, relativeTo: .title2)).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Text(String(localized: "orbi.ache.step", defaultValue: "\(step.rawValue + 1) of \(Step.allCases.count)")).font(FATypography.sans(14, relativeTo: .footnote)).fixedSize()
            }
            FuelFlow { choices(step) }.disabled(!editable)
        }
        .padding(.top, 20)
    }

    @ViewBuilder
    private func choices(_ step: Step) -> some View {
        switch step {
        case .since:
            ForEach(OrbiAche.Since.allCases, id: \.self) { value in
                OrbiPill(title: value.title, on: form.since == value) { move { model.editAche(ref) { $0.since = value }; again = nil } }
            }
        case .start:
            ForEach(OrbiAche.Start.allCases, id: \.self) { value in
                OrbiPill(title: value.title, on: form.start == value) { move { model.editAche(ref) { $0.start = value }; again = nil } }
            }
        case .signs:
            ForEach(OrbiAche.Sign.allCases, id: \.self) { value in
                OrbiPill(title: value.title, on: form.signs.contains(value)) { model.editAche(ref) { $0.toggle(value) } }
            }
        }
    }

    private func move(_ change: () -> Void) { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { change() } }

    private var sent: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(localized: "orbi.ache.sent", defaultValue: "Your team has been told. They answer you in Messages."))
                .font(FATypography.display(23, relativeTo: .title2)).fixedSize(horizontal: false, vertical: true)
            OrbiLink(title: String(localized: "orbi.ache.messages", defaultValue: "See it in Messages")) { router.push(.messages) }
        }
    }

    // MARK: The same for everybody

    @ViewBuilder
    private var mobility: some View {
        let block = OrbiMobility(area: form.area, published: model.exercises ?? [])
        if !block.exercises.isEmpty {
            OrbiExercises(model: model, ref: ref, items: block.exercises, area: form.area.title, title: OrbiMobility.title, line: OrbiMobility.line)
        }
    }

    private func words(_ text: String) -> some View {
        Text(text).font(FATypography.sans(14.5, relativeTo: .footnote)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
}
