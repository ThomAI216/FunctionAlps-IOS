import SwiftUI

/// The signs of a meal side by side, each with its name.
struct MealSignRow: View {
    let signs: [MealSign]
    let ground: MealGround

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(signs, id: \.self) { sign in
                VStack(spacing: 7) {
                    FineMark(sign, on: ground).frame(width: 46, height: 46)
                    Text(sign.name).font(FATypography.sans(13, relativeTo: .footnote))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// How the meal sat as a small button: its drawing and its word, green, orange or red on white; a quiet question while nothing was noted.
struct MealFeltButton: View {
    let felt: MealFeltWord?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            pill
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var pill: some View {
        if let felt {
            let ink = Color(hex: Self.ink(felt.tone))
            HStack(spacing: 7) {
                FineMark(Self.drawing(felt.tone), tint: ink).frame(width: 26, height: 26)
                Text(felt.word).font(FATypography.sans(13.5, .semibold, relativeTo: .footnote)).lineLimit(1)
            }
            .foregroundStyle(ink)
            .modifier(Pill(filled: true))
        } else {
            HStack(spacing: 7) {
                FineMark(.ask).frame(width: 24, height: 24)
                Text(MealCardCopy.ask).font(FATypography.sans(13.5, .medium, relativeTo: .footnote)).lineLimit(1)
            }
            .modifier(Pill(filled: false))
        }
    }

    private struct Pill: ViewModifier {
        let filled: Bool

        func body(content: Content) -> some View {
            content
                .padding(.leading, 10).padding(.trailing, 13)
                .frame(minHeight: 38)
                .background(Color.white.opacity(filled ? 1 : 0.14), in: Capsule())
                .overlay { if !filled { Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5) } }
        }
    }

    /// Each one holds better than 4.5:1 on white.
    nonisolated static func ink(_ tone: ReactionTone) -> UInt32 {
        switch tone {
        case .positive: 0x16703E
        case .mild: 0x9C4C00
        case .strong: 0xB0261E
        case .neutral: 0x4F5A54
        }
    }

    nonisolated static func drawing(_ tone: ReactionTone) -> FineFelt {
        switch tone {
        case .positive, .neutral: .calm
        case .mild: .sagging
        case .strong: .tight
        }
    }
}

/// What unfolding brings: the five instruments of the day's summary for this meal, the three qualities with their word, the estimate.
struct MealCardDetails: View {
    let content: MealCardContent
    let digestion: MealDigestionProfile?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MealCardRule().padding(.bottom, 18)
            FuelInstrumentRow(shares: content.shares, large: true, namesInColour: true, ground: content.ground)
                .padding(.horizontal, -6)
            if let scores = content.scores {
                MealCardRule().padding(.top, 18).padding(.bottom, 16)
                VStack(spacing: 14) {
                    ForEach(MealScoreKind.allCases) { kind in quality(kind, value: kind.value(in: scores)) }
                }
            }
            if content.felt == nil, let digestion { estimate(digestion) }
        }
        .padding(.top, 20)
    }

    private func quality(_ kind: MealScoreKind, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(kind.title).font(FATypography.display(18, relativeTo: .headline))
                Spacer(minLength: 0)
                Text(ScoreBands.word(value)).font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            FuelInstrument(kind: kind.drawing, value: Double(value) / 100, tint: Color(kind.share.line(on: content.ground)), fills: true)
                .frame(height: 36)
        }
    }

    /// Quiet and dashed: it is an estimate, and it leaves as soon as the member says how it went.
    private func estimate(_ profile: MealDigestionProfile) -> some View {
        HStack(spacing: 10) {
            FineMark(.estimate).frame(width: 28, height: 24)
            Text(MealCardCopy.digestion(profile)).font(FATypography.sans(14, relativeTo: .subheadline))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 40)
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
        .padding(.top, 20)
        .transition(.opacity)
    }
}

struct MealCardRule: View {
    var body: some View { Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1) }
}

/// What was folded fades in; with Reduce Motion the card takes its new size at once and only this fade is left.
struct MealCardAppears: ViewModifier {
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 8)
            .onAppear { withAnimation(.easeOut(duration: 0.4).delay(reduceMotion ? 0 : 0.08)) { shown = true } }
    }
}

private extension MealScoreKind {
    /// The instrument whose colour the quality wears.
    var share: FuelShare.Kind {
        switch self {
        case .digestion: .fibre
        case .inflammation: .fat
        case .glycemic: .carbs
        }
    }
}
