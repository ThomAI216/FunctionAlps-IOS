import SwiftUI

/// The panel of one topic: three levels, how sure we are, what it links to, the studies, and a question to Orbi.
struct LivingTopicView: View {
    let model: LivingModel

    @Environment(AppRouter.self) private var router
    @State private var question = ""

    private struct Choice: Identifiable, Hashable {
        let id: Int
        let name: String
    }

    var body: some View {
        VStack(spacing: 0) {
            top
            if let id = model.topicID, let topic = model.topic {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        words(topic.words())
                        if AppRouter.orbiIsAmbient { orbi(topic.words().ask ?? []) }
                        goOn(topic.links)
                        alsoIn(id)
                        studies(topic.sources)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
                .id(id)
            }
        }
        .background(Color.white, in: UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous))
        .shadow(color: LivingInk.ink.opacity(0.14), radius: 20)
        .accessibilityAction(.escape) { model.closeTopic() }
        .onChange(of: model.topicID) { _, _ in question = "" }
    }

    private var top: some View {
        HStack {
            if model.trail.count > 1, let before = model.topics.topics[model.trail[model.trail.count - 2]] {
                Button { model.previousTopic() } label: {
                    Label(String(localized: "living.topic.back", defaultValue: "Back to \(before.words().title)"), systemImage: "chevron.left")
                        .font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(LivingInk.teal)
                        .lineLimit(1)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 8)
            LivingRound(symbol: "xmark", label: String(localized: "action.close", defaultValue: "Close")) { model.closeTopic() }
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 4)
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(LivingInk.ink)
            .padding(.top, 10)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func words(_ words: LivingTopicWords) -> some View {
        Text(words.title).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(LivingInk.ink)
            .accessibilityAddTraits(.isHeader)
        Text(words.short).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(LivingInk.soft)
        if !words.levels.isEmpty {
            let choices = words.levels.enumerated().map { Choice(id: $0.offset, name: $0.element.name) }
            let level = min(model.level, choices.count - 1)
            FASegmentedControl(options: choices, selection: choices[level], title: \.name) { model.level = $0.id }
                .background(LivingInk.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(words.levels[level].text).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(LivingInk.ink)
        }
        if let sure = words.sure {
            (Text(sure).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(LivingInk.teal)
                + Text(words.sureWhy.map { ". \($0)" } ?? "").font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(LivingInk.ink))
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LivingInk.tint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    /// The topic's questions and a free one, asked to the member's own Orbi.
    @ViewBuilder
    private func orbi(_ asks: [String]) -> some View {
        heading(String(localized: "living.orbi", defaultValue: "Ask Orbi"))
        ForEach(asks, id: \.self) { ask in
            LivingPill(title: ask) { router.askOrbi(question: ask) }
        }
        HStack(spacing: 8) {
            TextField(String(localized: "living.orbi.placeholder", defaultValue: "Your question"), text: $question)
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(LivingInk.ink)
                .padding(.horizontal, 18).frame(minHeight: 46)
                .overlay { Capsule().strokeBorder(LivingInk.line, lineWidth: 1) }
                .submitLabel(.send)
                .onSubmit(send)
            LivingPill(title: String(localized: "living.orbi.ask", defaultValue: "Ask"), fill: LivingInk.ink, ink: .white, action: send)
        }
    }

    private func send() {
        let words = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard words.count >= 2 else { return }
        question = ""
        router.askOrbi(question: words)
    }

    @ViewBuilder
    private func goOn(_ links: [String]) -> some View {
        let known = links.filter { model.topics.topics[$0] != nil }
        if !known.isEmpty {
            heading(String(localized: "living.goon", defaultValue: "Go on to"))
            ForEach(known, id: \.self) { link in
                LivingPill(title: model.topics.topics[link]?.words().title ?? link) { model.openTopic(link) }
            }
        }
    }

    @ViewBuilder
    private func alsoIn(_ id: String) -> some View {
        let seen = model.alsoIn(id)
        if !seen.isEmpty {
            heading(String(localized: "living.alsoin", defaultValue: "Also in"))
            ForEach(seen) { entry in
                LivingPill(title: entry.title.string, fill: LivingInk.paper, ink: LivingInk.ink) { model.open(entry.id) }
            }
        }
    }

    @ViewBuilder
    private func studies(_ keys: [String]) -> some View {
        let found = keys.compactMap { key in model.topics.sources[key].map { (key: key, source: $0) } }
        if !found.isEmpty {
            heading(String(localized: "living.studies", defaultValue: "The studies behind this"))
            ForEach(found, id: \.key) { item in
                study(item.source)
                Divider().overlay(LivingInk.line)
            }
        }
    }

    private func study(_ source: LivingSource) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                if let found = source.found { Text(found).foregroundStyle(LivingInk.ink) }
                if let people = source.people { Text(people).foregroundStyle(LivingInk.soft) }
                if let journal = source.journal { Text(journal).foregroundStyle(LivingInk.soft) }
                if let url = source.pubMedURL {
                    Link(String(localized: "living.pubmed", defaultValue: "Read it on PubMed"), destination: url)
                        .foregroundStyle(LivingInk.teal)
                        .frame(minHeight: 44)
                }
            }
            .font(FATypography.sans(15, relativeTo: .subheadline))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(source.title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(LivingInk.ink)
                Text(source.line).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(LivingInk.soft)
            }
            .multilineTextAlignment(.leading)
        }
        .tint(LivingInk.teal)
    }
}
