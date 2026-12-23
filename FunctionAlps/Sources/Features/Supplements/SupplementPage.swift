import SwiftUI

/// One prescribed supplement's page, in the family of the others (owner's order of blocks, 2026-11-12): its pill opening on what
/// is in it · today with its switches · why it is in the plan · what it does in the body · how regularly · how to take it · the
/// brand · who prescribed it · the reminder. A block with nothing to say is not drawn. What the member added themselves has a
/// page of its own (`OwnSupplementPage`).
struct SupplementPage: View {
    let supplementId: String
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: SupplementPageViewModel?

    var body: some View {
        if SupplementID.isOwn(supplementId) {
            OwnSupplementPage(supplementId: supplementId)
        } else {
            prescription
        }
    }

    private var prescription: some View {
        FuelScene(title: model?.supplement?.name ?? String(localized: "supp.page.title", defaultValue: "Supplement"), look: SupplementLook.ground) {
            if let s = model?.supplement { hero(s) }
        } sheet: {
            if let model { content(model) } else { FALoadingState() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil { model = SupplementPageViewModel(supplementId: supplementId, service: dependencies.supplements, notifications: dependencies.notifications) }
            await model?.load()
            // The reminder line reads the member's reminder times.
            if let member = try? await dependencies.members.currentMember() { await dependencies.notifications.loadPrefs(patientId: member.patientId) }
        }
    }

    @ViewBuilder
    private func content(_ model: SupplementPageViewModel) -> some View {
        switch model.phase {
        case .idle, .loading:
            FALoadingState(message: String(localized: "supp.loading", defaultValue: "Loading your supplements…"))
        case .failed(let message):
            KitchenProblem(title: String(localized: "supp.error.title", defaultValue: "Couldn't load your supplements"), message: message) { Task { await model.retry() } }
        case .loaded:
            if let s = model.supplement {
                today(s, model)
                why(s, model)
                bodyEffect(s, model)
                SupplementTipsCard(supplements: [s], named: false)
                regularity(s)
                howTo(s, model)
                brand(s, model)
                prescribed(s, model)
                reminder(s, model)
            } else {
                FAEmptyState(title: String(localized: "supp.missing.title", defaultValue: "This supplement is no longer in your plan"),
                             message: String(localized: "supp.missing.message", defaultValue: "Your practitioner may have changed your plan."), systemImage: "pills")
            }
        }
    }

    // MARK: Hero

    /// The dose is the practice's own, as it was written.
    private func hero(_ s: Supplement) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SupplementOpening(supplement: s)
            Text(SupplementLogic.doseLine(s)).font(FATypography.sans(19, .medium, relativeTo: .title3)).fixedSize(horizontal: false, vertical: true)
            if let rhythm = SupplementLogic.rhythmText(s) { quiet(rhythm) }
            quiet(s.isActive ? SupplementWords.giver(own: false) : String(localized: "supp.paused", defaultValue: "Paused"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Blocks

    @ViewBuilder
    private func today(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        let toggles = model.toggles(s)
        if !toggles.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                FuelHeading(String(localized: "supp.own.today", defaultValue: "Today"))
                ForEach(toggles) { toggle in
                    HStack(spacing: 12) {
                        Text(toggleStatus(toggle)).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        SupplementTakenButton(taken: toggle.taken, name: s.name) { Task { await model.setTaken(!toggle.taken, moment: toggle.moment) } }
                    }
                    .frame(minHeight: 52)
                }
                if let error = model.tickError { PlanWarning(text: error) }
            }
        }
    }

    private func toggleStatus(_ toggle: SupplementTick) -> String {
        if toggle.taken {
            if let at = toggle.takenAt { return String(localized: "supp.taken.at", defaultValue: "\(toggle.moment.displayName) · taken at \(Format.time(at))") }
            return String(localized: "supp.taken.done", defaultValue: "\(toggle.moment.displayName) · taken")
        }
        return String(localized: "supp.taken.notYet", defaultValue: "\(toggle.moment.displayName) · not yet")
    }

    @ViewBuilder
    private func why(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        if let why = model.why(s) {
            block(String(localized: "supp.why.label", defaultValue: "Why it's in your plan")) { words(why) }
        }
    }

    @ViewBuilder
    private func bodyEffect(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        if let effect = model.bodyEffect(s) {
            block(String(localized: "supp.body.label", defaultValue: "What it does in your body")) {
                if let text = effect.text { words(text) }
                if !effect.areas.isEmpty { KitchenNote(effect.areas.joined(separator: ", ")) }
            }
        }
    }

    @ViewBuilder
    private func regularity(_ s: Supplement) -> some View {
        if s.observance != nil {
            block(String(localized: "supp.own.regular", defaultValue: "How regularly")) {
                SupplementAdherenceLine(supplement: s, large: true)
                if let strip = s.observance?.strip, !strip.isEmpty { SupplementStrip(days: strip) }
            }
        }
    }

    @ViewBuilder
    private func howTo(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        let steps = model.howToTake(s)
        if !steps.isEmpty {
            block(String(localized: "supp.howto.label", defaultValue: "How to take it")) {
                ForEach(Array(steps.enumerated()), id: \.offset) { _, step in words(step) }
            }
        }
    }

    @ViewBuilder
    private func brand(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        if let b = model.brand(s) {
            block(String(localized: "supp.brand.label", defaultValue: "Your brand")) {
                if let url = b.imageURL {
                    AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
                        .frame(maxWidth: .infinity, maxHeight: 160)
                        .accessibilityHidden(true)
                }
                if let label = b.label { words(label) }
                if let pack = b.pack { KitchenNote(pack) }
                if let price = b.price { KitchenNote(price) }
                links(b)
            }
            if let composition = b.composition {
                block(String(localized: "supp.inside.label", defaultValue: "What's inside")) { words(composition) }
            }
        }
    }

    @ViewBuilder
    private func links(_ b: SupplementPageBlocks.Brand) -> some View {
        if let buy = b.buyURL {
            link(String(localized: "supp.buy", defaultValue: "Where to buy"), buy)
            KitchenNote(buyNote(buy, checked: b.checked))
        }
        if let more = b.learnMoreURL { link(String(localized: "supp.learnMore", defaultValue: "Learn more"), more) }
    }

    private func link(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 6) {
                Text(title).font(FATypography.sans(17, .semibold, relativeTo: .body))
                Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(HomeTheme.day.green)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }

    private func buyNote(_ url: URL, checked: Date?) -> String {
        let shop = (url.host ?? "").replacingOccurrences(of: "www.", with: "")
        if let checked {
            let day = checked.formatted(.dateTime.day().month(.abbreviated))
            return String(localized: "supp.buy.noteChecked", defaultValue: "Opens \(shop) in your browser · link checked \(day)")
        }
        return String(localized: "supp.buy.note", defaultValue: "Opens \(shop) in your browser.")
    }

    @ViewBuilder
    private func prescribed(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        if let p = model.prescribed(s) {
            block(String(localized: "supp.prescribed.label", defaultValue: "Prescribed")) { words(prescribedLine(p)) }
        }
    }

    private func prescribedLine(_ p: SupplementPageBlocks.Prescribed) -> String {
        switch (p.name, p.since) {
        case (let name?, let since?):
            String(localized: "supp.prescribed.nameSince", defaultValue: "\(name) · since \(since.formatted(.dateTime.day().month(.abbreviated).year()))")
        case (let name?, nil): name
        case (nil, let since?): String(localized: "supp.prescribed.since", defaultValue: "Since \(since.formatted(.dateTime.day().month(.abbreviated).year()))")
        default: ""
        }
    }

    @ViewBuilder
    private func reminder(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        if let line = model.reminderLine(s) {
            NavigationLink(value: Route.notifications) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        Text(String(localized: "supp.reminder.sub", defaultValue: "Only on days it is due")).font(FATypography.sans(14, relativeTo: .subheadline))
                            .foregroundStyle(HomeTheme.day.muted)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Pieces

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelHeading(title)
            content()
        }
    }

    private func words(_ text: String) -> some View {
        Text(text).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}
