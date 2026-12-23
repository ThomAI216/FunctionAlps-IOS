import SwiftUI

/// One released result, rendered verbatim from the release (the Expo `results/[releaseId].tsx` and
/// mockup 05-member-results): headline, the three short blocks, the phase card when the plan moved,
/// the marker lines — flagged first, in-range folded — and the next steps. Nothing is rephrased,
/// computed or coloured from a number here; the release says it in words, in its own language.
/// No range drawing: the member contract carries no ranges.
struct LabResultView: View {
    let releaseId: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    /// nil = not touched yet: open when there is nothing flagged, folded when there is.
    @State private var inRangeOpen: Bool?

    var body: some View {
        let labs = dependencies.labs
        let result = labs.result(releaseId)
        PaperScene(backLabel: String(localized: "labs.title", defaultValue: "Lab results"), look: .night, minHeight: 260) {
            EmptyView()
        } words: {
            if let result {
                headline(result)
            } else {
                PaperTitle(String(localized: "labs.title", defaultValue: "Lab results"))
            }
        } sheet: {
            switch labs.state {
            case .loading:
                LabStates.loading
            case .failed(let error):
                LabStates.failed(error) { Task { await labs.load(force: true) } }
            case .empty:
                LabStates.missing
            case .loaded:
                if let result {
                    content(result)
                } else {
                    LabStates.missing
                }
            }
        }
        .refreshable { await labs.load(force: true) }
        .task { await labs.load() }
    }

    private func headline(_ result: LabResult) -> some View {
        let t = LabResultCopy.forLanguage(result.language)
        return VStack(alignment: .leading, spacing: 6) {
            Text(LabSampleDate.format(result.sampledAt, language: result.language))
                .font(FATypography.sans(15, relativeTo: .callout))
            Text(result.headline)
                .font(FATypography.display(32, relativeTo: .title)).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(t.validated).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func content(_ result: LabResult) -> some View {
        let t = LabResultCopy.forLanguage(result.language)
        LabBlock(title: t.saw, text: result.whatWeSaw)
        LabBlock(title: t.means, text: result.whatItMeans)
        LabBlock(title: t.next, text: result.whatWeDoNext)
        if let phase = result.phaseUpdate { phaseSection(phase, copy: t) }
        lines(result, copy: t)
        if !result.nextSteps.isEmpty { steps(result.nextSteps, copy: t) }
        VStack(spacing: 0) {
            LabAskButton(copy: t)
            LabFootnote(text: t.disclaimer)
        }
    }

    private func phaseSection(_ phase: LabResult.PhaseUpdate, copy t: LabResultCopy) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FuelHeading(t.phase)
            Text(phase.title).font(FATypography.sans(16, .semibold, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
            Text(phase.summary).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The lines: flagged first, each on its status colour; the calm ones behind one fold.
    private func lines(_ result: LabResult, copy t: LabResultCopy) -> some View {
        let split = LabResultsLogic.split(result.markers)
        let open = inRangeOpen ?? split.flagged.isEmpty
        return VStack(alignment: .leading, spacing: 12) {
            FuelHeading(t.lines)
            ForEach(split.flagged) { marker in
                LabMarkerCard(marker: marker, copy: t) { openMarker(result, marker) }
            }
            if !split.inRange.isEmpty { inRange(result, markers: split.inRange, open: open, copy: t) }
        }
    }

    private func inRange(_ result: LabResult, markers: [LabMarker], open: Bool, copy t: LabResultCopy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { inRangeOpen = !open } label: {
                HStack {
                    Text(t.inRange(markers.count)).font(FATypography.display(21, relativeTo: .title3))
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(HomeTheme.day.ink)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(open ? String(localized: "labs.a11y.expanded", defaultValue: "Expanded") : String(localized: "labs.a11y.collapsed", defaultValue: "Collapsed"))
            if open {
                ForEach(markers) { marker in
                    LabMarkerRow(marker: marker, copy: t) { openMarker(result, marker) }
                    PlanRule()
                }
            }
        }
    }

    private func steps(_ steps: [LabResult.NextStep], copy t: LabResultCopy) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(t.steps)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                if index > 0 { PlanRule() }
                Text(step.statement).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
        }
    }

    private func openMarker(_ result: LabResult, _ marker: LabMarker) {
        router.push(.labMarker(releaseId: result.releaseId, markerId: marker.id))
    }
}
