import SwiftUI

/// "Privacy & data → Your consents" (the Expo `privacy-consents.tsx`): what the member agreed to and
/// what they can change. NOTHING is optimistic — a control moves only after CM OS confirmed the write,
/// and a failed change changes nothing.
struct ConsentsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var bundle: AccountService.ConsentsBundle?
    @State private var loadError = false
    @State private var saveError = false
    @State private var busyKey: String?
    @State private var expanded: Set<String> = []
    @State private var confirming: ConsentItem?
    @State private var showDelete = false
    /// "Orbi with Claude": its row shows only while the server answers one.
    @State private var orbi: OrbiConsent?
    @State private var showOrbi = false
    @State private var orbiBusy = false
    @State private var orbiProblem: String?
    /// "Photos of your kitchen": the same, asked on the kitchen's photo page.
    @State private var showKitchen = false
    @State private var kitchenBusy = false
    @State private var kitchenProblem: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        QuietPage {
            QuietTop(title: String(localized: "consents.heading", defaultValue: "Your consents"),
                     intro: String(localized: "consents.intro", defaultValue: "What you agreed to, and what you can change. Turning something off takes effect immediately and never affects what was lawful while it was on."))
                .padding(.bottom, 14)

            if let bundle, bundle.preview { banner(String(localized: "consents.preview", defaultValue: "Preview build: this wording is still in legal review, so changes here are not recorded.")) }
            if saveError { banner(String(localized: "consents.saveError", defaultValue: "We couldn’t save that change. Nothing was altered — check your connection and try again.")) }

            if bundle == nil, !loadError {
                ProgressView().tint(HomeTheme.day.green).frame(maxWidth: .infinity).padding(.vertical, 40)
            }
            if loadError { loadFailed }

            if let bundle { list(bundle) }

            Text(String(localized: "consents.footnote", defaultValue: "Every change is recorded with the date and the exact wording in force, so both of us can establish later what was agreed. Questions: thomas@functionalps.ch"))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.center).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity).padding(.top, 28)
        }
        .task { await load() }
        .sheet(isPresented: $showDelete) { DeleteAccountSheet() }
        .sheet(isPresented: $showOrbi) { orbiSheet }
        .sheet(isPresented: $showKitchen) { kitchenSheet }
        .confirmationDialog(
            String(localized: "consents.confirm.title", defaultValue: "Withdraw this consent?"),
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible
        ) {
            Button(String(localized: "consents.confirm.cta", defaultValue: "Withdraw and disable the app"), role: .destructive) {
                if let row = confirming { confirming = nil; Task { await withdraw(row) } }
            }
            Button(String(localized: "common.cancel", defaultValue: "Cancel"), role: .cancel) { confirming = nil }
        } message: {
            Text(String(localized: "consents.confirm.body", defaultValue: "Processing your health data is what FunctionAlps is, so withdrawing switches the app off until you give it again. That is a consequence, not a penalty.\n\nYour data is not deleted by withdrawing. You can consent again and pick up where you left off, or delete your account to erase everything. If you want a copy first, export your data before you do either."))
        }
    }

    private var loadFailed: some View {
        VStack(spacing: 18) {
            Text(String(localized: "consents.loadError", defaultValue: "We couldn’t load your consents. Check your connection and try again."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.center).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            FuelButton(title: String(localized: "action.retry", defaultValue: "Try again")) { Task { await load() } }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 24)
    }

    private func list(_ bundle: AccountService.ConsentsBundle) -> some View {
        let groups = bundle.groups
        return VStack(alignment: .leading, spacing: 0) {
            if groups.core.isEmpty, groups.optional.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "consents.empty.title", defaultValue: "Nothing to manage yet")).font(FATypography.display(25, relativeTo: .title2))
                    Text(String(localized: "consents.empty.body", defaultValue: "These documents are still with our lawyers, so nothing has been recorded against your account. This page will list your consents once they are live."))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(4)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
            }
            if !groups.core.isEmpty { label(String(localized: "consents.core", defaultValue: "Required to use the app")) }
            ForEach(groups.core) { row in consentRow(row) }
            let others = orbi == nil ? groups.optional : groups.optional.filter { $0.consentKey != OrbiConsent.key }
            let kitchen = dependencies.foodLife.photosOn == true ? dependencies.foodLife.photoConsent : nil
            if !others.isEmpty || orbi != nil || kitchen != nil { label(String(localized: "consents.optional", defaultValue: "Optional — change these freely")) }
            ForEach(others) { row in consentRow(row) }
            if let orbi { orbiRow(orbi) }
            if let kitchen { kitchenRow(kitchen) }
            if !bundle.notices.isEmpty { label(String(localized: "consents.notices", defaultValue: "For information — nothing to agree to")) }
            ForEach(bundle.notices) { n in noticeRow(n) }
        }
    }

    @ViewBuilder
    private var orbiSheet: some View {
        if let orbi {
            OrbiConsentView(row: orbi, busy: orbiBusy, problem: orbiProblem, onClose: { showOrbi = false }) { granted in
                Task { await chooseOrbi(orbi, granted: granted) }
            }
            .preferredColorScheme(.light)
        }
    }

    private func orbiRow(_ row: OrbiConsent) -> some View {
        let state = row.accepted ? String(localized: "consents.accepted", defaultValue: "Accepted") : String(localized: "consents.notAccepted", defaultValue: "Not accepted")
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                orbiProblem = nil
                showOrbi = true
            } label: {
                titleBlock(row.title, sub: state + " · " + row.version, open: false)
            }
            .buttonStyle(.plain)
            PlanRule()
        }
    }

    @ViewBuilder
    private var kitchenSheet: some View {
        if let row = dependencies.foodLife.photoConsent {
            KitchenPhotoConsentView(row: row, busy: kitchenBusy, problem: kitchenProblem) { granted in
                // "Not now" without a yes before it changes nothing.
                if granted || row.accepted { Task { await chooseKitchen(granted) } } else { showKitchen = false }
            }
            .presentationDragIndicator(.visible)
        }
    }

    private func kitchenRow(_ row: KitchenPhotoConsent) -> some View {
        let state = row.accepted ? String(localized: "consents.accepted", defaultValue: "Accepted") : String(localized: "consents.notAccepted", defaultValue: "Not accepted")
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                kitchenProblem = nil
                showKitchen = true
            } label: {
                titleBlock(row.title, sub: state + " · " + row.version, open: false)
            }
            .buttonStyle(.plain)
            PlanRule()
        }
    }

    private func chooseKitchen(_ granted: Bool) async {
        kitchenBusy = true
        kitchenProblem = nil
        defer { kitchenBusy = false }
        do {
            try await dependencies.foodLife.choosePhotos(granted, channel: "app_privacy")
            showKitchen = false
        } catch {
            kitchenProblem = String(localized: "consents.saveError", defaultValue: "We couldn’t save that change. Nothing was altered — check your connection and try again.")
        }
    }

    private func chooseOrbi(_ row: OrbiConsent, granted: Bool) async {
        orbiBusy = true
        orbiProblem = nil
        defer { orbiBusy = false }
        do {
            // Saying no after a yes is a withdrawal.
            if !granted, row.accepted { try await dependencies.account.withdrawOrbi() } else { try await dependencies.account.decideOrbi(row, granted: granted) }
            // At once: with a yes the middle button opens Orbi, without it the check-in talk.
            CoachFeature.orbiAnswered(granted)
            router.orbiModel = nil
            orbi = (try? await dependencies.account.orbiConsent()) ?? orbi
            showOrbi = false
        } catch {
            orbiProblem = String(localized: "consents.saveError", defaultValue: "We couldn’t save that change. Nothing was altered — check your connection and try again.")
        }
    }

    private func label(_ text: String) -> some View {
        FuelHeading(text).padding(.top, 28).padding(.bottom, 4)
    }

    private func banner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 15)).foregroundStyle(QuietColor.red).padding(.top, 2)
                .accessibilityHidden(true)
            Text(text).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { PlanRule() }
    }

    private func toggleOpen(_ key: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { if expanded.contains(key) { expanded.remove(key) } else { expanded.insert(key) } }
    }

    private func status(_ row: ConsentItem) -> String {
        (row.accepted ? String(localized: "consents.accepted", defaultValue: "Accepted") : String(localized: "consents.notAccepted", defaultValue: "Not accepted")) + " · " + row.version
    }

    private func consentRow(_ row: ConsentItem) -> some View {
        let kind = ConsentLogic.manageKind(row)
        let open = expanded.contains(row.consentKey)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button { toggleOpen(row.consentKey) } label: {
                    titleBlock(row.title, sub: status(row), open: open)
                }
                .buttonStyle(.plain)
                control(row, kind: kind)
            }
            if kind == .lockedCore { lockedNote }
            if open { document(row.bodyMd) }
            PlanRule()
        }
    }

    /// The title and its line; a tap opens the wording under it.
    private func titleBlock(_ title: String, sub: String?, open: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(FATypography.sans(16, relativeTo: .body))
                if let sub {
                    Text(sub).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            PlanChevron(symbol: open ? "chevron.down" : "chevron.right")
        }
        .padding(.vertical, 12)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }

    /// What can be done with it: a lock for the agreement, a switch for the optional ones, a word for a required consent.
    @ViewBuilder
    private func control(_ row: ConsentItem, kind: ConsentLogic.ManageKind) -> some View {
        if kind == .lockedCore {
            Image(systemName: "lock").font(.system(size: 17)).frame(width: 44, height: 44)
                .accessibilityHidden(true)
        } else if busyKey == row.consentKey {
            ProgressView().tint(HomeTheme.day.green).frame(minWidth: 44, minHeight: 44)
        } else if kind == .optional {
            // Not optimistic: the switch reads what CM OS holds, so it moves only once the write is confirmed.
            Toggle(row.title, isOn: Binding(get: { row.accepted }, set: { _ in change(row) }))
                .labelsHidden()
                .tint(HomeTheme.day.button)
        } else {
            Button { change(row) } label: {
                Text(row.accepted ? String(localized: "consents.withdraw", defaultValue: "Withdraw") : String(localized: "consents.grant", defaultValue: "Turn on"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(row.accepted ? QuietColor.red : HomeTheme.day.green)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func change(_ row: ConsentItem) {
        if row.accepted {
            if ConsentLogic.withdrawalBlocksApp(row) { confirming = row } else { Task { await withdraw(row) } }
        } else {
            Task { await grant(row) }
        }
    }

    private var lockedNote: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "consents.locked", defaultValue: "The Terms are an agreement, not a consent, so there is nothing here to withdraw. If you no longer accept them, stop using the app and delete your account."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            Button { showDelete = true } label: {
                Text(String(localized: "privacy.delete", defaultValue: "Delete my account")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(QuietColor.red)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func document(_ markdown: String) -> some View {
        LegalMarkdownView(markdown: markdown, hideTitle: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8).padding(.bottom, 14)
    }

    private func noticeRow(_ n: LegalDocument) -> some View {
        let open = expanded.contains(n.consentKey)
        return VStack(alignment: .leading, spacing: 0) {
            Button { toggleOpen(n.consentKey) } label: {
                titleBlock(n.title, sub: n.summary, open: open)
            }
            .buttonStyle(.plain)
            if open { document(n.bodyMd) }
            PlanRule()
        }
    }

    // MARK: Data

    private func load() async {
        loadError = false
        do { bundle = try await dependencies.account.consents() } catch { bundle = nil; loadError = true }
        orbi = try? await dependencies.account.orbiConsent()
        await dependencies.foodLife.learnPhotos()
        if dependencies.foodLife.photosOn == true { try? await dependencies.foodLife.loadPhotoConsent() }
    }

    /// Every write re-reads afterwards rather than patching local state.
    private func grant(_ row: ConsentItem) async {
        guard let bundle else { return }
        saveError = false
        busyKey = row.consentKey
        do { try await dependencies.account.grant(row, in: bundle); await load() } catch { saveError = true }
        busyKey = nil
    }

    private func withdraw(_ row: ConsentItem) async {
        saveError = false
        busyKey = row.consentKey
        do { try await dependencies.account.withdraw(row); await load() } catch { saveError = true }
        busyKey = nil
    }
}
