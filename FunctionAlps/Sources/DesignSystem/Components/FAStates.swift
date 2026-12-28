import SwiftUI

/// The three non-success states every network-backed screen must render (PRD §43).
struct FALoadingState: View {
    var message: String = String(localized: "state.loading", defaultValue: "Loading…")
    @Environment(\.groundInk) private var ground
    /// A quick read shows neither the orb nor the word.
    @State private var late = false

    var body: some View {
        VStack(spacing: FASpacing.md) {
            FAGatheringOrb(onDark: ground.onDark)
            Text(message).font(FATypography.callout).foregroundStyle(ground.onDark ? Color.white : FAColor.inkSecondary)
                .groundShade()
                .opacity(late ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.35)) { late = true }
        }
    }
}

struct FAErrorState: View {
    let title: String
    let message: String
    var retryTitle: String? = String(localized: "action.retry", defaultValue: "Try again")
    var retry: (() -> Void)?
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(spacing: FASpacing.md) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 32))
                .foregroundStyle(ground.onDark ? Color.white : FAColor.warning)
                .accessibilityHidden(true)
            Text(title).font(FATypography.headline).foregroundStyle(ground.onDark ? Color.white : FAColor.ink)
            Text(message)
                .font(FATypography.callout)
                .foregroundStyle(ground.onDark ? Color.white : FAColor.inkSecondary)
                .multilineTextAlignment(.center)
            if let retry, let retryTitle { button(retryTitle, retry) }
        }
        .padding(FASpacing.xl)
        .modifier(StateOnGround())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func button(_ title: String, _ retry: @escaping () -> Void) -> some View {
        if ground.onDark {
            FuelButton(title: title, onDeep: true, action: retry).frame(maxWidth: 240)
        } else {
            FAButton(title: title, style: .secondary, action: retry).frame(maxWidth: 220)
        }
    }
}

/// On a page's own ground the words of a state stand on its glass; on cream, on the page.
private struct StateOnGround: ViewModifier {
    @Environment(\.groundInk) private var ground

    func body(content: Content) -> some View {
        content.groundPane().padding(.horizontal, ground.onDark ? 12 : 0)
    }
}

struct FAEmptyState: View {
    let title: String
    let message: String
    var systemImage: String = "leaf"
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(spacing: FASpacing.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 28))
                .foregroundStyle(ground.onDark ? Color.white : FAColor.brand)
                .accessibilityHidden(true)
            Text(title).font(FATypography.headline).foregroundStyle(ground.onDark ? Color.white : FAColor.ink)
            Text(message)
                .font(FATypography.callout)
                .foregroundStyle(ground.onDark ? Color.white : FAColor.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(FASpacing.lg)
        .modifier(StateOnGround())
        .frame(maxWidth: .infinity)
    }
}
