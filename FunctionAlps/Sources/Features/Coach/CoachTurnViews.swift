import SwiftUI

/// The member's question in a bubble on the right; Orbi's answer as plain words on a pane, with the way onward when the
/// question was not for it.
struct CoachTurnView: View {
    let turn: CoachTurn
    let onMessages: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        if turn.role == .user { question } else { answer }
    }

    private var question: some View {
        Text(turn.text)
            .font(FATypography.sans(15, relativeTo: .body))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(HomeTheme.day.button, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.leading, 48)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel(String(localized: "coach.a11y.you", defaultValue: "You: \(turn.text)"))
    }

    private var answer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(turn.text)
                .font(FATypography.sans(15.5, relativeTo: .body))
                .lineSpacing(4)
                .foregroundStyle(HomeTheme.day.ink)
                .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(turn.text)"))
            if turn.kind == .emergency { callButtons }
            if turn.kind == .referral {
                CoachActionButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner"), action: onMessages)
            }
        }
        .fuelPane(radius: 22, padding: 16)
    }

    private var callButtons: some View {
        HStack(spacing: 10) {
            CoachActionButton(title: String(localized: "coach.call144", defaultValue: "Call 144")) { call("144") }
            CoachActionButton(title: String(localized: "coach.call112", defaultValue: "Call 112")) { call("112") }
        }
    }

    private func call(_ number: String) {
        if let url = URL(string: "tel:\(number)") { openURL(url) }
    }
}

struct CoachActionButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(FATypography.sans(14, .semibold, relativeTo: .callout))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(HomeTheme.day.button, in: Capsule())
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
