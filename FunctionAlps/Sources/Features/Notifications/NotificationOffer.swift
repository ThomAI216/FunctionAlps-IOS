import SwiftUI
import UIKit

/// Orbi asks before the phone does.
@MainActor
enum NotificationOffer {
    /// Twice at most, two weeks apart.
    nonisolated static func may(before: [Date], now: Date) -> Bool {
        before.count < 2 && (before.last.map { now.timeIntervalSince($0) >= 14 * 86_400 } ?? true)
    }

    /// True: they want them. Over whatever is on screen; when nothing can show the page, the answer is "not now", and nothing waits for ever.
    static func ask() async -> Bool {
        // A photo or a check-in that just ended is still going away.
        try? await Task.sleep(for: .milliseconds(700))
        guard let top = topmost(), !top.isBeingDismissed, !top.isBeingPresented else { return false }
        return await withCheckedContinuation { answer in
            let page = UIHostingController(rootView: NotificationOfferView { yes in
                top.dismiss(animated: true) { answer.resume(returning: yes) }
            })
            page.modalPresentationStyle = .fullScreen
            page.modalTransitionStyle = .crossDissolve
            top.present(page, animated: true)
        }
    }

    private static func topmost() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.filter { $0.activationState == .foregroundActive }.flatMap(\.windows)
        var top = windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

struct NotificationOfferView: View {
    let answer: (Bool) -> Void
    @State private var answered = false

    var body: some View {
        GeometryReader { g in
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 24)
                FAOrbMark(size: min(g.size.width * 0.66, 280), tone: .white).padding(.leading, -14)
                Spacer(minLength: 24)
                OrbiTitle(text: String(localized: "notif.offer.title", defaultValue: "Shall I remind you?"), width: g.size.width - 56, size: 44, maxLines: 3)
                Text(String(localized: "notif.offer.body", defaultValue: "The evening, your supplements, a word from your practitioner. Three a day from me, at most."))
                    .font(FATypography.sans(19, relativeTo: .title3)).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                Button { say(true) } label: {
                    Text(String(localized: "notif.offer.yes", defaultValue: "Yes, please")).font(FATypography.sans(18, .semibold, relativeTo: .headline))
                        .foregroundStyle(Color(hex: 0x14231F)).frame(maxWidth: .infinity, minHeight: 56).background(Color.white, in: Capsule())
                }
                .padding(.top, 34)
                Button { say(false) } label: {
                    Text(String(localized: "notif.offer.no", defaultValue: "Not now")).font(FATypography.sans(17, .medium, relativeTo: .body)).frame(maxWidth: .infinity, minHeight: 52)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
            .frame(width: g.size.width, height: g.size.height, alignment: .leading)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white)
        .background { OrbiGroundView(ground: OrbiBackdrop(ground: .late, scenery: nil)).ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
    }

    private func say(_ yes: Bool) {
        guard !answered else { return }
        answered = true
        answer(yes)
    }
}
