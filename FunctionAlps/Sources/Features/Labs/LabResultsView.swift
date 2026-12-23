import SwiftUI

/// The member's released lab results, newest first (the Expo `results/index.tsx`). The newest is a card, the
/// earlier ones rows; each opens the full result. Reads `LabResultsService` — the same load the result and the marker sheet use.
struct LabResultsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router

    var body: some View {
        let labs = dependencies.labs
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                header
                content(labs)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .refreshable { await labs.load(force: true) }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await labs.load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            PaperBack(label: String(localized: "tab.profile", defaultValue: "Profile"))
            PaperTitle(String(localized: "labs.title", defaultValue: "Lab results"))
            Text(String(localized: "labs.list.note", defaultValue: "Results are reviewed by your FunctionAlps nutritionist before they are shared with you."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(HomeTheme.day.ink)
    }

    @ViewBuilder
    private func content(_ labs: LabResultsService) -> some View {
        switch labs.state {
        case .loading:
            LabStates.loading
        case .failed(let error):
            LabStates.failed(error) { Task { await labs.load(force: true) } }
        case .empty:
            LabStates.empty
        case .loaded(let results):
            list(results)
        }
    }

    @ViewBuilder
    private func list(_ results: [LabResult]) -> some View {
        if let latest = results.first {
            LatestCard(result: latest) { open(latest) }
        }
        let earlier = Array(results.dropFirst())
        if !earlier.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                FuelHeading(String(localized: "labs.list.earlier", defaultValue: "Earlier"))
                ForEach(earlier) { result in
                    EarlierRow(result: result) { open(result) }
                    PlanRule()
                }
            }
        }
    }

    private func open(_ result: LabResult) { router.push(.labResult(result.releaseId)) }
}

/// How many lines sit in each state, in the release's words; a state with none is not said.
private struct LabCount: Identifiable {
    let status: LabMarkerStatus
    let count: Int
    var id: LabMarkerStatus { status }

    static func of(_ result: LabResult) -> [LabCount] {
        let counts = LabResultsLogic.counts(result.markers)
        let order: [LabMarkerStatus] = [.outOfRange, .watch, .inRange]
        return order.compactMap { status in
            let count = counts[status] ?? 0
            return count > 0 ? LabCount(status: status, count: count) : nil
        }
    }
}

/// The newest result: a card of deep colour with its date, headline and counts.
private struct LatestCard: View {
    let result: LabResult
    let action: () -> Void

    var body: some View {
        let copy = LabResultCopy.forLanguage(result.language)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(LabSampleDate.format(result.sampledAt, language: result.language))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.9))
                Text(result.headline)
                    .font(FATypography.display(25, relativeTo: .title2))
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 22) {
                    ForEach(LabCount.of(result)) { item in
                        number(item.count, word: copy.statusLabel(item.status))
                    }
                }
                .padding(.top, 34)
            }
            .planDeep(.night)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func number(_ count: Int, word: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(count)").font(.system(size: 40, weight: .light)).monospacedDigit()
            Text(word).font(FATypography.sans(15, relativeTo: .callout))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct EarlierRow: View {
    let result: LabResult
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(result.headline).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PlanChevron()
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var detail: String {
        let copy = LabResultCopy.forLanguage(result.language)
        let counts = LabCount.of(result).map { "\($0.count) \(copy.statusLabel($0.status))" }.joined(separator: ", ")
        return [LabSampleDate.format(result.sampledAt, language: result.language), counts].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
