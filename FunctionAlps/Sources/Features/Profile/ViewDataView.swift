import SwiftUI

/// "Your data" (the Expo `privacy-view-data.tsx`): the profile bits, what we hold (counts per table),
/// the three most recent meals, and the read-only footnote.
struct ViewDataView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var summary: DataSummary?
    @State private var loading = true

    var body: some View {
        QuietPage {
            QuietTop(title: String(localized: "data.title", defaultValue: "Your data"),
                     backLabel: String(localized: "settings.privacy", defaultValue: "Privacy & data"))
            if loading {
                VStack(spacing: 12) {
                    ProgressView().tint(HomeTheme.day.green)
                    Text(String(localized: "state.loading", defaultValue: "Loading…")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .frame(maxWidth: .infinity).padding(.top, 60)
            } else if let summary {
                profile(summary)
                held(summary)
                if !summary.recentMeals.isEmpty { recent(summary) }
                Text(String(localized: "data.footnote", defaultValue: "This is a read-only view of your stored data.\nTo request deletion, visit Privacy & data settings."))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.center).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity).padding(.top, 28)
            } else {
                VStack(spacing: 6) {
                    Text(String(localized: "data.none.title", defaultValue: "No data yet")).font(FATypography.display(25, relativeTo: .title2))
                    Text(String(localized: "data.none.body", defaultValue: "Once you start logging meals and check-ins,\nyour data will appear here.")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.center).lineSpacing(4)
                }
                .frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
        .task {
            if let member = try? await dependencies.members.currentMember() {
                summary = await dependencies.account.dataSummary(member: member)
            }
            loading = false
        }
    }

    private func profile(_ summary: DataSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "data.profile", defaultValue: "Profile")).padding(.top, 28).padding(.bottom, 4)
            row(String(localized: "data.name", defaultValue: "Name"), summary.profileName ?? "·")
            row(String(localized: "profile.age", defaultValue: "Age"), summary.age.map { "\($0)" } ?? "·")
            row(String(localized: "data.sex", defaultValue: "Sex"), summary.sex ?? "·")
            row(String(localized: "data.goals", defaultValue: "Goals"), summary.goals.isEmpty ? "·" : summary.goals.joined(separator: ", "))
            row(String(localized: "data.diet", defaultValue: "Dietary pattern"), summary.dietaryPattern ?? "·", last: true)
        }
    }

    /// The counts, one tile of colour each.
    private func held(_ summary: DataSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "data.hold", defaultValue: "What we hold")).padding(.top, 32)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(Array(summary.counts.enumerated()), id: \.element.id) { i, c in
                    tile(c, look: Self.looks[i % Self.looks.count])
                }
            }
        }
    }

    private static let looks: [FuelGround.Look] = [.kcal, .minerals, .night, .green]

    private func tile(_ count: DataSummary.Count, look: FuelGround.Look) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(count.value)").font(.system(size: 40, weight: .light)).monospacedDigit()
            Text(count.label).font(FATypography.sans(15, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background { FuelGround(look) }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func recent(_ summary: DataSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "data.recentMeals", defaultValue: "Recent meals")).padding(.top, 32).padding(.bottom, 4)
            ForEach(Array(summary.recentMeals.enumerated()), id: \.element.id) { i, m in
                row(m.name, m.loggedAt.map { $0.formatted(.dateTime.day().month(.abbreviated).year()) } ?? "·", last: i == summary.recentMeals.count - 1)
            }
        }
    }

    private func row(_ label: String, _ value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(label).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                Spacer(minLength: 0)
                Text(value).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            .accessibilityElement(children: .combine)
            if !last { PlanRule() }
        }
    }
}

/// One legal document (the Expo `legal/*.tsx`), read from CM OS `consent_definitions` so the wording has
/// exactly one author. Falls back to English when the member's language is not seeded yet.
struct LegalDocumentView: View {
    let key: String
    @Environment(AppDependencies.self) private var dependencies
    @State private var document: LegalDocument?
    @State private var loading = true

    private var fallbackTitle: String {
        switch key {
        case "terms_of_use": String(localized: "legal.terms", defaultValue: "Terms")
        case "legal_notice": String(localized: "legal.notice", defaultValue: "Legal Notice")
        default: String(localized: "legal.privacy", defaultValue: "Privacy Policy")
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                BackLink(title: document?.title ?? fallbackTitle)
                if let document {
                    ReadingSurface {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(String(localized: "legal.version", defaultValue: "Version \(document.version)"))
                                .font(FATypography.sans(11, .semibold, relativeTo: .caption2)).foregroundStyle(ProfilePalette.muted).padding(.bottom, 10)
                            LegalMarkdownView(markdown: document.bodyMd)
                        }
                    }
                } else if loading {
                    ProgressView().tint(FAColor.forestSoft).frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    ReadingSurface {
                        Text(String(localized: "legal.unavailable", defaultValue: "This document couldn't be loaded right now. Check your connection and try again, or write to thomas@functionalps.ch."))
                            .font(FATypography.sans(13, relativeTo: .subheadline)).foregroundStyle(ProfilePalette.muted).lineSpacing(5)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .faWall()
        .toolbar(.hidden, for: .navigationBar)
        .task {
            document = try? await dependencies.account.legalDocument(key: key)
            loading = false
        }
    }
}
