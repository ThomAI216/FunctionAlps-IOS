import SwiftUI

// The lab results screens' shared pieces (labs workspace v2, WP-7b — after the Expo `components/labs/*`):
// the status badge, the prose block, the marker card and row, the "ask" button, the states.
// Every clinical word on these screens comes from the release, in the release's own language
// (`LabResultCopy`); the only app-language strings are the chrome around a result that does not
// exist yet or could not load.

/// The colour field of a marker's status. The word always says it too.
enum LabLook {
    static func of(_ status: LabMarkerStatus?) -> FuelGround.Look {
        switch status {
        case .outOfRange: .protein
        case .watch: .fat
        case .inRange: .green
        case nil: .night
        }
    }

    /// Where the light circles in the marker's drawing: in the band, just outside it, far from it.
    static func out(_ status: LabMarkerStatus) -> Double {
        switch status {
        case .inRange: 0.54
        case .watch: 0.7
        case .outOfRange: 0.94
        }
    }
}

/// Status is ALWAYS an icon plus a label — never colour alone (rule 10 / WCAG 1.4.1).
struct LabStatusBadge: View {
    let status: LabMarkerStatus
    let copy: LabResultCopy
    var large = false
    /// White on a colour field.
    var onDeep = false

    private var symbol: String {
        switch status {
        case .inRange: "checkmark.circle"
        case .watch: "eye"
        case .outOfRange: "exclamationmark.triangle"
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: large ? 15 : 12, weight: .semibold))
            Text(copy.statusLabel(status)).font(FATypography.sans(large ? 17 : 13, .medium, relativeTo: large ? .body : .caption))
        }
        .foregroundStyle(onDeep ? Color.white : HomeTheme.day.muted)
        .accessibilityElement(children: .combine)
    }
}

/// A heading and a paragraph, verbatim from the release. Renders nothing when the release left it blank.
struct LabBlock: View {
    let title: String
    let text: String?

    var body: some View {
        if let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                FuelHeading(title)
                Text(text).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A flagged line: a card on its status colour with the value as the lab printed it.
struct LabMarkerCard: View {
    let marker: LabMarker
    let copy: LabResultCopy
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(marker.label).font(FATypography.sans(17, .medium, relativeTo: .body))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PlanChevron(onDeep: true)
                }
                FuelNumber(value: marker.value, unit: marker.unit, size: 46)
                LabStatusBadge(status: marker.status, copy: copy, onDeep: true)
            }
            .planDeep(LabLook.of(marker.status))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// One released marker line. The whole row opens its explanation (≥ 56 pt tall touch target).
struct LabMarkerRow: View {
    let marker: LabMarker
    let copy: LabResultCopy
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(marker.label).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(marker.unit.map { "\(marker.value) \($0)" } ?? marker.value)
                        .font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LabStatusBadge(status: marker.status, copy: copy)
                PlanChevron()
            }
            .padding(.vertical, 12)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// "Ask your nutritionist a question" — opens the in-app thread (the release language names the button).
struct LabAskButton: View {
    let copy: LabResultCopy
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.push(.messages) } label: {
            Text(copy.ask).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                .foregroundStyle(HomeTheme.day.green)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The frame's small print under a result (the release's validated line, the disclaimer).
struct LabFootnote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(FATypography.sans(13, relativeTo: .caption))
            .foregroundStyle(HomeTheme.day.muted)
            .multilineTextAlignment(.center)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
    }
}

// MARK: - States (app language — no release exists to borrow words from)

/// Main-actor like the views that use it: the retry closure is UI state and never crosses an isolation
/// boundary (Swift 6 refused to send a non-Sendable closure out of a nonisolated helper).
@MainActor
enum LabStates {
    static var loading: some View {
        FALoadingState(message: String(localized: "labs.loading", defaultValue: "Loading your results…"))
    }

    static func failed(_ error: AppError, retry: @escaping () -> Void) -> some View {
        FAErrorState(title: String(localized: "labs.error.title", defaultValue: "Your results could not be loaded"), message: error.userMessage, retry: retry)
    }

    /// Nothing approved yet — the honest state, never a sample.
    static var empty: some View {
        FAEmptyState(
            title: String(localized: "labs.empty.title", defaultValue: "No released results yet"),
            message: String(localized: "labs.empty.message", defaultValue: "Your results appear here once your nutritionist has reviewed and approved them."),
            systemImage: "testtube.2"
        )
    }

    /// A release id that is not (or no longer) in the member's results — a stale link, or a revocation.
    static var missing: some View {
        FAEmptyState(
            title: String(localized: "labs.missing.title", defaultValue: "This result isn't available"),
            message: String(localized: "labs.missing.message", defaultValue: "It may have been withdrawn by your nutritionist. Pull down to refresh, or go back to your results."),
            systemImage: "testtube.2"
        )
    }
}
