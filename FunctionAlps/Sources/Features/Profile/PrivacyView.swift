import SwiftUI
import UIKit

/// Privacy & data (the Expo `profile-privacy.tsx`): the Swiss notice, your rights (view · export · consents · DPO),
/// what we collect & why, retention, the legal links, delete.
struct PrivacyView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @State private var showDelete = false
    @State private var exportURL: URL?
    @State private var exporting = false
    /// The AI disclosure stands open from the start.
    @State private var open: Set<String> = ["ai"]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FuelScene(title: String(localized: "settings.privacy", defaultValue: "Privacy & data"), look: .green,
                  backLabel: String(localized: "settings.title", defaultValue: "Settings")) {
            hero
        } sheet: {
            intro
            rights
            collected
            retention
            foot
        }
        .sheet(isPresented: $showDelete) { DeleteAccountSheet() }
        .sheet(item: $exportURL) { url in
            ShareSheet(items: [url])
                .presentationDetents([.medium, .large])
        }
    }

    /// The website's connected orb, large, bleeding off the right edge.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "privacy.banner.title", defaultValue: "Swiss Data Protection (nFADP)"))
                .font(FATypography.sans(16, .semibold, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
            FineArt(.linked)
                .frame(width: 262, height: 262)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, -54)
                .padding(.bottom, -36)
        }
    }

    private var intro: some View {
        paragraph(String(localized: "privacy.banner.body2", defaultValue: "FunctionAlps is based in Switzerland and complies with the Federal Act on Data Protection (nFADP, revised 2023) and GDPR. Your data is stored on EU-compliant servers; meal photos and descriptions are analysed by OpenAI in the United States."))
    }

    private var rights: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "privacy.rights", defaultValue: "Your rights")).padding(.bottom, 4)
            QuietLink(title: String(localized: "privacy.view", defaultValue: "View my data"), sub: String(localized: "privacy.view.sub", defaultValue: "See everything we have stored about you")) { router.profilePath.append(.viewData) }
            QuietLink(title: String(localized: "privacy.export", defaultValue: "Export my data"), sub: exporting ? String(localized: "privacy.export.busy", defaultValue: "Preparing your file…") : String(localized: "privacy.export.sub", defaultValue: "Download a complete copy of your health data as JSON")) { Task { await export() } }
            // GDPR Art. 7(3): withdrawal as easy as giving — the documents promise this row by name.
            QuietLink(title: String(localized: "privacy.consents", defaultValue: "Your consents"), sub: String(localized: "privacy.consents.sub", defaultValue: "Review what you agreed to, and withdraw any of it")) { router.profilePath.append(.consents) }
            QuietLink(title: String(localized: "privacy.dpo", defaultValue: "Contact Data Protection Officer"), sub: "thomas@functionalps.ch") {
                if let url = URL(string: "mailto:thomas@functionalps.ch?subject=Data%20request") { openURL(url) }
            }
        }
    }

    private var collected: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "privacy.collect", defaultValue: "What we collect & why")).padding(.bottom, 4)
            fold("health", String(localized: "privacy.collect.health.title", defaultValue: "Health & nutrition data"), String(localized: "privacy.collect.health.body", defaultValue: "Meals, check-ins and the symptoms you log. Used only to mirror how your body responds to food · observations, never medical advice."))
            fold("ai", String(localized: "privacy.collect.ai.title", defaultValue: "AI analysis"), String(localized: "privacy.collect.ai.body2", defaultValue: "Photos and descriptions of your meals are sent to OpenAI to identify the foods · your name is never attached. Everything else is analysed · de-identified · by Infomaniak's Swiss AI. The AI produces observations, not medical advice or diagnosis. AI is required for the app to work · you can manage your consent below."))
            fold("who", String(localized: "privacy.collect.who.title", defaultValue: "Who sees your data"), String(localized: "privacy.collect.who.body", defaultValue: "Analysis is de-identified · your name is never attached. A wellness reviewer may see anonymised flags; your identity is revealed only with your explicit consent, and every access is logged. Never shared with advertisers or insurers. Ever."))
            fold("storage", String(localized: "privacy.collect.storage.title", defaultValue: "Storage"), String(localized: "privacy.collect.storage.body", defaultValue: "Your data is stored encrypted on Supabase (EU data centre). You can request deletion at any time · all your data is erased within 30 days."))
        }
    }

    private var retention: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "privacy.retention", defaultValue: "Retention")).padding(.bottom, 4)
            QuietRow(title: String(localized: "privacy.retention.logs", defaultValue: "Your logs"), sub: String(localized: "privacy.retention.logs.value", defaultValue: "Kept while your account is active")) { EmptyView() }
            QuietRow(title: String(localized: "privacy.retention.ai", defaultValue: "AI analysis outputs"), sub: String(localized: "privacy.retention.ai.value", defaultValue: "12 months or until you delete")) { EmptyView() }
            QuietRow(title: String(localized: "privacy.retention.after", defaultValue: "After account deletion"), sub: String(localized: "privacy.retention.after.value", defaultValue: "All data erased within 30 days")) { EmptyView() }
        }
    }

    private var foot: some View {
        VStack(alignment: .leading, spacing: 0) {
            legalLink(String(localized: "legal.privacy", defaultValue: "Privacy Policy"), key: "privacy_policy")
            legalLink(String(localized: "legal.terms", defaultValue: "Terms"), key: "terms_of_use")
            legalLink(String(localized: "legal.notice", defaultValue: "Legal Notice"), key: "legal_notice")
            deleteButton
            Text(String(localized: "privacy.footer.address", defaultValue: "FunctionAlps · Crans-Montana, Valais, Switzerland"))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            Text(String(localized: "privacy.footer.compliant", defaultValue: "nFADP compliant · GDPR compliant"))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var deleteButton: some View {
        Button { showDelete = true } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "privacy.delete", defaultValue: "Delete my account")).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(QuietColor.red)
                Text(String(localized: "privacy.delete.sub", defaultValue: "Permanently erase all your data. This cannot be undone.")).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func fold(_ id: String, _ title: String, _ text: String) -> some View {
        let isOpen = open.contains(id)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    if isOpen { open.remove(id) } else { open.insert(id) }
                }
            } label: {
                QuietRow(title: title, rule: false) { PlanChevron(symbol: isOpen ? "chevron.down" : "chevron.right") }
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? String(localized: "quiet.expanded", defaultValue: "Expanded") : String(localized: "quiet.collapsed", defaultValue: "Collapsed"))
            if isOpen { paragraph(text).padding(.bottom, 14) }
            PlanRule()
        }
    }

    private func legalLink(_ title: String, key: String) -> some View {
        QuietLink(title: title) { router.profilePath.append(.legal(key)) }
    }

    /// The whole bundle as one JSON file, handed to the share sheet (Files, Mail, AirDrop…).
    private func export() async {
        guard !exporting, let member = try? await dependencies.members.currentMember() else { return }
        exporting = true
        let data = await dependencies.account.exportBundle(patientId: member.patientId)
        let name = "functionalps-data-\(Date().formatted(.iso8601.year().month().day())).json"
        let url = FileManager.default.temporaryDirectory.appending(path: name)
        try? data.write(to: url, options: .atomic)
        exportURL = url
        exporting = false
    }
}
