import Foundation
import Observation
import PhotosUI
import SwiftUI
import UIKit

enum MenuWords {
    /// Why a dish fits the day. A code this build does not know says nothing.
    static func mark(_ code: String) -> String? {
        switch code {
        case "protein": String(localized: "menu.mark.protein", defaultValue: "good protein")
        case "vegetables": String(localized: "menu.mark.vegetables", defaultValue: "plenty of vegetables")
        case "carbs_before": String(localized: "menu.mark.carbsBefore", defaultValue: "carbs before your training")
        case "carbs_after": String(localized: "menu.mark.carbsAfter", defaultValue: "carbs after your training")
        case "light_evening": String(localized: "menu.mark.light", defaultValue: "light for the evening")
        case "rich": String(localized: "menu.mark.rich", defaultValue: "rich")
        case "fried": String(localized: "menu.mark.fried", defaultValue: "fried")
        default: nil
        }
    }

    /// "Good protein, plenty of vegetables"
    static func line(_ dish: MenuScan.Dish) -> String? {
        let words = dish.marks.compactMap(mark).joined(separator: ", ")
        guard let first = words.first else { return nil }
        return first.uppercased() + words.dropFirst()
    }

    // A dish that may hold something the member avoids stands apart, whatever its fit.
    static func fitting(_ dishes: [MenuScan.Dish]) -> [MenuScan.Dish] {
        dishes.filter { $0.fit == .best && !$0.avoid } + dishes.filter { $0.fit == .good && !$0.avoid }
    }

    static func others(_ dishes: [MenuScan.Dish]) -> [MenuScan.Dish] { dishes.filter { $0.fit == .other && !$0.avoid } }
    static func toAsk(_ dishes: [MenuScan.Dish]) -> [MenuScan.Dish] { dishes.filter(\.avoid) }
}

/// One photographed menu: chosen, read, answered. The photo is sent once and lives only on this page.
@MainActor
@Observable
final class LifeMenuModel {
    enum Phase: Equatable {
        case ask, reading
        case read(MenuScan)
        case problem(Problem)
    }

    enum Problem: Equatable {
        case consent, aiOff, dailyLimit, unreadable
        case failed(String)
    }

    private(set) var phase: Phase = .ask
    private(set) var photo: UIImage?
    var chosen: String?
    var showCamera = false
    var showLibrary = false
    var libraryItem: PhotosPickerItem?
    private(set) var cameraOff = false
    private var jpeg: Data?
    /// The camera's shot waits for its cover to be gone.
    private var shot: UIImage?

    private let service: FoodLifeService
    private let auth: AuthService

    init(service: FoodLifeService, auth: AuthService) {
        self.service = service
        self.auth = auth
    }

    /// The camera where it can be used; a refused permission is said on the page.
    func openCamera() {
        switch CameraAccess.current {
        case .ready: cameraOff = false; showCamera = true
        case .denied: cameraOff = true
        case .unavailable: showLibrary = true
        }
    }

    func took(_ image: UIImage) { shot = image }

    func cameraClosed() async {
        guard let image = shot else { return }
        shot = nil
        await read(image)
    }

    func picked() async {
        guard let item = libraryItem else { return }
        libraryItem = nil
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            phase = .problem(.unreadable)
            return
        }
        await read(image)
    }

    private func read(_ image: UIImage) async {
        guard let small = MealImage.jpeg(image) else { phase = .problem(.unreadable); return }
        jpeg = small
        photo = UIImage(data: small)
        await scan()
    }

    /// Reads the photo already taken, also after a failed try.
    func scan() async {
        guard let jpeg, phase != .reading else { return }
        phase = .reading
        chosen = nil
        do {
            let scan = try await service.scanMenu(jpeg)
            phase = scan.dishes.isEmpty ? .problem(.unreadable) : .read(scan)
            chosen = MenuWords.fitting(scan.dishes).first?.id
        } catch let error as FoodLifeError {
            phase = .problem(Self.problem(error))
        } catch {
            let app = Kitchen.appError(error)
            Log.error(app, in: Log.data, context: "menu.scan")
            if case .unauthorized = app { await auth.handleUnauthorized() }
            phase = .problem(.failed(app.userMessage))
        }
    }

    func startAgain() {
        phase = .ask
        photo = nil
        jpeg = nil
        chosen = nil
    }

    private static func problem(_ error: FoodLifeError) -> Problem {
        switch error {
        case .consentRequired: .consent
        case .aiOff: .aiOff
        case .dailyLimit: .dailyLimit
        case .unreadable: .unreadable
        }
    }

    #if DEBUG
    /// The screenshot build answers a menu without a camera.
    func showSample() async {
        guard phase == .ask else { return }
        if let scan = try? await service.scanMenu(Data()) {
            phase = .read(scan)
            chosen = MenuWords.fitting(scan.dishes).first?.id
        }
    }
    #endif
}
