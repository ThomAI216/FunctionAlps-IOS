import SwiftUI

struct FAButton: View {
    enum Style { case primary, secondary, tertiary, destructive }

    let title: String
    var style: Style = .primary
    var isLoading = false
    var isEnabled = true
    let action: () -> Void
    @Environment(\.groundInk) private var ground

    /// What the member sees, and what a finger gets.
    static let visualHeight: CGFloat = 34
    static let hitHeight: CGFloat = 44

    var body: some View {
        button
            .disabled(!isEnabled || isLoading)
            .opacity(isEnabled ? 1 : 0.5)
            .accessibilityLabel(title)
            .accessibilityAddTraits(isLoading ? .updatesFrequently : [])
    }

    @ViewBuilder
    private var button: some View {
        if style == .primary {
            Button(action: action) { words }
                .buttonStyle(LivingButtonStyle(white: ground.onDark, tone: ButtonTone.on(ground.page), height: Self.visualHeight, hitHeight: Self.hitHeight))
        } else {
            quiet
        }
    }

    private var words: some View {
        HStack(spacing: FASpacing.sm) {
            if isLoading {
                ProgressView().tint(foreground)
            }
            Text(title)
                .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
        }
    }

    private var quiet: some View {
        Button(action: action) {
            words
            // Owner, 2026-11-12: smaller buttons. The drawn button is 34 pt tall; the tappable area stays 44 pt (HIG).
            .frame(maxWidth: .infinity, minHeight: Self.visualHeight)
            .foregroundStyle(foreground)
            .background(background, in: Capsule())
            .overlay {
                if style == .secondary {
                    Capsule().strokeBorder(ground.ink.opacity(0.55), lineWidth: 1.25)
                }
            }
            .frame(minHeight: Self.hitHeight)
            .contentShape(Rectangle())
        }
    }

    private var foreground: Color {
        switch style {
        case .primary: ground.onDark ? HomeTheme.day.ink : Color.white
        case .secondary, .tertiary: ground.ink
        case .destructive: FAColor.danger
        }
    }

    private var background: Color {
        switch style {
        case .primary, .secondary, .tertiary: .clear
        case .destructive: FAColor.danger.opacity(0.08)
        }
    }
}
