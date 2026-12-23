import SwiftUI

/// The Expo `profile-feedback.tsx`: the PRODUCT channel. Leads with what it is NOT (the nutritionist
/// row sits before the box), and the acknowledgement says what happens next.
struct FeedbackView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var message = ""
    @State private var busy = false
    @State private var sent = false
    @State private var errorMessage: String?
    @FocusState private var focused: Bool

    var body: some View {
        QuietPage {
            if sent {
                QuietTop(title: String(localized: "profile.feedback", defaultValue: "Your feedback"), backLabel: String(localized: "tab.profile", defaultValue: "Profile"))
                thanks
            } else {
                QuietTop(title: String(localized: "profile.feedback.title", defaultValue: "Tell us about the app"), backLabel: String(localized: "tab.profile", defaultValue: "Profile"))
                form
            }
        }
    }

    private var thanks: some View {
        VStack(spacing: 12) {
            FineArt(.linked, tint: HomeTheme.day.green)
                .frame(width: 200, height: 200)
            Text(String(localized: "feedback.thanks.title", defaultValue: "Thank you")).font(FATypography.display(36, relativeTo: .largeTitle))
                .accessibilityAddTraits(.isHeader)
            Group {
                Text(String(localized: "feedback.thanks.body1", defaultValue: "A real person reads every one of these. We will go through what you wrote and come back to you about it."))
                Text(String(localized: "feedback.thanks.body2", defaultValue: "This is genuinely how the app gets better, so thank you for taking the time."))
            }
            .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
            Button { sent = false } label: {
                Text(String(localized: "feedback.again", defaultValue: "Write something else")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 32)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "feedback.intro", defaultValue: "What is confusing, what is slow, what is missing, what you wish it did. Anything at all about using the app. It helps us more than you would think, and small remarks are often the most useful ones."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8).padding(.bottom, 8)

            // The split, said plainly and before the box.
            QuietLink(title: String(localized: "feedback.clinical.title", defaultValue: "Question about your health or your plan?"),
                      sub: String(localized: "feedback.clinical.sub", defaultValue: "That goes to your nutritionist instead. Tap here to message her.")) {
                router.profilePath.append(.messages)
            }

            box

            if let errorMessage {
                Text(errorMessage).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(QuietColor.red).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }

            FuelButton(title: busy ? String(localized: "feedback.sending", defaultValue: "Sending...") : String(localized: "feedback.send", defaultValue: "Send feedback"), busy: busy) {
                Task { await submit() }
            }
            .disabled(empty)
            .opacity(empty ? 0.45 : 1)
            .padding(.top, 14)
        }
    }

    private var empty: Bool { message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var box: some View {
        TextField(String(localized: "feedback.placeholder", defaultValue: "What is on your mind?"), text: $message, axis: .vertical)
            .lineLimit(7...14)
            .focused($focused)
            .font(FATypography.sans(16, relativeTo: .body))
            .padding(18)
            .frame(minHeight: 200, alignment: .top)
            .background(Color.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(HomeTheme.day.green.opacity(message.isEmpty ? 0.16 : 0.6), lineWidth: 1) }
            .padding(.top, 18)
    }

    private func submit() async {
        guard !busy else { return }
        focused = false
        busy = true
        errorMessage = nil
        do {
            try await dependencies.account.sendFeedback(message)
            sent = true
            message = ""
        } catch {
            errorMessage = String(localized: "feedback.failed", defaultValue: "That did not send. Please try again.")
        }
        busy = false
    }
}
