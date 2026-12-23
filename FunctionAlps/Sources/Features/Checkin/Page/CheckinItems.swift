import SwiftUI

/// One follow-up inside an open card.
struct CheckinItemView: View {
    let model: CheckinPageModel
    let item: CheckinItem
    let ink: CheckinCardInk

    var body: some View {
        switch item {
        case .question(let question): CheckinPillsView(model: model, question: question, ink: ink)
        case .slider(let path, let spec): slider(path, spec)
        case .stool: CheckinStoolView(model: model, ink: ink)
        case .flags:
            GutRedFlagsCard(flags: Binding(get: { model.sheet.redFlags }, set: { next in model.edit { $0.redFlags = next } }))
                .background(FAColor.cream, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .environment(\.colorScheme, .light)
                .id("showcase.flags")
        }
    }

    private func slider(_ path: String, _ spec: SliderSpec) -> some View {
        let step = model.sheet.slider(path).map { FeelingValues.step(Int($0.rounded())) ?? 1 }
        let word = step.map { spec.words[FeelingValues.wordIndex($0)] } ?? ""
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(spec.label).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ink.soft)
                Spacer(minLength: 8)
                Text(verbatim: step.map { "\($0) · \(word)" } ?? "–").font(FATypography.sans(14, .semibold, relativeTo: .callout)).monospacedDigit()
            }
            CheckinSlider(label: spec.label, value: step, spoken: step.map { "\($0), \(word)" } ?? "", ink: ink) { next in
                model.edit { $0.setSlider(path, Double(FeelingValues.stored(next))) }
            }
        }
    }
}

/// A question's answers: the member's usual ones first, the others behind "Show more". The order is taken once, when the question
/// appears, so no pill moves under the finger; a picked one is never hidden.
private struct CheckinPillsView: View {
    let model: CheckinPageModel
    let question: CheckinQuestion
    let ink: CheckinCardInk
    @State private var order: [PillOption]?
    @State private var front: Set<String> = []
    @State private var all = false

    var body: some View {
        let picked = Set(model.sheet.picked(question.path))
        // "How did it show up?" changes its options with the mood: only what the question offers now is drawn.
        let offered = Set(question.options.map(\.key))
        let options = (order ?? question.options).filter { offered.contains($0.key) }
        let shown = all ? options : options.filter { front.contains($0.key) || picked.contains($0.key) }
        let left = options.count - shown.count
        VStack(alignment: .leading, spacing: 10) {
            Text(question.title).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ink.soft)
            FlowLayout(spacing: 8) {
                ForEach(shown) { option in
                    CheckinPill(label: option.label, on: picked.contains(option.key), ink: ink) {
                        front.insert(option.key)
                        model.edit { $0.toggle(question, option.key) }
                    }
                }
                if left > 0 {
                    Button { withAnimation(.easeInOut(duration: 0.25)) { all = true } } label: {
                        Text(String(localized: "checkin.pills.more", defaultValue: "Show \(left) more"))
                            .font(FATypography.sans(14, .semibold, relativeTo: .callout)).underline().foregroundStyle(ink.main)
                            .padding(.horizontal, 10).frame(minHeight: 38).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .onAppear { if order == nil { arrange() } }
        .onChange(of: question.options.map(\.key)) { arrange() }
    }

    private func arrange() {
        let arranged = model.history.arranged(question)
        order = arranged.options
        front = Set(arranged.options.prefix(arranged.front).map(\.key))
    }
}

struct CheckinPill: View {
    let label: String
    let on: Bool
    let ink: CheckinCardInk
    let action: () -> Void

    var body: some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            Text(label).font(FATypography.sans(14, on ? .semibold : .regular, relativeTo: .callout))
                .foregroundStyle(on ? ink.pillOnText : ink.main)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 38)
                .background(on ? ink.pillOn : ink.pill, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// How often today, and which type (the chart's own seven).
private struct CheckinStoolView: View {
    let model: CheckinPageModel
    let ink: CheckinCardInk
    @State private var chart = false

    private var specials: GutSpecials { model.sheet.gut[.stool]?.specials ?? GutSpecials() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(String(localized: "gut.frequency.title", defaultValue: "Frequency (stools / 24h)")).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ink.soft)
                Spacer(minLength: 0)
                round("minus") { step(-1) }.accessibilityLabel(String(localized: "checkin.stool.less", defaultValue: "One less"))
                Text(verbatim: specials.frequency.map(String.init) ?? "–").font(FATypography.sans(20, relativeTo: .title3)).monospacedDigit().frame(minWidth: 24)
                round("plus") { step(1) }.accessibilityLabel(String(localized: "checkin.stool.more", defaultValue: "One more"))
            }
            Button { chart = true } label: {
                HStack(spacing: 8) {
                    Text(String(localized: "gut.bristol.title", defaultValue: "Stool type (Bristol scale)")).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ink.soft)
                    Spacer(minLength: 8)
                    Text(specials.bristol.map(GutSchema.bristolLabel) ?? String(localized: "checkin.stool.choose", defaultValue: "Choose")).font(FATypography.sans(14, .semibold, relativeTo: .callout))
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .id("showcase.stool")
        .sheet(isPresented: $chart) {
            BristolChartSheet(selected: specials.bristol, accent: Color(hex: GutSchema.stool.accentHex)) { type in
                model.edit { $0.gut[.stool, default: .empty].specials.bristol = type }
            }
            // The chart is a light page, also in the evening.
            .preferredColorScheme(.light)
        }
        #if DEBUG
        .task {
            guard Showcase.screen == .bristolChart else { return }
            try? await Task.sleep(for: .seconds(3))
            chart = true
        }
        #endif
    }

    private func step(_ by: Int) {
        let next = min(15, max(0, (specials.frequency ?? (by > 0 ? 0 : 1)) + by))
        model.edit { $0.gut[.stool, default: .empty].specials.frequency = next }
    }

    private func round(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44).background(ink.pill, in: Circle())
        }
        .buttonStyle(.plain)
    }
}
