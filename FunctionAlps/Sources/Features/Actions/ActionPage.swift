import SwiftUI

/// An action's own page: back and its head on its signal's colour, then the cream sheet sliding over it.
struct ActionPage<Head: View, Sheet: View>: View {
    let theme: CoverTheme
    var backLabel: String? = nil
    @ViewBuilder let head: Head
    @ViewBuilder let sheet: Sheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    top
                    paper
                }
                .steadyWidth()
            }
            .ignoresSafeArea(edges: .top)
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "showcase.steps", on: .cardMiddle) }
            .task { await Showcase.scroll(proxy, to: "showcase.end", on: .cardBottom, anchor: UnitPoint(x: 0.5, y: 0.88)) }
            .task { await Showcase.scroll(proxy, to: "showcase.end", on: .focusAction, anchor: UnitPoint(x: 0.5, y: 0.88)) }
            #endif
        }
        .clockVeil()
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 10) {
            LibraryBackButton(label: backLabel) { dismiss() }
            head
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56).padding(.bottom, 64)
        .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
        .background { CoverGround(theme: theme, lamp: UnitPoint(x: 0.8, y: 0.14)).stretchesOnPull() }
    }

    private var paper: some View {
        VStack(alignment: .leading, spacing: 0) {
            sheet
            #if DEBUG
            Color.clear.frame(height: 0).id("showcase.end")
            #endif
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, FASpacing.navBarClearance)
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .topLeading)
        .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)) }
        .reportsUnderClock()
        .padding(.top, -30)
    }
}

/// A serif heading on the cream sheet.
struct ActionSectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.display(27, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
