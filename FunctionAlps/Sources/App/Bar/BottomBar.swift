import SwiftUI
import UIKit

/// The way around the app (owner, 2026-12-23): Orbi in the middle, two signs on each side, no pill around them. The page fades out under
/// them over a short stretch. While a page is being read they stay small and close to Orbi; at its end they grow and say their names.
struct BottomBar: View {
    @Binding var selection: AppRouter.Tab
    /// The member is at the end of the page.
    let atEnd: Bool
    /// A small count on a tab (the Library: items the practice sent, not yet opened). 0 or absent = nothing.
    var badges: [AppRouter.Tab: Int] = [:]
    /// Tabs the Foundation Track keeps locked for now: a small lock on the sign (the tab still opens, on its lock).
    var locked: Set<AppRouter.Tab> = []
    /// Over Home's evening look: charcoal, light signs.
    var dark = false
    let onOrbi: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Who cannot aim at small signs, or does not scroll with a finger, always has the large ones.
    private var large: Bool { atEnd || voiceOver || typeSize.isAccessibilitySize }
    private var ink: Color { dark ? Color(hex: 0xF6F4EE) : HomeTheme.day.ink }

    private struct Item: Identifiable {
        let tab: AppRouter.Tab
        let label: String
        let sign: BarSign
        /// Steps from Orbi, left negative.
        let place: CGFloat
        var id: AppRouter.Tab { tab }
    }

    private var items: [Item] {
        [
            Item(tab: .home, label: String(localized: "tab.home", defaultValue: "Home"), sign: .day, place: -2),
            Item(tab: .trends, label: String(localized: "tab.trends", defaultValue: "Trends"), sign: .lines, place: -1),
            Item(tab: .food, label: String(localized: "tab.food", defaultValue: "Food"), sign: .scattered, place: 1),
            Item(tab: .library, label: String(localized: "tab.library", defaultValue: "Library"), sign: .orb, place: 2),
        ]
    }

    var body: some View {
        GeometryReader { geo in
            let far = min(large ? 148 : 96, geo.size.width / 2 - 38)
            let near: CGFloat = large ? 80 : 50
            ZStack {
                // A tap between two signs is not for the page under the fade.
                Color.clear.contentShape(Rectangle()).onTapGesture {}
                    .frame(height: large ? 92 : 54)
                    .accessibilityHidden(true)
                ForEach(items) { item in
                    button(item).offset(x: abs(item.place) == 1 ? item.place * near : (item.place < 0 ? -far : far))
                }
                orbi
            }
            .frame(width: geo.size.width)
            .position(x: geo.size.width / 2, y: geo.size.height - (large ? 66 : 44))
        }
        .frame(height: large ? 148 : 98)
        .background { fade }
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.12), value: large)
    }

    /// The page ends softly but soon: gone within thirty points.
    private var fade: some View {
        // The page's own ground, as large as the screen and cut to the bar: the page fades into itself, never into white
        // (owner, 2026-12-23).
        ground
            .frame(height: UIScreen.main.bounds.height)
            .frame(height: large ? 148 : 98, alignment: .bottom)
            .clipped()
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 30)
                    Color.black
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var ground: some View {
        if dark {
            Color(hex: 0x181B1F)
        } else {
            switch selection {
            case .trends: TrendsGround()
            case .home: HomeTheme.day.sheetBottom
            default: FloatGround()
            }
        }
    }

    private var orbi: some View {
        Button(action: onOrbi) {
            FAOrbMark(size: 86, tone: dark ? .white : .brand)
                .scaleEffect(large ? 1 : 46 / 86)
                .frame(width: large ? 86 : 48, height: large ? 86 : 48)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }

    private func button(_ item: Item) -> some View {
        let chosen = selection == item.tab
        return Button {
            guard !chosen else { return }
            selection = item.tab
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(spacing: 5) {
                BarSignView(sign: item.sign, ink: ink, moves: true)
                    .frame(width: 31, height: 31)
                    .scaleEffect(large ? 1 : 21 / 31)
                    .overlay(alignment: .topTrailing) { mark(item.tab) }
                if large {
                    Text(item.label)
                        .font(FATypography.sans(12, chosen ? .semibold : .medium, relativeTo: .caption))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(ink)
            .opacity(chosen ? 1 : 0.62)
            .frame(width: large ? 66 : 46, height: large ? 72 : 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label(item))
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }

    private func label(_ item: Item) -> String {
        if locked.contains(item.tab) { return String(localized: "tab.locked", defaultValue: "\(item.label), locked") }
        guard let count = badges[item.tab], count > 0 else { return item.label }
        return item.label + ", " + String(localized: "tab.badge", defaultValue: "\(count) new")
    }

    @ViewBuilder
    private func mark(_ tab: AppRouter.Tab) -> some View {
        if locked.contains(tab) {
            Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                .frame(width: 16, height: 16).background(FAColor.charcoal, in: Circle())
                .offset(x: 7, y: -5)
        } else if let count = badges[tab], count > 0 {
            Text(verbatim: "\(count)")
                .font(FATypography.sans(10, .bold, relativeTo: .caption2)).foregroundStyle(.white)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                .background(FAColor.forestSoft, in: Capsule())
                .offset(x: 7, y: -5)
        }
    }
}
