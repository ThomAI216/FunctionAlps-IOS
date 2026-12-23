import SwiftUI

/// "Orbi with Claude": the server's words, "I agree, let's start" and "Not now", nothing chosen in advance. Orbi runs on Claude: nothing
/// is sent before the yes. Shown the first time Orbi is opened, and from the consents page at any time.
struct OrbiConsentView: View {
    let row: OrbiConsent
    var busy = false
    /// A sentence under the buttons, when an answer was not saved.
    var problem: String?
    let onClose: () -> Void
    let onChoose: (Bool) -> Void

    let theme = HomeTheme.day

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(theme.ink)
                        .frame(width: 44, height: 44).background(theme.chip, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 8)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    FAOrbMark(size: 96).frame(maxWidth: .infinity).accessibilityHidden(true)
                    Text(row.title).font(FATypography.display(32, relativeTo: .title)).foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if let summary = row.summary {
                        Text(summary).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    LegalMarkdownView(markdown: row.bodyMd, hideTitle: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 24).padding(.bottom, 16)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let problem {
                    Text(problem).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(theme.ink)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                if busy { ProgressView().tint(theme.green) }
                if row.accepted {
                    TalkButton(title: String(localized: "consents.withdraw", defaultValue: "Withdraw"), theme: theme, main: false) { onChoose(false) }
                } else {
                    TalkButton(title: problem == nil ? String(localized: "orbi.consent.agree", defaultValue: "I agree, let's start") : String(localized: "action.retry", defaultValue: "Try again"),
                               theme: theme, main: true) { onChoose(true) }
                    TalkButton(title: String(localized: "orbi.consent.refuse", defaultValue: "Not now"), theme: theme, main: false) { onChoose(false) }
                }
            }
            .disabled(busy)
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
            .background(theme.sheetBottom)
        }
        .background(theme.sheetTop.ignoresSafeArea())
    }

    static var notSaved: String {
        String(localized: "orbi.consent.notSaved", defaultValue: "Your choice couldn't be saved.")
    }
}
