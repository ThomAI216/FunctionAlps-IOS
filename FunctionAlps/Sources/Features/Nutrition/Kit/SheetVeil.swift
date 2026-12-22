import SwiftUI

// A page whose sheet slides over its colour: once the sheet is under the clock, the page keeps a strip of cream there, so its
// words never run through the time and the battery.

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
    func clockVeil() -> some View { modifier(ClockVeil()) }
}

private struct ClockVeil: ViewModifier {
    @State private var under = false

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(SheetUnderClock.self) { value in
                Task { @MainActor in under = value }
            }
            .overlay(alignment: .top) {
                Color.clear.frame(height: 0)
                    .background(HomeTheme.day.sheetTop.opacity(0.96), ignoresSafeAreaEdges: .top)
                    .opacity(under ? 1 : 0)
                    .animation(.easeOut(duration: 0.18), value: under)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}
