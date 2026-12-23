import SwiftUI

/// What the bank knows for a typed name: a list to look at, each with its picture, who checked it and where it comes from. None of
/// them right is one tap away from the web, never a dead end.
struct SupplementResults: View {
    @Bindable var model: SupplementScanModel

    var body: some View {
        FuelScene(title: title, look: SupplementLook.ground) {
            if let query = model.query {
                Text(query).font(FATypography.sans(18, .medium, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            }
            CapsuleInstrument().frame(height: 118).padding(.top, 14)
        } sheet: {
            SupplementScanNotice(model: model)
            list
            if model.canSearchWeb { further }
            SupplementNameField(model: model, title: String(localized: "supp.results.other", defaultValue: "Another name"))
        }
    }

    private var title: String {
        model.products.count == 1 ? String(localized: "supp.scan.isThisIt", defaultValue: "Is this it?") : String(localized: "supp.results.title", defaultValue: "Which one is it?")
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(model.products.enumerated()), id: \.offset) { index, product in
                Button { model.open(index) } label: { SupplementResultRow(product: product) }
                    .buttonStyle(.plain)
                if index < model.products.count - 1 { PlanHairline() }
            }
        }
    }

    private var further: some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelButton(title: String(localized: "supp.results.web", defaultValue: "None of these, look on the web")) { model.searchWeb() }
            KitchenNote(String(localized: "supp.results.web.line", defaultValue: "I look for the maker's page and read its label."))
        }
    }
}

/// One product of a list.
struct SupplementResultRow: View {
    let product: SupplementProduct

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ProductPhoto(path: product.image, size: 72)
            VStack(alignment: .leading, spacing: 3) {
                Text(product.name).font(FATypography.sans(17, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let subtitle = SupplementWords.subtitle(product) {
                    Text(subtitle).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                }
                SupplementCheckedLine(product: product)
                Text(SupplementWords.source(product)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                .padding(.top, 6)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// "Checked by our team": the mark and the words say it. Nothing for what the member wrote or photographed.
struct SupplementCheckedLine: View {
    let product: SupplementProduct
    var onDeep = false

    var body: some View {
        if let checked = SupplementWords.isChecked(product) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: checked ? "checkmark.circle" : "circle.dotted").font(.system(size: 13, weight: .medium)).accessibilityHidden(true)
                Text(SupplementWords.checked(checked)).font(FATypography.sans(14, .medium, relativeTo: .subheadline))
            }
            .foregroundStyle(color(checked))
        }
    }

    private func color(_ checked: Bool) -> Color {
        if onDeep { return .white }
        return checked ? HomeTheme.day.green : HomeTheme.day.ink2
    }
}
