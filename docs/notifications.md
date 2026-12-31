# Notifications

Approved by the owner on 2026-12-31 (design page "Orbi, the notifications"): the words, the rhythm, and **always Orbi**: no other drawing. A touch leads exactly where the notification says.

- **Families and buttons**: `Core/Notifications/NotificationButtons.swift` (`NoteFamily`, `NoteButton`). The server's families are its `type`. A new family goes into `project.yml` too (`UNNotificationExtensionCategory`; a test holds the two together).
- **When**: `NotificationPlanner` (pure), then `NotificationRhythm.calm`: three a day of Orbi's own, the evening first; one question about a meal a day; meal reminders rest after three days without the app. Supplements, workouts, the track and what a person sent are not counted.
- **Sound**: only what the member chose an hour for, and what a person sent. The others are `.passive`.
- **Picture**: `NotificationPicture`, Orbi alone with nothing behind him (owner, 2026-12-31). On the left Apple draws the app icon, which must be filled: it is white, and the phone's own ground in dark. **Held**: the `FunctionAlpsNoteCard` extension draws `NoteCardView`. Supplement names show there only while the phone is unlocked (`OrbiShelf.isUnlocked`), and can be ticked; the app writes the tick when it opens.
- **Permission**: Orbi asks first (`NotificationOffer`), twice at most.
- **From the clinic**: `push-send` writes the words itself, by kind and language (`words.ts`). The row's text never leaves.

| Touch | Opens |
|---|---|
| A meal, "Take a photo" | the Food page with the camera open |
| "Talk to Orbi" | Orbi, listening |
| After a meal | that meal's "How did it go?" |
| Supplements | that moment's list |
| Workout | that workout |
| Message, plan, report, meal question | the row's route |

Not done: appointments, results and documents are written by database triggers as already delivered, so the phone is never told. That needs a migration on the shared database. Pushes carry no small picture (that needs a service extension); their held card is the same.
