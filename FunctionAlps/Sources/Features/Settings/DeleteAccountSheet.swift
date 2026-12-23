import SwiftUI

/// GDPR / revFADP account deletion: type DELETE → the `delete-account` edge function (audit row,
/// photos wiped, auth user gone, everything cascades) → signed out locally.
struct DeleteAccountSheet: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var confirmText = ""
    @State private var busy = false
    @State private var errorMessage: String?

    private var matched: Bool { confirmText.trimmingCharacters(in: .whitespaces).uppercased() == "DELETE" }
    private let erased = [
        String(localized: "delete.erased.profile", defaultValue: "Your profile & goals"),
        String(localized: "delete.erased.meals", defaultValue: "All logged meals, photos & scores"),
        String(localized: "delete.erased.checkins", defaultValue: "Daily and gut check-ins"),
        String(localized: "delete.erased.reports", defaultValue: "AI reports & insights"),
        String(localized: "delete.erased.consents", defaultValue: "Consents & preferences"),
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                heading
                erasedList
                Text(String(localized: "delete.exportFirst", defaultValue: "Want a copy first? Export your data from Privacy & data before deleting."))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 18)
                confirmation
                if let errorMessage { failure(errorMessage) }
                actions
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 34)
        }
        .fuelSheet()
        .foregroundStyle(HomeTheme.day.ink)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(busy)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "delete.title", defaultValue: "Delete your account")).font(FATypography.display(36, relativeTo: .largeTitle))
                .accessibilityAddTraits(.isHeader)
            Text(String(localized: "delete.intro", defaultValue: "This permanently erases everything below from FunctionAlps servers. It cannot be undone."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 36)
        .padding(.bottom, 14)
    }

    private var erasedList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(erased, id: \.self) { line in
                Text(line).font(FATypography.sans(16, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                PlanRule()
            }
        }
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 10) {
            (Text(String(localized: "delete.type", defaultValue: "Type ")) + Text("DELETE").font(FATypography.sans(16, .bold, relativeTo: .body)).foregroundColor(QuietColor.red) + Text(String(localized: "delete.toConfirm", defaultValue: " to confirm")))
                .font(FATypography.sans(16, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
            TextField("DELETE", text: $confirmText)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .disabled(busy)
                .font(FATypography.sans(17, .semibold, relativeTo: .body))
                .padding(.horizontal, 20).padding(.vertical, 14)
                .frame(minHeight: 56)
                .background(Color.white.opacity(0.85), in: Capsule())
                .overlay { Capsule().strokeBorder(matched ? QuietColor.red : HomeTheme.day.green.opacity(0.16), lineWidth: 1) }
        }
        .padding(.top, 24)
    }

    private func failure(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 15)).accessibilityHidden(true)
            Text(message).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(QuietColor.red)
        .padding(.top, 14)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button { Task { await deleteNow() } } label: {
                Group {
                    if busy { ProgressView().tint(.white) } else {
                        Text(String(localized: "delete.cta", defaultValue: "Delete permanently")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                    }
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(QuietColor.red.opacity(matched ? 1 : 0.55), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!matched || busy)

            Button { dismiss() } label: {
                Text(String(localized: "common.cancel", defaultValue: "Cancel")).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.green)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(busy)
        }
        .padding(.top, 18)
    }

    private func deleteNow() async {
        guard matched, !busy else { return }
        busy = true
        errorMessage = nil
        do {
            try await dependencies.account.deleteAccount()
            // The auth user is already destroyed server-side; clear the local session (401 is fine).
            await dependencies.auth.signOut()
        } catch let error as AppError {
            errorMessage = error.userMessage
        } catch {
            errorMessage = String(localized: "delete.failed", defaultValue: "Deletion did not complete. Please try again.")
        }
        busy = false
    }
}
