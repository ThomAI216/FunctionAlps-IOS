import SwiftUI
import UIKit

/// The way around the app (owner, 2026-12-24): Orbi in the middle, two signs on each side, large, their names always written under them.
/// White wherever the page has a ground of its own; the page being read is full white, the others are faded. There is nothing behind the
/// bar: the ground itself deepens towards the foot of the screen and the page fades out before it gets here (`LivingFoot`). Only the
/// pages on cream keep dark signs, and there the bar lays the same cream under itself.
struct BottomBar: View {
    @Binding var selection: AppRouter.Tab
    /// A small count on a tab (the Library: items the practice sent, not yet opened). 0 or absent = nothing.
    var badges: [AppRouter.Tab: Int] = [:]
    /// Tabs the Foundation Track keeps locked for now: a small lock on the sign (the tab still opens, on its lock).
    var locked: Set<AppRouter.Tab> = []
    /// What the page stands on.
    var ground: PageGround = .cream
    /// The sign of the page one is already on: back to its beginning (owner, 2026-12-24).
    var onAgain: () -> Void = {}
    let onOrbi: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Item: Identifiable {
        let tab: AppRouter.Tab
        let label: String
        let sign: BarSign
        let place: BarLayout.Place
        var id: AppRouter.Tab { tab }
    }

    private var items: [Item] {
        [
            Item(tab: .home, label: String(localized: "tab.home", defaultValue: "Home"), sign: .day, place: .farLeft),
            Item(tab: .trends, label: String(localized: "tab.trends", defaultValue: "Trends"), sign: .lines, place: .left),
            Item(tab: .food, label: String(localized: "tab.food", defaultValue: "Food"), sign: .scattered, place: .right),
            Item(tab: .library, label: String(localized: "tab.library", defaultValue: "Library"), sign: .orb, place: .farRight),
        ]
    }

    var body: some View {
        let inset: CGFloat = LivingFoot.inset
        GeometryReader { geo in
            let layout = BarLayout(width: geo.size.width)
            ZStack {
                ForEach(items) { item in
                    button(item, wide: layout.wide(item.place)).offset(x: layout.x(item.place))
                }
                orbi
            }
            .frame(width: geo.size.width)
            .position(x: geo.size.width / 2, y: geo.size.height - inset - LivingFoot.middle)
        }
        .frame(height: inset + LivingFoot.middle + BarLayout.orbi / 2)
        // A tap between two signs is not for what has faded out under them.
        .background { Color.clear.contentShape(Rectangle()).onTapGesture {}.accessibilityHidden(true) }
        .background(alignment: .bottom) { underlay(inset) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: selection)
    }

    /// Nothing on a page with a ground of its own. On the others the page's cream, as large as the screen and cut to the bar.
    @ViewBuilder
    private func underlay(_ inset: CGFloat) -> some View {
        switch ground {
        case .page: EmptyView()
        case .night: sunk(Color(hex: 0x181B1F), inset)
        case .cream: sunk(FloatGround(), inset)
        case .deep(let colour): sunk(Color(hex: colour), inset)
        }
    }

    private func sunk(_ cream: some View, _ inset: CGFloat) -> some View {
        cream
            .frame(height: UIScreen.main.bounds.height)
            .frame(height: inset + LivingFoot.creamWhole, alignment: .bottom)
            .clipped()
            .mask { LivingFootMask(tall: LivingFoot.creamWhole - LivingFoot.gone) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var orbi: some View {
        Button(action: onOrbi) {
            FAOrbMark(size: BarLayout.orbi, tone: ground.whiteSigns ? .white : .brand)
                .frame(width: BarLayout.orbi, height: BarLayout.orbi)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }

    private func button(_ item: Item, wide: CGFloat) -> some View {
        let chosen = selection == item.tab
        return Button {
            if chosen { onAgain() } else { selection = item.tab }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            VStack(spacing: 4) {
                BarSignView(sign: item.sign, ink: ground.ink, moves: true)
                    .frame(width: BarLayout.sign, height: BarLayout.sign)
                    .overlay(alignment: .topTrailing) { mark(item.tab) }
                Text(item.label)
                    .font(FATypography.sans(13, chosen ? .semibold : .medium, relativeTo: .caption))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.horizontal, 2)
            }
            .foregroundStyle(ground.ink)
            .opacity(chosen ? 1 : BarLayout.faded)
            .frame(width: wide, height: BarLayout.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // With large text, a long press shows the name large in the middle of the screen, as the system's own bar does.
        .accessibilityShowsLargeContentViewer { Text(item.label) }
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
