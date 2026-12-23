import Foundation

/// The nutrition coach's launch switch. Off for everybody until the owner says so, except for an account the server names (the
/// owner's own, for the trial of 2026-12-23): the app asks once per sign-in and remembers the answer on this phone. This hides the
/// feature; what protects it is the function itself (signed-in members only, its own list, its own limits).
enum CoachFeature {
    static let launched = false
    private static let key = "fa.coach.open"

    /// The server opened it for the member signed in on this phone.
    static var isOpenForMember: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static var isOn: Bool {
        #if DEBUG
        return launched || isOpenForMember || Showcase.isOn
        #else
        return launched || isOpenForMember
        #endif
    }

    private static let offerKey = "fa.orbi.offered"

    /// Orbi is theirs once they accept, and they have not answered yet: the way in shows the page.
    static var offersOrbi: Bool {
        get { UserDefaults.standard.bool(forKey: offerKey) }
        set { UserDefaults.standard.set(newValue, forKey: offerKey) }
    }

    /// Their answer, at once: a yes opens Orbi, anything else leaves the check-in talk.
    static func orbiAnswered(_ yes: Bool) {
        isOpenForMember = yes
        offersOrbi = false
    }

    /// No answer leaves things as they are.
    static func refresh(_ backend: any FunctionAlpsBackend) async {
        guard !launched, let door = try? await backend.coachDoor() else { return }
        isOpenForMember = door.open
        guard !door.open, door.choice == true else { offersOrbi = false; return }
        do {
            let row = try await backend.orbiConsent(locale: ConsentLogic.locale())
            offersOrbi = door.offers(row)
        } catch {
            Log.data.error("orbi.offer: \(String(describing: error), privacy: .public)")
        }
    }
}
