import SwiftUI

/// The science behind a score as a few large cards (approved mockup, 2026-12-22): the finding with its study, what counts, what
/// lifts it, what limits it. Every line is cut from the approved explanation (`ScoreExplainerCopy`), and the sentence that says
/// what the score is not stands whole at the end, with the legal wording.
struct ScoreSciencePage: View {
    let kind: MealScoreKind
    @Environment(\.dismiss) private var dismiss

    private var copy: ScoreExplainerCopy { .copy(for: kind) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                top
                finding
                counts
                foods(String(localized: "scoreX.liftsIt", defaultValue: "Lifts it"), copy.lifts, look: kind.look, value: 1)
                foods(String(localized: "scoreX.limitsIt", defaultValue: "Limits it"), copy.limits, look: .micros, value: 0.16)
                VStack(alignment: .leading, spacing: 14) {
                    Text(copy.science.describes).font(FATypography.display(22, relativeTo: .title3)).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    ScoreLegalNote(withCarbs: kind == .glycemic)
                }
                .padding(.top, 18)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 48)
        }
        .fuelSheet()
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { dismiss() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                    Text(kind.title).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1)
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            Text(String(localized: "scoreX.science.title", defaultValue: "Understand the science"))
                .font(FATypography.display(40, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.bottom, 8)
    }

    /// The study's own figure when it has one; otherwise its sentence is the big thing on the card.
    private var finding: some View {
        let science = copy.science
        return VStack(alignment: .leading, spacing: 0) {
            if let number = science.number { figure(number) }
            if science.number == nil { headline(science.headline, size: 36) }
            FuelInstrument(kind: kind.drawing, value: 0.8).frame(height: 136).padding(.horizontal, -10).padding(.vertical, 18)
            if science.number != nil { headline(science.headline, size: 25) }
            if let body = science.body {
                Text(body).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4).padding(.top, science.number == nil ? 0 : 12)
            }
            Text(science.source).font(FATypography.sans(14, relativeTo: .footnote)).padding(.top, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
        .fuelGroundCard(kind.look, padding: 24, radius: 36)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ number: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(number).font(.system(size: 88, weight: .light)).tracking(-5)
            Text(verbatim: "g").font(FATypography.sans(24, relativeTo: .title3))
        }
        .lineLimit(1).minimumScaleFactor(0.5)
    }

    private func headline(_ text: String, size: CGFloat) -> some View {
        Text(text).font(FATypography.display(size, relativeTo: .title)).lineSpacing(4)
    }

    private var counts: some View {
        let science = copy.science
        return VStack(alignment: .leading, spacing: 20) {
            Text(science.countsTitle).font(FATypography.display(28, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            if science.counts.count == 2 {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(Array(science.counts.enumerated()), id: \.offset) { index, text in
                        VStack(alignment: .leading, spacing: 12) {
                            FuelInstrument(kind: drawing(index), value: 0.6 - 0.1 * Double(index)).frame(height: 80)
                            count(text)
                        }
                    }
                }
            } else {
                ForEach(Array(science.counts.enumerated()), id: \.offset) { index, text in
                    HStack(spacing: 18) {
                        FuelInstrument(kind: drawing(index), value: 0.7 - 0.2 * Double(index)).frame(width: 116, height: 64)
                        count(text)
                    }
                }
            }
            Text(science.countsNote).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(3)
        }
        .fixedSize(horizontal: false, vertical: true)
        .fuelGroundCard(.green, padding: 24, radius: 36)
    }

    private func count(_ text: String) -> some View {
        Text(text).font(FATypography.sans(18, relativeTo: .body)).lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The amount is drawn as a measure, the variety as drops.
    private func drawing(_ index: Int) -> FuelInstrument.Kind {
        let order: [FuelInstrument.Kind] = switch kind {
        case .digestion: [.grain, .drops]
        case .inflammation: [.drops, .oil]
        case .glycemic: [.strands, .grain, .drops]
        }
        return order[min(index, order.count - 1)]
    }

    private func foods(_ title: String, _ items: [String], look: FuelGround.Look, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(FATypography.display(28, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            FuelInstrument(kind: kind.drawing, value: value).frame(height: 100).padding(.horizontal, -10).padding(.vertical, 16)
            ForEach(items, id: \.self) { item in
                Text(item).font(FATypography.sans(18, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1).accessibilityHidden(true) }
            }
        }
        .fuelGroundCard(look, padding: 24, radius: 36)
    }
}
