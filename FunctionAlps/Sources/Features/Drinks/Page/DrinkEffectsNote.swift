import SwiftUI

/// The short line under the page, and behind its "i" where the figures come from: only about what is drawn.
struct DrinkEffectsNote: View {
    let note: String
    let caffeine: Bool
    let alcohol: Bool
    @State private var about = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text(note).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.92).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { about = true } label: {
                Image(systemName: "info.circle").font(.system(size: 15, weight: .regular))
                    .frame(width: 44, height: 44, alignment: .topTrailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(DrinkEffectWords.title)
        }
        .sheet(isPresented: $about) { sheet.offGround() }
    }

    private var sheet: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                FuelHeading(DrinkEffectWords.title)
                words(DrinkEffectWords.figures)
                if caffeine {
                    words(DrinkEffectWords.caffeineAbout)
                    source(DrinkEffectWords.caffeineSource)
                }
                if alcohol {
                    words(DrinkEffectWords.alcoholAbout + " " + DrinkEffectWords.driving)
                    source(DrinkEffectWords.alcoholSource)
                }
            }
            .padding(24)
            .padding(.top, 8)
            .steadyWidth()
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func words(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func source(_ source: (name: String, url: URL?)) -> some View {
        if let url = source.url {
            Link(destination: url) {
                Text(source.name).font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green).underline()
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .padding(.top, -12)
        }
    }
}
