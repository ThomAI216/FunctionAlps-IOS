import SwiftUI

/// "Is this it?": the best match with its composition and where that comes from, to check and correct; then yes, another one,
/// or not this one. A product the practitioner may have prescribed is asked about first.
struct SupplementScanProduct: View {
    @Bindable var model: SupplementScanModel
    @Environment(\.supplementPhotos) private var photos
    @State private var open: OpenLine?
    @State private var renaming = false
    @State private var asksHow = false
    @State private var linkProblem: String?

    private struct OpenLine: Identifiable {
        /// -1 = a new line
        let id: Int
        let line: SupplementEdit.Line?
    }

    var body: some View {
        FuelScene(title: String(localized: "supp.scan.isThisIt", defaultValue: "Is this it?"), look: SupplementLook.ground) {
            if let product = model.edit?.product { SupplementHero(product: product) }
        } sheet: {
            SupplementScanNotice(model: model)
            if let edit = model.edit { sheet(edit) }
        }
        .sheet(item: $open) { item in
            SupplementLineSheet(line: item.line) { name, amount, unit in
                if let line = item.line { model.edit?.change(line.id, name: name, amount: amount, unit: unit) } else { model.edit?.add(name: name, amount: amount, unit: unit) }
            } onRemove: {
                if let line = item.line { model.edit?.remove(line.id) }
            }
        }
        .sheet(isPresented: $renaming) { rename }
        .sheet(isPresented: $asksHow, onDismiss: { model.showAdded() }) {
            if let product = model.edit?.product {
                SupplementIntakeSheet(product: product, intake: SupplementIntake()) { await model.add($0) }
            }
        }
    }

    @ViewBuilder
    private func sheet(_ edit: SupplementEdit) -> some View {
        composition(edit)
        if let others = SupplementPageBlocks.trimmed(edit.product.otherIngredients) { SupplementOther(text: others) }
        if let prescribed = model.prescribed { question(prescribed) } else { confirm }
        candidates
        notThisOne
    }

    // MARK: What it is

    private func composition(_ edit: SupplementEdit) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SupplementComposition(product: edit.product, lines: edit.lines) { open = OpenLine(id: $0.id, line: $0) }
            if edit.product.sure != .yes, !edit.lines.isEmpty {
                KitchenNote(String(localized: "supp.scan.check", defaultValue: "Compare it with your label. Tap a line to correct it."))
            }
            if model.needsBack {
                PlanPill(title: String(localized: "supp.scan.back", defaultValue: "Photograph the composition")) { photos.camera() }
            }
            HStack(spacing: 22) {
                link(String(localized: "supp.line.add", defaultValue: "Add an ingredient")) { open = OpenLine(id: -1, line: nil) }
                link(String(localized: "supp.scan.rename", defaultValue: "Correct the name")) { renaming = true }
            }
        }
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var rename: some View {
        SupplementNameSheet(name: model.edit?.name ?? "", brand: model.edit?.brand ?? "") { name, brand in
            model.edit?.name = name
            model.edit?.brand = brand
        }
    }

    // MARK: Yes

    private var confirm: some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelButton(title: String(localized: "supp.scan.yes", defaultValue: "Yes, this is it"), busy: model.saving) { asksHow = true }
            KitchenNote(String(localized: "supp.scan.seen", defaultValue: "Your practitioner can see what you add."))
        }
    }

    private func question(_ prescribed: SupplementFinding.Prescribed) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "supp.scan.prescribed", defaultValue: "Is this the one your practitioner gave you?"))
            KitchenNote(prescribed.name)
            if let linkProblem { PlanNotice(message: linkProblem) { self.linkProblem = nil } }
            FuelButton(title: String(localized: "supp.scan.prescribed.yes", defaultValue: "Yes, the same"), busy: model.saving) {
                Task { linkProblem = await model.link(prescribed) }
            }
            PlanPill(title: String(localized: "supp.scan.prescribed.no", defaultValue: "No, another one"), filled: false, disabled: model.saving) {
                model.notMyPrescription()
                asksHow = true
            }
        }
    }

    // MARK: Another one

    @ViewBuilder
    private var candidates: some View {
        if !model.others.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                FuelHeading(String(localized: "supp.scan.others", defaultValue: "Or one of these"))
                ForEach(model.others, id: \.index) { other in
                    Button { model.choose(other.index) } label: { candidate(other.product) }
                        .buttonStyle(.plain)
                    if other.index != model.others.last?.index { PlanHairline() }
                }
            }
        }
    }

    private func candidate(_ product: SupplementProduct) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let subtitle = SupplementWords.subtitle(product) {
                    Text(subtitle).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var notThisOne: some View {
        VStack(alignment: .leading, spacing: 14) {
            SupplementNameField(model: model, title: String(localized: "supp.scan.notThis", defaultValue: "Not this one?"))
            if !model.needsBack {
                PlanPill(title: String(localized: "supp.scan.back", defaultValue: "Photograph the composition"), filled: false) { photos.camera() }
            }
            PlanPill(title: String(localized: "supp.scan.restart", defaultValue: "Start again"), filled: false) { model.again() }
        }
    }
}

/// Name, brand, the capsule and how many ingredients, on the colour.
struct SupplementHero: View {
    let product: SupplementProduct
    /// Off on a page whose title is the name already.
    var showsName = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsName {
                Text(product.name).font(FATypography.sans(20, .medium, relativeTo: .title3)).fixedSize(horizontal: false, vertical: true)
            }
            if let subtitle = SupplementWords.subtitle(product) {
                Text(subtitle).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            }
            CapsuleInstrument(ingredients: product.facts.count).frame(height: 118).padding(.top, 14)
            if !product.facts.isEmpty {
                FuelNumber(value: "\(product.facts.count)", unit: SupplementWords.things(product.facts.count), size: 52).padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What else the pack lists, without amounts.
struct SupplementOther: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "supp.other.label", defaultValue: "Also in it"))
            KitchenNote(text)
        }
    }
}

/// The name and the brand, corrected.
private struct SupplementNameSheet: View {
    @State var name: String
    @State var brand: String
    let onSave: (_ name: String, _ brand: String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text(String(localized: "supp.scan.rename", defaultValue: "Correct the name")).font(FATypography.display(30, relativeTo: .title))
                    .foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
                SupplementTextField(label: String(localized: "supp.name", defaultValue: "Name"), text: $name)
                SupplementTextField(label: String(localized: "supp.brand", defaultValue: "Brand"), text: $brand)
                FuelButton(title: String(localized: "action.save", defaultValue: "Save")) {
                    onSave(name, brand)
                    dismiss()
                }
            }
            .padding(24)
            .padding(.top, 12)
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
