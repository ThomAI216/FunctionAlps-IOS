import SwiftUI

// A page whose sheet slides over its colour: once the sheet is under the clock, the page keeps a strip of clear glass there, so
// its words never run through the time and the battery. The glass takes the page's own colour and melts into it: never a white band
// (owner, 2026-12-23).

/// Said by a page's sheet: its top has gone under the status bar.
struct SheetUnderClock: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// On the cream sheet of a scrolling page.
    func reportsUnderClock() -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(key: SheetUnderClock.self, value: geo.frame(in: .global).minY < 24)
            }
        }
    }

    /// On the page that scrolls it, outside `ignoresSafeArea`.
    func clockVeil(dark: Bool = false) -> some View { modifier(ClockVeil(dark: dark)) }

    /// The same on a page with a ground of its own: the glass takes the page's own dark colour.
    func clockVeil(on page: LivingPage) -> some View { modifier(ClockVeil(dark: page.dark, tone: page.dark ? Color(hex: page.deepTone) : nil)) }

    /// On the coloured top of a scrolling page: pulling the page down makes it grow, so its edge never shows.
    func stretchesOnPull() -> some View {
        visualEffect { content, proxy in
            let pull = max(0, proxy.frame(in: .scrollView).minY)
            let tall = max(1, proxy.size.height)
            return content.scaleEffect((tall + pull) / tall, anchor: .bottom)
        }
    }

    /// On the content of an up-and-down page: exactly as wide as the screen, so a wide row can never let the page slide sideways.
    func steadyWidth() -> some View { containerRelativeFrame(.horizontal, alignment: .top) }
}

private struct ClockVeil: ViewModifier {
    var dark = false
    var tone: Color? = nil
    @State private var under = false

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(SheetUnderClock.self) { value in
                Task { @MainActor in under = value }
            }
            .overlay(alignment: .top) {
                GeometryReader { geo in
                    Rectangle().fill(.ultraThinMaterial)
                        .environment(\.colorScheme, dark ? .dark : .light)
                        .overlay { if let tone { tone.opacity(0.7) } }
                        .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.62), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                        .frame(height: geo.safeAreaInsets.top + 18)
                        .offset(y: -geo.safeAreaInsets.top)
                }
                    .opacity(under ? 1 : 0)
                    .animation(.easeOut(duration: 0.18), value: under)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}
