import SwiftUI

/// "Your situation & evolution" (Thomas, 2026-11-12: "our proof of work"): where the client started, then ONE line per
/// complaint — a status (Managed / Being taken care of / Not yet managed), the practice's one-line summary and a small
/// curve from the check-in days the app already holds. A line opens to what changed and what helped (validated and
/// shared by a clinician, never automatic). Words are the practice's (rule 6); the curve is only drawn for a signal the
/// daily check-in actually holds.
struct ClientSituationView: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        ClientPlanScaffold(title: String(localized: "clientplan.situation", defaultValue: "Your situation & evolution")) { raw in
            FuelScene(title: String(localized: "clientplan.situation", defaultValue: "Your situation & evolution"), look: .protein) {
                EmptyView()
            } sheet: {
                sections(raw)
            }
        }
    }

    @ViewBuilder
    private func sections(_ raw: ClientCarePlanRaw) -> some View {
        let started = raw.situation.filter { !($0.situationText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
        if started.isEmpty && raw.complaints.isEmpty {
            FAEmptyState(title: String(localized: "clientplan.situation.empty", defaultValue: "Nothing shared here yet"),
                         message: String(localized: "clientplan.situation.emptyHint", defaultValue: "Your practitioner will share where you started and how it is changing."))
        } else {
            if !started.isEmpty { startedSection(started) }
            if !raw.complaints.isEmpty { complaintsSection(raw) }
        }
    }

    private func startedSection(_ rows: [ClientSituation]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            FuelHeading(String(localized: "clientplan.situation.started", defaultValue: "Where you started"))
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                startedRow(row, titled: rows.count > 1)
            }
        }
    }

    private func startedRow(_ row: ClientSituation, titled: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if titled, let title = row.title, !title.isEmpty {
                Text(title).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
            }
            Text(row.situationText ?? "").font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let start = row.startDate {
                Text(String(localized: "clientplan.situation.since", defaultValue: "Since \(ClientPlanFormat.monthYear(start))"))
                    .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
            }
        }
    }

    private func complaintsSection(_ raw: ClientCarePlanRaw) -> some View {
        let history = dependencies.clientPlan.history
        return VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "clientplan.situation.complaints", defaultValue: "Your complaints and symptoms")).padding(.bottom, 8)
            ForEach(raw.complaints) { complaint in
                ComplaintRow(
                    complaint: complaint,
                    evolution: ClientCarePlanLogic.evolution(for: complaint, in: raw),
                    curve: ClientCarePlanLogic.series(signalKey: complaint.signalKey, label: complaint.complaintLabel, history: history))
                if complaint.id != raw.complaints.last?.id { PlanRule() }
            }
        }
    }
}

/// One complaint: collapsed = name, status, one-line summary and the mini curve; open = what changed and what helped.
private struct ComplaintRow: View {
    let complaint: ClientComplaint
    let evolution: [ClientEvolution]
    let curve: [Double]
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let status = ClientCarePlanLogic.ComplaintStatus(complaint.status)
        let summary = complaint.clientSummary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { open.toggle() } } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ClientCarePlanLogic.name(complaint)).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                                .foregroundStyle(HomeTheme.day.ink).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            CPStatusPill(status: status)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        PlanChevron(symbol: open ? "chevron.up" : "chevron.down").padding(.top, 4)
                    }
                    if !summary.isEmpty {
                        Text(summary).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                            .lineLimit(open ? nil : 2).multilineTextAlignment(.leading)
                    }
                    if !curve.isEmpty { MiniCurve(values: curve, width: nil, height: 44) }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? String(localized: "clientplan.collapse", defaultValue: "Collapse")
                                    : String(localized: "clientplan.expand", defaultValue: "Expand"))
            if open {
                if evolution.isEmpty {
                    Text(String(localized: "clientplan.situation.noEvolution", defaultValue: "Nothing more to show here yet."))
                        .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                } else {
                    ForEach(evolution) { EvolutionBlock(entry: $0) }
                }
            }
        }
        .padding(.vertical, 16)
    }
}

/// What changed (direction, before → after, the practice's sentence) and what helped (the cause), for one validated link.
private struct EvolutionBlock: View {
    let entry: ClientEvolution

    var body: some View {
        let text = entry.clientText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cause = entry.causeLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(String(localized: "careplan.direction.improved", defaultValue: "Improved")).font(FATypography.sans(12, .semibold, relativeTo: .caption))
                    .foregroundStyle(FAColor.forestDark)
                if let change = ClientCarePlanLogic.beforeAfter(entry) {
                    Text(change).font(FATypography.caption).foregroundStyle(FAColor.inkSecondary)
                }
            }
            if !text.isEmpty {
                Text(text).font(FATypography.sans(14, relativeTo: .body)).foregroundStyle(FAColor.ink).fixedSize(horizontal: false, vertical: true)
            }
            if !cause.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    CPLabel(String(localized: "clientplan.situation.whatHelped", defaultValue: "What helped"))
                    Text("\(ClientCarePlanLogic.causeKindLabel(entry.causeKind)) · \(cause)")
                        .font(FATypography.sans(13, .medium, relativeTo: .footnote)).foregroundStyle(FAColor.ink)
                }
            }
        }
        .fuelPane(radius: 22, padding: 16)
        .accessibilityElement(children: .combine)
    }
}
