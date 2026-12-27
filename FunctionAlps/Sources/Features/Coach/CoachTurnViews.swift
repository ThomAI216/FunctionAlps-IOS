import SwiftUI

/// The page's round close button.
struct CoachCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(HomeTheme.day.ink)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.85), in: Circle())
                .overlay { Circle().strokeBorder(HomeTheme.day.green.opacity(0.2), lineWidth: 1) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
    }
}

/// The member's question in a bubble on the right; Orbi's answer as plain words beside it, then its cards, or the way
/// onward when the question was not for it.
struct CoachTurnView: View {
    let turn: CoachTurn
    /// Only the last answer's Orbi moves: a long talk must not run one clock per answer.
    let live: Bool
    let onMessages: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        if turn.role == .user { question } else { answer }
    }

    private var question: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 24, bottomTrailingRadius: 6, topTrailingRadius: 24, style: .continuous)
        return Text(turn.text)
            .font(FATypography.sans(16, relativeTo: .body))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(HomeTheme.day.green, in: shape)
            .padding(.leading, 56)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel(String(localized: "coach.a11y.you", defaultValue: "You: \(turn.text)"))
    }

    private var answer: some View {
        HStack(alignment: .top, spacing: 12) {
            FAOrbMark(size: 46, animated: live)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 14) {
                Text(turn.text)
                    .font(FATypography.sans(17, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(turn.text)"))
                if turn.kind == .emergency { callButtons }
                if turn.kind == .referral {
                    CoachActionButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner"), symbol: "message", action: onMessages)
                }
                ForEach(Array(turn.cards.enumerated()), id: \.offset) { _, card in
                    CoachCardView(card: card)
                }
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var callButtons: some View {
        VStack(spacing: 10) {
            CoachActionButton(title: String(localized: "coach.call144", defaultValue: "Call 144"), symbol: "phone", look: .urgent) { call("144") }
            CoachActionButton(title: String(localized: "coach.call112", defaultValue: "Call 112"), symbol: "phone", look: .urgentSecond) { call("112") }
        }
    }

    private func call(_ number: String) {
        if let url = URL(string: "tel:\(number)") { openURL(url) }
    }
}

struct CoachActionButton: View {
    enum Look { case main, urgent, urgentSecond }

    let title: String
    var symbol: String? = nil
    var look: Look = .main
    let action: () -> Void

    private static let red = Color(hex: 0xA3271C)
    private var height: CGFloat { look == .main ? 52 : 60 }

    private var ink: Color { look == .urgentSecond ? Self.red : Color.white }

    private var ground: Color {
        switch look {
        case .main: return HomeTheme.day.button
        case .urgent: return Self.red
        case .urgentSecond: return Color.white
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).accessibilityHidden(true)
                }
                Text(title).font(FATypography.sans(look == .main ? 16 : 18, .semibold, relativeTo: .headline)).multilineTextAlignment(.center)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: height)
            .background { if look == .main { ButtonGlass() } else { Capsule().fill(ground) } }
            .overlay { Capsule().strokeBorder(Self.red.opacity(look == .urgentSecond ? 0.5 : 0), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Why there is no answer, and what can be done. The question stays on the page.
struct CoachProblemView: View {
    let problem: NutritionCoachViewModel.Problem
    let retry: () -> Void
    let consents: () -> Void
    let messages: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .font(FATypography.sans(14.5, relativeTo: .callout))
                .foregroundStyle(HomeTheme.day.ink)
            button
        }
        .fuelPane(radius: 22, padding: 16)
    }

    private var message: String {
        switch problem {
        case .consent: String(localized: "coach.consent", defaultValue: "To answer, I need your agreement to the processing of your health data. You can give it in your consents.")
        case .aiOff: String(localized: "coach.aiOff", defaultValue: "AI is turned off for your account, so I can't answer. Your practitioner can help you turn it back on.")
        case .dailyLimit: String(localized: "coach.limit", defaultValue: "That is all my questions for today. Come back tomorrow.")
        case .failed(let text): text
        }
    }

    @ViewBuilder
    private var button: some View {
        switch problem {
        case .consent: CoachActionButton(title: String(localized: "consents.heading", defaultValue: "Your consents"), action: consents)
        case .aiOff: CoachActionButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner"), action: messages)
        case .dailyLimit: EmptyView()
        case .failed: CoachActionButton(title: String(localized: "action.retry", defaultValue: "Try again"), action: retry)
        }
    }
}
