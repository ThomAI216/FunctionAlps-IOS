import SwiftUI

/// The entrance (owner, 2027-01-01): a private beta. Look at a few screens without any data, or come in with a code. Members sign in as before.
struct EntranceView: View {
    enum Place: Equatable { case door, code, demo(Int), signIn }

    @Environment(AppDependencies.self) private var dependencies
    @State private var place: Place
    @State private var code = ""
    @State private var refusal: String?
    @State private var busy = false

    private let known: Bool

    /// A phone somebody already came in with goes straight to the sign-in page.
    init(known: Bool, place: Place? = nil) {
        self.known = known
        _place = State(initialValue: place ?? (known ? .signIn : .door))
    }

    private let night = LivingPage.home(hour: 7)

    var body: some View {
        Group {
            switch place {
            case .door: door
            case .code: typing
            case .demo(let n): EntranceDemo(index: n, onNext: { place = n + 1 < EntranceDemo.count ? .demo(n + 1) : .code }, onClose: { place = .door })
            case .signIn:
                LoginView().overlay(alignment: .topLeading) {
                    // Somebody who came from the door can go back to it.
                    if !known {
                        Button { place = .door } label: {
                            Image(systemName: "chevron.left").font(.system(size: 18, weight: .medium)).foregroundStyle(.primary)
                                .frame(width: 44, height: 44).background(.thinMaterial, in: Circle()).contentShape(Circle())
                        }
                        .buttonStyle(.plain).padding(.leading, 14)
                        .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
                    }
                }
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.3), value: place)
    }

    private var door: some View {
        EntrancePage(page: night, woven: 0, weavesAlone: true, large: true) {
            EntranceTitle(text: String(localized: "entrance.door.title", defaultValue: "A private beta app."),
                          line: String(localized: "entrance.door.line", defaultValue: "Look at a few screens, or come in with your code."))
        } foot: {
            FuelButton(title: String(localized: "entrance.door.code", defaultValue: "I have a code"), onDeep: true, tone: .home) { place = .code }
            EntranceLink(title: String(localized: "entrance.door.demo", defaultValue: "See the demo")) { place = .demo(0) }
            EntranceLink(title: String(localized: "entrance.door.member", defaultValue: "I already have an account")) { place = .signIn }
        }
        .background { EntranceMountain(page: night) }
    }

    private var typing: some View {
        EntrancePage(page: night, woven: 0, large: true, onBack: { place = .door }) {
            EntranceCodeField(code: $code, refusal: refusal, busy: busy) { Task { await enter() } }
        } foot: { EmptyView() }
        .background { EntranceMountain(page: night) }
    }

    private func enter() async {
        guard !busy, EntranceLogic.looksWhole(code) else { return }
        busy = true
        defer { busy = false }
        do {
            let answer = try await dependencies.entrance.check(code)
            refusal = answer.refusal.map(EntranceLogic.words)
            if answer.ok { place = .signIn }
        } catch {
            refusal = String(localized: "entrance.code.offline", defaultValue: "I can't reach the server. Try again in a moment.")
        }
    }
}

/// A new account without a code: the door again, inside. Also where a code refused at the last moment says why.
struct EntranceInside: View {
    var refused: AccessCodeAnswer.Refusal?
    let onIn: () -> Void
    @Environment(AppDependencies.self) private var dependencies
    @State private var code = ""
    @State private var refusal: String?
    @State private var busy = false

    var body: some View {
        let night = LivingPage.home(hour: 7)
        EntrancePage(page: night, woven: 0, large: true) {
            EntranceCodeField(code: $code, refusal: refusal ?? refused.map(EntranceLogic.words), busy: busy) { Task { await enter() } }
        } foot: {
            EntranceLink(title: String(localized: "profile.signOut", defaultValue: "Sign out")) { Task { await dependencies.auth.signOut() } }
        }
        .background { EntranceMountain(page: night) }
    }

    private func enter() async {
        guard !busy, EntranceLogic.looksWhole(code) else { return }
        busy = true
        defer { busy = false }
        do {
            let answer = try await dependencies.entrance.redeem(code)
            refusal = answer.refusal.map(EntranceLogic.words)
            if answer.ok { onIn() }
        } catch {
            refusal = String(localized: "entrance.code.offline", defaultValue: "I can't reach the server. Try again in a moment.")
        }
    }
}
