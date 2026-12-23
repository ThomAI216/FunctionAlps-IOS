import SwiftUI

/// One released marker line, opened (the Expo `biomarkers/[markerId].tsx`, mockup 06-member-marker):
/// the value as the lab printed it, its status (icon + label), why it matters, the explanation, what
/// the plan does about it, and the same marker in earlier released results.
///
/// Not rendered on purpose: a range band. The member contract carries no ranges, and drawing one
/// here would mean computing a clinical position on the phone — the release says it in words, and
/// the drawing (`FineArtKind.standing`) shows that word only: in the band, just outside, far from it.
struct LabMarkerView: View {
    let releaseId: String
    let markerId: String
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let labs = dependencies.labs
        let result = labs.result(releaseId)
        let marker = result?.markers.first { $0.id == markerId }
        PaperScene(backLabel: String(localized: "labs.title", defaultValue: "Lab results"), look: LabLook.of(marker?.status), minHeight: 280) {
            if let marker {
                FineArt(.standing(LabLook.out(marker.status))).frame(width: 230, height: 230)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .offset(x: 56, y: -34)
            }
        } words: {
            if let result, let marker {
                headline(result, marker)
            } else {
                PaperTitle(String(localized: "labs.title", defaultValue: "Lab results"))
            }
        } sheet: {
            switch labs.state {
            case .loading:
                LabStates.loading
            case .failed(let error):
                LabStates.failed(error) { Task { await labs.load(force: true) } }
            case .empty, .loaded:
                if let result, let marker {
                    content(result, marker, history: LabResultsLogic.earlierValues(in: labs.results, releaseId: releaseId, label: marker.label))
                } else {
                    LabStates.missing
                }
            }
        }
        .refreshable { await labs.load(force: true) }
        .task { await labs.load() }
    }

    private func headline(_ result: LabResult, _ marker: LabMarker) -> some View {
        let t = LabResultCopy.forLanguage(result.language)
        return VStack(alignment: .leading, spacing: 8) {
            PaperTitle(marker.label)
            Text(LabSampleDate.format(result.sampledAt, language: result.language))
                .font(FATypography.sans(15, relativeTo: .callout))
            FuelNumber(value: marker.value, unit: marker.unit, size: 84)
            LabStatusBadge(status: marker.status, copy: t, large: true, onDeep: true)
        }
    }

    @ViewBuilder
    private func content(_ result: LabResult, _ marker: LabMarker, history: [LabEarlierValue]) -> some View {
        let t = LabResultCopy.forLanguage(result.language)
        LabBlock(title: t.why, text: marker.whyItMatters)
        LabBlock(title: t.explanation, text: marker.explanation)
        LabBlock(title: t.plan, text: marker.inYourPlan)
        if !history.isEmpty { earlierSection(history, language: result.language, copy: t) }
        VStack(spacing: 0) {
            LabAskButton(copy: t)
            LabFootnote(text: "\(t.validated). \(t.disclaimer)")
        }
    }

    private func earlierSection(_ history: [LabEarlierValue], language: LabResultLanguage, copy t: LabResultCopy) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(t.earlier)
            ForEach(Array(history.enumerated()), id: \.offset) { index, earlier in
                if index > 0 { PlanRule() }
                earlierRow(earlier, language: language, copy: t)
            }
        }
    }

    private func earlierRow(_ earlier: LabEarlierValue, language: LabResultLanguage, copy t: LabResultCopy) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(LabSampleDate.format(earlier.sampledAt, language: language))
                    .font(FATypography.sans(16, relativeTo: .body))
                LabStatusBadge(status: earlier.status, copy: t)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(earlier.unit.map { "\(earlier.value) \($0)" } ?? earlier.value)
                .font(FATypography.sans(16, .semibold, relativeTo: .body))
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}
