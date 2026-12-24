import Foundation
import Observation
import UIKit

/// The scan, step by step: the front, the back, reading on the phone, the search in the bank, the web when the bank does not know,
/// "Is this it?", how they take it, added.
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
        /// What the bank knows for a typed name.
        case results
        /// The web is being searched (`hunt`).
        case hunting
        /// Nothing sure anywhere: the ways on (`miss`).
        case notFound
        case product
        case added
    }

    /// Why the search ended without a product.
    enum Miss: Equatable {
        /// We read a label but no name on it that could be searched.
        case needsName
        case unknown
        case off
        case limit
        case tooLong
        case failed(String)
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
    /// The web search on its way, or the one that ended.
    private(set) var hunt: SupplementHunt?
    private(set) var miss: Miss?
    /// A sheet is open over the waiting page: no answer may take the page away under it. The questions go on, and what came waits here.
    var holdsHunt = false { didSet { if !holdsHunt { takeWaiting() } } }
    private var waiting: SupplementLookup?
    /// The products were found by their name: a list to choose from, to come back to.
    private(set) var hasResults = false
    /// What was saved, for the last page.
    private(set) var added: Added?

    struct Added: Equatable {
        let name: String
        /// Put beside a prescription.
        let linked: Bool
        let reminds: Bool
        /// Added by its name; the web search completes it later.
        var completedLater = false
    }

    private let service: SupplementService
    private let read: Reader
    private var reading = LabelReading()
    /// The name the search was for: a photo of the back then completes that product.
    private(set) var query: String?
    /// The front is read while the member turns the pack.
    private var front: Task<LabelReading, Never>?
    private var work: Task<Void, Never>?
    /// What the current page came from: typed again or photographed again starts over, an older answer is dropped.
    private var run = 0
    /// The page to come back to when reading or searching leads nowhere.
    private var back: Step = .start

    init(service: SupplementService, read: @escaping Reader = SupplementLabelReader.read) {
        self.service = service
        self.read = read
        #if DEBUG
        // A screenshot opens on the product, without a camera.
        if Showcase.isOn { pose() }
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
        leave()
        step = .reading
        work?.cancel()
        work = Task { [weak self] in
            let first = await front?.value ?? LabelReading()
            let second: LabelReading
            if let image { second = await read(image) } else { second = LabelReading() }
            guard let self, self.run == mine else { return }
            self.reading = self.reading.adding(first).adding(second)
            guard !self.reading.isEmpty else {
                self.step = self.back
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
        leave()
        work = Task { [weak self] in
            await self?.search(SupplementQuestion(query: name, locale: ConsentLogic.locale()), mine: mine)
        }
    }

    private func search(_ question: SupplementQuestion, mine: Int) async {
        needsConsent = false
        hunt = nil
        step = .searching
        do {
            let answer = try await service.identify(question)
            guard run == mine else { return }
            if answer.products.isEmpty {
                if answer.canSearch { await huntDown(SupplementResearchQuestion(query: question.query, barcode: question.barcode, locale: question.locale), mine: mine) } else { missed(.unknown) }
            } else {
                show(answer, asList: question.query != nil && question.lines == nil && question.barcode == nil)
            }
        } catch {
            guard run == mine else { return }
            needsConsent = (error as? FoodLifeError) == .consentRequired
            notice = SupplementWords.problem(error)
            step = back
        }
    }

    private func show(_ answer: SupplementFinding, asList: Bool = false) {
        finding = answer
        notPrescribed = false
        notice = nil
        hasResults = asList
        choose(0)
        step = asList ? .results : .product
    }

    // MARK: The web

    /// Found after this page had given up waiting.
    var isFoundAfterAll: Bool { service.searches.found != nil && !holdsHunt }

    /// When the search began, for the clock on the waiting page.
    var huntSince: Date? { service.searches.kept?.startedAt }

    var canSearchWeb: Bool { finding?.canSearch == true }

    /// "None of these": the web, for the name that was typed.
    func searchWeb() {
        guard let name = SupplementPageBlocks.trimmed(query) else { missed(.needsName); return }
        searchWeb(SupplementResearchQuestion(query: name, locale: ConsentLogic.locale()))
    }

    /// The product is right, its composition is missing.
    func completeFromWeb() {
        guard let product = edit?.product else { return }
        // The photographed barcode belongs to a product found by photo, not to one found by its name.
        searchWeb(SupplementResearchQuestion(query: product.name, brand: product.brand, barcode: hasResults ? nil : reading.barcode, locale: ConsentLogic.locale()))
    }

    private func searchWeb(_ question: SupplementResearchQuestion) {
        stop()
        leave()
        let mine = run
        notice = nil
        work = Task { [weak self] in await self?.huntDown(question, mine: mine) }
    }

    /// Starts the search; the page that shows it then asks how it goes (`followHunt`).
    private func huntDown(_ question: SupplementResearchQuestion, mine: Int) async {
        guard !question.isEmpty else { missed(.needsName); return }
        if let name = question.query { query = name }
        needsConsent = false
        hunt = nil
        miss = nil
        step = .hunting
        do {
            let start = try await service.research(question)
            guard run == mine else { return }
            let hunt = SupplementHunt(start)
            self.hunt = hunt
            waiting = nil
            if hunt.isOpen { service.searches.begin(id: hunt.id, name: query ?? question.barcode ?? "") }
            endHunt()
        } catch {
            guard run == mine else { return }
            needsConsent = (error as? FoodLifeError) == .consentRequired
            if error is SupplementSearchError { missed(.off) } else if (error as? FoodLifeError) == .dailyLimit { missed(.limit) } else { missed(.failed(SupplementWords.problem(error))) }
        }
    }

    /// Asks every three seconds while the page is on screen; its task is cancelled when it leaves and starts again when it is back.
    func followHunt(pause: Duration = SupplementHunt.pause) async {
        while step == .hunting, let id = hunt?.id, !Task.isCancelled {
            // Out of sight, `searches` asks instead, and says so when it has found it.
            if waiting == nil, service.searches.pageAsks || service.searches.kept == nil {
                let answer = try? await service.lookup(id: id)
                guard !Task.isCancelled, step == .hunting, hunt?.id == id else { return }
                if holdsHunt {
                    if let answer, !answer.status.isOpen { waiting = answer }
                } else {
                    if let answer { hunt?.answered(answer) } else { hunt?.missed() }
                    endHunt()
                }
            }
            guard step == .hunting else { return }
            try? await Task.sleep(for: pause)
        }
    }

    /// What came while the sheet was open.
    private func takeWaiting() {
        guard let answer = waiting else { return }
        waiting = nil
        guard step == .hunting, hunt?.id == answer.id else { return }
        hunt?.answered(answer)
        endHunt()
    }

    /// The page came on screen, or left it while something was being looked for: the search goes on without it.
    func huntIsOnScreen(_ shown: Bool) {
        guard step == .hunting || !shown else { return }
        service.searches.page(shown)
    }

    /// Opened again after a search that outlived its page: what it found, or the waiting page once more.
    func resumeKept() {
        guard step == .start || (step == .notFound && service.searches.found != nil), !holdsHunt, let kept = service.searches.kept else { return }
        cameraOffered = true
        query = kept.name.isEmpty ? nil : kept.name
        if let product = service.searches.found {
            service.searches.forget()
            show(SupplementFinding(products: [product]))
        } else {
            hunt = SupplementHunt(SupplementLookup(id: kept.id, status: .searching))
            step = .hunting
        }
    }

    /// "Stop looking": back to where the search was asked for.
    func stopHunt() {
        service.searches.forget()
        stop()
        hunt = nil
        step = back
    }

    private func endHunt() {
        guard let hunt, let end = hunt.end else { return }
        // Only an answer closes the search. Too long, or no connection: it is still asked for, behind this page.
        if !hunt.status.isOpen { service.searches.forget() } else { service.searches.page(false) }
        switch end {
        case .found(let product): show(SupplementFinding(products: [product]))
        case .notFound: missed(.unknown)
        case .tooLong: missed(.tooLong)
        case .failed: missed(.failed(String(localized: "supp.hunt.failed", defaultValue: "The search stopped before it found anything.")))
        }
    }

    private func missed(_ why: Miss) {
        miss = why
        if typedName.isEmpty, let query { typedName = query }
        step = .notFound
    }

    /// A search that is still open will complete what is added now.
    private var openLookup: String? {
        guard let hunt, hunt.isOpen || hunt.end == .tooLong else { return nil }
        return hunt.id
    }

    /// The name alone, while the web is searched. Nil when there is no name yet, or no search that could complete it.
    var waitingProduct: SupplementProduct? {
        guard openLookup != nil, let name = SupplementPageBlocks.trimmed(query) else { return nil }
        var product = SupplementProduct.typed(name: name)
        product.status = .searching
        return product
    }

    func addWaiting(_ intake: SupplementIntake) async -> String? {
        guard let product = waitingProduct, let draft = intake.draft(product, lookupId: openLookup) else { return AppError.unknown(detail: "supplement draft").userMessage }
        return await save(draft, name: product.name)
    }

    // MARK: The product

    func choose(_ index: Int) {
        guard products.indices.contains(index) else { return }
        chosen = index
        edit = SupplementEdit(products[index])
    }

    /// One of the list.
    func open(_ index: Int) {
        choose(index)
        if edit != nil { step = .product }
    }

    func backToResults() {
        guard hasResults else { return }
        step = .results
    }

    /// The product known before the web was searched for more.
    func backToProduct() {
        guard edit != nil else { return }
        miss = nil
        step = .product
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
            // Added by its name: the server completes it, the list shows it.
            if draft.lookupId != nil { service.searches.forget() }
            added = Added(name: name, linked: draft.planId != nil, reminds: draft.remind, completedLater: draft.lookupId != nil)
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
        hunt = nil
        waiting = nil
        service.searches.forget()
        miss = nil
        hasResults = false
        back = .start
        step = .start
    }

    #if DEBUG
    /// A screenshot opens on the asked page.
    private func pose() {
        switch Showcase.nutritionPage {
        case "supplements/add/results":
            query = "Magnesium"
            show(ShowcaseSupplementScan.finding, asList: true)
        case "supplements/add/searching":
            query = "Magnesium Bisglycinate, Example Nutrition"
            hunt = SupplementHunt(ShowcaseSupplementScan.lookup)
            step = .hunting
        case "supplements/add/notfound":
            query = "Magnesium Bisglycinate"
            missed(.unknown)
        default: show(ShowcaseSupplementScan.finding)
        }
    }
    #endif

    private func leave() {
        switch step {
        case .start, .turnOver: back = .start
        case .results, .notFound, .product: back = step
        case .reading, .searching, .hunting, .added: break
        }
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
