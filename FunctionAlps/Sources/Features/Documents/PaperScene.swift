import SwiftUI

/// The documents, report and lab pages' frame: a colour field with back, the page's words and its one drawing, then the cream
/// sheet sliding over it. Like `FuelScene`, but the drawing lies behind the words and the words may sit at the foot.
struct PaperScene<Art: View, Words: View, Sheet: View>: View {
    var backLabel: String? = nil
    let look: FuelGround.Look
    var minHeight: CGFloat = 300
    /// True: the words stand at the foot of the colour, under the drawing.
    var wordsAtFoot = false
    /// True: the page is left with a cross at the top right instead of the chevron.
    var closes = false
    @ViewBuilder let art: Art
    @ViewBuilder let words: Words
    @ViewBuilder let sheet: Sheet

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                top
                paper
            }
            .steadyWidth()
        }
        .ignoresSafeArea(edges: .top)
        .clockVeil()
        // The sheet's cream goes on under a short page.
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 8) {
            if closes { PaperClose() } else { PaperBack(label: backLabel) }
            if wordsAtFoot { Spacer(minLength: 80) }
            words
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .padding(.bottom, 54)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .background { ground.stretchesOnPull() }
    }

    private var ground: some View {
        ZStack {
            FuelGround(look)
            art.allowsHitTesting(false)
        }
    }

    private var paper: some View {
        VStack(alignment: .leading, spacing: 28) {
            sheet
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .padding(.bottom, FASpacing.navBarClearance)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)) }
        .reportsUnderClock()
        .padding(.top, -30)
    }
}

/// Back, with the name of the page behind. Takes the colour of whatever it stands on.
struct PaperBack: View {
    var label: String? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                if let label { Text(label).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1) }
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
    }
}

/// The cross that leaves a page.
struct PaperClose: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
    }
}

/// The page's serif title.
struct PaperTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.display(36, relativeTo: .largeTitle))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
