import SwiftUI
import UIKit
import UserNotifications
import UserNotificationsUI

/// The card the phone opens when a notification is held. It talks to nobody: the words come with the notification, the supplements from the shelf
/// the widgets read, and a tick goes back there. The app writes it the next time it is opened.
@objc(NoteCardController)
final class NoteCardController: UIViewController, @preconcurrency UNNotificationContentExtension {
    private var host: UIHostingController<NoteCardView>?
    private var card: NoteCard?
    private var moment: OrbiWidgetState.PillMoment?
    private var day = ""

    func didReceive(_ notification: UNNotification) {
        let content = notification.request.content, info = content.userInfo
        let clock = Calendar.current.dateComponents([.hour, .minute], from: notification.date)
        moment = (info["moment"] as? String).flatMap(OrbiWidgetState.PillMoment.init(rawValue:))
        day = info["day"] as? String ?? ""
        card = NoteCard(title: content.title, words: content.body, ground: OrbiGround.at((clock.hour ?? 12) * 60 + (clock.minute ?? 0)), pills: names())
        show()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The notification often comes before the card has a width: it is drawn here then (a white, empty card in build 123).
        if host.map({ abs($0.rootView.width - view.bounds.width) > 0.5 }) ?? true { show() }
    }

    /// The names stay behind the lock.
    private func names() -> [OrbiWidgetState.Pill] {
        guard let moment, !day.isEmpty, OrbiShelf.isUnlocked() else { return [] }
        return OrbiShelf.shared.load()?.pills(on: day, at: moment) ?? []
    }

    private func tick(_ pill: OrbiWidgetState.Pill) {
        guard var state = OrbiShelf.shared.load() else { return }
        state.tick(pill.row, done: !pill.taken, day: day)
        OrbiShelf.shared.save(state)
        OrbiShelf.refreshWidgets()
        card?.pills = names()
        show()
    }

    private func show() {
        guard let card, view.bounds.width > 0 else { return }
        let root = NoteCardView(card: card, width: view.bounds.width) { [weak self] in self?.tick($0) }
        if let host {
            host.rootView = root
        } else {
            let new = UIHostingController(rootView: root)
            new.safeAreaRegions = []
            new.view.backgroundColor = .clear
            addChild(new)
            view.addSubview(new.view)
            new.didMove(toParent: self)
            host = new
        }
        guard let host else { return }
        let size = host.sizeThatFits(in: CGSize(width: view.bounds.width, height: 2000))
        host.view.frame = CGRect(origin: .zero, size: CGSize(width: view.bounds.width, height: size.height))
        if abs(preferredContentSize.height - size.height) > 0.5 { preferredContentSize = CGSize(width: view.bounds.width, height: size.height) }
    }
}
