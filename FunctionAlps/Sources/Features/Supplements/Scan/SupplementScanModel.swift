import Foundation
import Observation
import UIKit

/// The scan, step by step: the front, the back, reading on the phone, the search, "Is this it?", how they take it, added.
/// Photos live only as long as Vision reads them.
@MainActor
@Observable
final class SupplementScanModel {
    enum Step: Equatable {
        case start
        /// The front is taken: the composition is usually on the back.
        case turnOver
        case reading
        case searching
        case product
        case added
    }

    typealias Reader = @Sendable (UIImage) async -> LabelReading

    private(set) var step: Step = .start
    /// Set once the camera opened by itself, so closing it leaves the member on the page.
    var cameraOffered = false
    private(set) var finding: SupplementFinding?
    /// The product on the page, with the member's corrections.
    var edit: SupplementEdit?
    private(set) var chosen = 0
    /// "Is this the one your practitioner gave you?" was answered with no.
    private(set) var notPrescribed = false
    /// The name typed, on the first page or after "Not this one".
    var typedName = ""
    var notice: String?
    private(set) var needsConsent = false
    private(set) var saving = false
    /// What was saved, for the last page.
    private(set) var added: Added?

    struct Added: Equatable {
        let name: String
        /// Put beside a prescription.
        let linked: Bool
        let reminds: Bool
    }

    private let service: SupplementService
    private let read: Reader
    private var reading = LabelReading()
    /// The name the search was for: a photo of the back then completes that product.
    private var query: String?
    /// The front is read while the member turns the pack.
    private var front: Task<LabelReading, Never>?
    private var work: Task<Void, Never>?
    /// What the current page came from: typed again or photographed again starts over, an older answer is dropped.
    private var run = 0

    init(service: SupplementService, read: @escaping Reader = SupplementLabelReader.read) {
        self.service = service
        self.read = read
        #if DEBUG
        // A screenshot opens on the product, without a camera.
        if Showcase.isOn { show(ShowcaseSupplementScan.finding) }
        #endif
    }

    var products: [SupplementProduct] { finding?.products ?? [] }
    var others: [(index: Int, product: SupplementProduct)] {
        products.enumerated().filter { $0.offset != chosen }.map { (index: $0.offset, product: $0.element) }
    }

    /// Asked for the best match only: that is the one the server compared with the prescriptions.
    var prescribed: SupplementFinding.Prescribed? { chosen == 0 && !notPrescribed ? finding?.prescribed : nil }

    /// We know the product, not (all of) what is inside.
    var needsBack: Bool { (chosen == 0 && finding?.needsBack == true) || edit?.lines.isEmpty == true }

    // MARK: Photos

    /// One photo is a side; two chosen from the library are the front and the back.
    func picked(_ images: [UIImage]) {
        guard let first = images.first else { notice = SupplementWords.unreadable; return }
        notice = nil
        if step == .start {
            stop()
            reading = LabelReading()
            query = nil
            let read = self.read
            front = Task { await read(first) }
            if images.count > 1 { readOn(images[1]) } else { step = .turnOver }
        } else {
            readOn(first)
        }
    }

    /// "Skip": the front alone.
    func skipBack() { readOn(nil) }

    private func readOn(_ image: UIImage?) {
        run += 1
        let mine = run
        let front = self.front, read = self.read
        self.front = nil
        step = .reading
        work?.cancel()
        work = Task { [weak self] in
            let first = await front?.value ?? LabelReading()
            let second: LabelReading
            if let image { second = await read(image) } else { second = LabelReading() }
            guard let self, self.run == mine else { return }
            self.reading = self.reading.adding(first).adding(second)
            guard !self.reading.isEmpty else {
                self.step = self.finding == nil ? .start : .product
                self.notice = SupplementWords.unreadable
                return
            }
            await self.search(SupplementQuestion(barcode: self.reading.barcode, lines: self.reading.lines, query: self.query,
                                                 locale: ConsentLogic.locale()), mine: mine)
        }
    }

    // MARK: Searching

    func searchTyped() {
        guard let name = SupplementPageBlocks.trimmed(typedName) else { return }
        run += 1
        let mine = run
        front?.cancel()
        front = nil
        work?.cancel()
        notice = nil
        query = name
        work = Task { [weak self] in
            await self?.search(SupplementQuestion(query: name, locale: ConsentLogic.locale()), mine: mine)
        }
    }

    private func search(_ question: SupplementQuestion, mine: Int) async {
        let before = finding
        needsConsent = false
        step = .searching
        do {
            let answer = try await service.identify(question)
            guard run == mine else { return }
            if answer.products.isEmpty {
                notice = String(localized: "supp.scan.unknown", defaultValue: "I don't know this one. Photograph its composition, or add it by its name.")
                step = before == nil ? .start : .product
            } else {
                show(answer)
            }
        } catch {
            guard run == mine else { return }
            needsConsent = (error as? FoodLifeError) == .consentRequired
            notice = SupplementWords.problem(error)
            step = before == nil ? .start : .product
        }
    }

    private func show(_ answer: SupplementFinding) {
        finding = answer
        notPrescribed = false
        notice = nil
        choose(0)
        step = .product
    }

    // MARK: The product

    func choose(_ index: Int) {
        guard products.indices.contains(index) else { return }
        chosen = index
        edit = SupplementEdit(products[index])
    }

    /// Nothing found, or no search wanted: the name alone is enough to track it.
    func addByName() {
        guard let name = SupplementPageBlocks.trimmed(typedName) else { return }
        stop()
        query = name
        show(SupplementFinding(products: [.typed(name: name)]))
    }

    func notMyPrescription() { notPrescribed = true }

    /// "Yes": the composition goes beside the prescription, which keeps its dose, moments and reminders.
    /// Nil once it is saved, or what went wrong.
    func link(_ prescribed: SupplementFinding.Prescribed) async -> String? {
        guard let product = edit?.product else { return nil }
        let draft = OwnSupplementDraft.linked(product, planId: prescribed.id, prescription: service.supplement(id: prescribed.id))
        let problem = await save(draft, name: prescribed.name)
        showAdded()
        return problem
    }

    /// Nil once it is saved, or what went wrong. The page follows with `showAdded` when the sheet has closed.
    func add(_ intake: SupplementIntake) async -> String? {
        guard let product = edit?.product, let draft = intake.draft(product) else { return AppError.unknown(detail: "supplement draft").userMessage }
        return await save(draft, name: product.name)
    }

    private func save(_ draft: OwnSupplementDraft, name: String) async -> String? {
        guard !saving, added == nil else { return nil }
        saving = true
        defer { saving = false }
        do {
            try await service.save(draft)
            added = Added(name: name, linked: draft.planId != nil, reminds: draft.remind)
            return nil
        } catch {
            return SupplementWords.problem(error)
        }
    }

    /// The last page, only when something was saved. A reminder just switched on is when the phone's permission is asked.
    func showAdded() {
        guard let added, step != .added else { return }
        step = .added
        if added.reminds { Task { [service] in await service.enableReminders() } }
    }

    /// Another one, from the first page.
    func again() {
        stop()
        finding = nil
        edit = nil
        chosen = 0
        added = nil
        typedName = ""
        reading = LabelReading()
        query = nil
        notice = nil
        needsConsent = false
        step = .start
    }

    /// Starts over: what is still being read or searched is dropped.
    private func stop() {
        run += 1
        front?.cancel()
        front = nil
        work?.cancel()
        work = nil
    }
}
