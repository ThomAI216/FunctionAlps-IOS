import SwiftUI

/// Orbi on what they take: the sentences the practice approved, with their sources behind a tap. Nothing is written here: a
/// supplement without a sentence says that the team is looking, and one that could not be read says nothing.
struct SupplementTipsCard: View {
    let supplements: [Supplement]
    /// Off on the page of one supplement, whose title is the name already.
    var named = true
    @Environment(AppDependencies.self) private var dependencies

    /// Without its composition the practice can say nothing yet; asked again once it is there.
    private var ids: [String] { supplements.filter { !$0.isBeingSearched }.map(\.id) }

    var body: some View {
        // The moment of a prescription is its practitioner's: nobody is looking for another one.
        let known = supplements.filter { s in dependencies.supplements.tips[s.id].map { s.isOwn || !$0.isEmpty } ?? false }
        VStack(spacing: 0) {
            if !known.isEmpty { card(known) }
        }
        .task(id: ids) { await dependencies.supplements.loadTips(ids) }
    }

    private func card(_ known: [Supplement]) -> some View {
        let spoken = known.filter { !tips($0).isEmpty }, waiting = known.filter { tips($0).isEmpty }
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                FAOrbMark(size: 40).accessibilityHidden(true)
                FuelHeading(String(localized: "supp.tips.title", defaultValue: "Good to know"))
            }
            ForEach(spoken) { s in
                VStack(alignment: .leading, spacing: 10) {
                    if named { name(s.name) }
                    ForEach(Array(SupplementWords.inOrder(tips(s)).enumerated()), id: \.offset) { _, tip in SupplementTipLine(tip: tip) }
                }
            }
            if !waiting.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    if named { name(waiting.map(\.name).joined(separator: ", ")) }
                    KitchenNote(waiting.count == 1 ? SupplementWords.teamIsLooking : SupplementWords.teamIsLookingAtAll)
                }
            }
        }
        .fuelPane(radius: 32, padding: 22)
    }

    private func tips(_ s: Supplement) -> [SupplementTip] { dependencies.supplements.tips[s.id] ?? [] }

    private func name(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SupplementTipLine: View {
    let tip: SupplementTip
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // A word of care is said quietly.
            Text(SupplementWords.tip(tip)).font(FATypography.sans(tip.kind == .caution ? 15 : 17, relativeTo: .body))
                .foregroundStyle(tip.kind == .caution ? HomeTheme.day.ink2 : HomeTheme.day.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if !tip.sources.isEmpty {
                Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text(String(localized: "supp.tips.sources", defaultValue: "Where this comes from")).font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(open ? 180 : 0)).accessibilityHidden(true)
                    }
                    .foregroundStyle(HomeTheme.day.green)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(open ? String(localized: "supp.tips.open", defaultValue: "Open") : String(localized: "supp.tips.closed", defaultValue: "Closed"))
                if open {
                    ForEach(Array(tip.sources.enumerated()), id: \.offset) { _, source in sourceLine(source) }
                }
            }
        }
    }

    @ViewBuilder
    private func sourceLine(_ source: SupplementTip.Source) -> some View {
        if let url = SupplementPageBlocks.web(source.url) {
            Link(destination: url) {
                HStack(spacing: 6) {
                    Text(source.title).font(FATypography.sans(14, relativeTo: .subheadline)).multilineTextAlignment(.leading)
                    Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(HomeTheme.day.ink2)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
        } else {
            Text(source.title).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2).padding(.vertical, 6)
        }
    }
}
