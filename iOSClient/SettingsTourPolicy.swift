import CoreGraphics
import Foundation

// The Settings Tour: a short tour over Settings itself, a card for each thing that is easy to miss there (Noah, 2026-12-28, of the
// mockup next/tour-080: "Everyone should get the settings tour offer, and it should be at the top next to the search bar … If someone
// skipped the setup, one extra card listing what they skipped"; docs/first-run-walkthrough-plan.md, "The tour of Settings, for 0.8").
// The rules, pure: who is offered it and when, its cards on this device and this Mac, what each lights, where the card stands, and
// every word. A card points at a row that is there: one about something this Mac or this device lacks is left out, never said wrong.
//
// It costs nothing at rest. One stored number is read as Settings opens; the cards are made when the tour is asked for; no timer runs,
// nothing moves while a card is read, and nothing of it goes to the Mac.
//
// Foundation and CoreGraphics, with SettingsMenus, SettingsFavorites, SetupPolicy and TourPolicy, whose card this is; so
// Tests/checks/settings-tour plays it. SettingsTourOverlay draws it, HostSettingsPanel runs it.

/// One card. `allCases` is the tour's order: the first screen, then the menus in theirs.
enum SettingsTourTopic: String, CaseIterable, Equatable {
    case favorites, calls, keyRow, laptop, clipboard, games, files, unlock, away, skipped

    /// The menu whose page it is on; nil, Settings' first screen.
    var page: SettingsMenus.Page? {
        switch self {
        case .favorites: return nil
        case .calls: return .sound
        case .keyRow: return .bar
        case .laptop, .clipboard: return .keyboard
        case .games: return .controllers
        case .files: return .files
        case .unlock, .away: return .connection
        case .skipped: return .about
        }
    }
}

/// What a card lights: a group of rows, or one row.
enum SettingsTourTarget: Hashable {
    case row(SettingsMenus.Row)
    case setting(SettingsMenus.Setting)
}

/// What the cards and their words go by.
struct SettingsTourFacts: Equatable {
    /// What Settings shows here now.
    var here = SettingsMenus.Here()
    /// What this Mac takes and gives, as the tour of the stream screen has it.
    var mac = TourMac()
    /// How this device knows its owner ("Face ID", "Touch ID"); nil without either.
    var unlockName: String? = nil
    /// Unlock with Face ID and Laptop Keyboard are on already.
    var unlockOn = false
    var laptopOn = false
    /// The first-time setup's questions passed with Not Now (SetupSkips).
    var skipped: [SetupPage] = []
}

/// The tour on screen: its cards, as they were when it began, and the one showing.
struct SettingsTourRun: Equatable {
    let steps: [SettingsTourTopic]
    private(set) var index = 0

    /// `at`: the card it begins with, where it is among them.
    init?(_ steps: [SettingsTourTopic], at start: SettingsTourTopic? = nil) {
        guard !steps.isEmpty else { return nil }
        self.steps = steps
        index = start.flatMap(steps.firstIndex(of:)) ?? 0
    }

    var at: SettingsTourTopic { steps[index] }
    var count: Int { steps.count }
    var isLast: Bool { index == steps.count - 1 }
    /// The next card, the one before; nil past either end.
    var next: SettingsTourRun? { moved(1) }
    var back: SettingsTourRun? { moved(-1) }

    private func moved(_ by: Int) -> SettingsTourRun? {
        guard steps.indices.contains(index + by) else { return nil }
        var run = self
        run.index += by
        return run
    }
}

enum SettingsTourPolicy {
    // MARK: The offer

    /// What is kept of it (UserDefaults, this device's own): nothing, then `offered` as the offer first shows, `taken` once the tour ran.
    static let key = "Sill.settingsTour"
    static let offered = 1
    static let taken = 2

    /// Whether Settings, opening now, has the offer at the top of its first screen: once on every device, one that has used Sill for
    /// long and one that is new alike. Decided as Settings opens and never while it is open, so nothing comes in over the rows: not
    /// while the Mac's settings are still on their way (`settled`), not where Settings opens at a row on a page, not after the tour was
    /// taken from About and Help, and not while the first-time setup waits for the next opening (`setup`, SetupPolicy.key's).
    static func offers(stored: Int?, setup: Int?, settled: Bool, firstScreen: Bool) -> Bool {
        (stored ?? 0) < offered && setup != SetupPolicy.later && settled && firstScreen
    }

    /// A Mac that has sent no settings by now sends none: Settings itself waits as long before it says so (HostSettingsPanel.olderMac).
    static let macAnswers = 2.0
    static func settled(macSettings: Bool, connectedFor: Double?) -> Bool { macSettings || (connectedFor ?? 0) >= macAnswers }

    /// What is kept after `event`, never less than what was.
    enum Event { case shown, started }
    static func kept(_ stored: Int?, after event: Event) -> Int { max(stored ?? 0, event == .shown ? offered : taken) }

    /// A screen this low (an iPhone on its side, the closed Duo on its side) shows a few rows at a time: the offer is one line there, its
    /// question and its two buttons, so that the rows under it are in sight. The very height below which a tour's card is a wide one.
    static let low: CGFloat = 520
    static func oneLine(height: CGFloat) -> Bool { height < low }

    // MARK: The cards

    /// The cards here, in order.
    static func steps(_ f: SettingsTourFacts) -> [SettingsTourTopic] {
        let unlocks = f.here.unlock && f.unlockName != nil
        return SettingsTourTopic.allCases.filter { topic in
            switch topic {
            case .favorites, .keyRow: return true
            case .calls: return f.mac.camera || f.mac.microphone
            case .laptop: return f.here.duo
            case .clipboard: return !f.here.duo && f.here.clipboard
            case .games: return f.mac.games
            case .files: return f.mac.getFiles && f.here.getFiles
            case .unlock: return unlocks
            case .away: return !unlocks && f.here.macSettings && f.here.awayFromHome
            case .skipped: return f.here.setup && !questions(f).isEmpty
            }
        }
    }

    /// The questions passed over that Settings has a row for here, in the setup's order.
    static func questions(_ f: SettingsTourFacts) -> [SetupPage] {
        SetupSkips.questions.filter { page in
            guard f.skipped.contains(page) else { return false }
            switch page {
            case .touch: return f.here.touchMode
            case .keyboard: return true
            case .sound: return f.here.macHasSound
            case .desktop: return f.here.macSettings && f.here.virtualDesktop
            case .icon: return f.here.appIcon
            case .camera: return f.here.aroundCamera
            case .welcome, .find: return false
            }
        }
    }

    /// What a card lights, the most important first: on a low screen, where not all of it leaves the card its room, the first alone.
    static func targets(_ topic: SettingsTourTopic, _ f: SettingsTourFacts) -> [SettingsTourTarget] {
        switch topic {
        case .favorites: return [.row(.favorites)]
        case .calls: return (f.mac.camera ? [.row(.camera)] : []) + (f.mac.microphone ? [.row(.microphone)] : [])
        case .keyRow: return [.row(.keyRow)]
        case .laptop: return [.row(.laptopKeys)]
        case .clipboard: return [.row(.clipboard)]
        case .games: return [.row(.gameController)]
        case .files: return [.row(.getFiles)] + (f.here.syncFolder ? [.row(.syncFolder)] : [])
        case .unlock: return [.row(.unlock)]
        case .away: return [.row(.awayFromHome)]
        case .skipped: return [.setting(.setUpAgain)]
        }
    }

    // MARK: Where the card stands

    /// The part of the screen the card has: the page the lit rows are on (the whole screen where Settings is one list), from under the
    /// status bar to above the home indicator, the margins taken off. In the stream screen's space, left to right.
    struct Room: Equatable {
        var x: CGFloat
        var width: CGFloat
        var top: CGFloat
        var bottom: CGFloat
        /// The iPhone Duo's fold across the screen, half folded like a laptop: no card lies over it where there is room under it.
        var bend: CGRect?

        init(page: CGRect, bottomInset: CGFloat, bend: CGRect? = nil) {
            self.bend = bend
            x = page.minX + TourPolicy.margin
            width = max(0, page.width - 2 * TourPolicy.margin)
            top = page.minY + TourPolicy.margin
            bottom = max(top, page.maxY - max(TourPolicy.margin, bottomInset))
        }
    }

    /// The least room a card is left under what it lights: its title, a sentence and its buttons.
    static let least: CGFloat = 176
    /// Less than this on either side, and the card goes over the rows.
    static let none: CGFloat = 120
    /// What stays of a lit part that has to be cut: a row.
    static let row: CGFloat = 52
    /// A group's own room under its last line, which is not lit.
    static let under: CGFloat = 8

    static func width(_ room: Room, height: CGFloat, accessibilityText: Bool) -> CGFloat {
        min(room.width, accessibilityText ? 560 : height < low ? 480 : 360)
    }

    /// The lit part, from its rows as they stand on the screen, in the targets' order. All of them where the card has room over or under
    /// them; else those from the first that leave it `least` under them, the first of them cut where even that does not.
    static func lit(_ rows: [CGRect], room: Room) -> CGRect? {
        let rows = rows.filter { !$0.isNull && $0.height > 0 && $0.width > 0 }
        guard let first = rows.first else { return nil }
        let all = rows.dropFirst().reduce(first) { $0.union($1) }
        let lowest = room.bottom - TourPolicy.gap - least
        if all.maxY <= lowest || all.minY - TourPolicy.gap - room.top >= least { return all }
        var lit = first
        for next in rows.dropFirst() {
            guard lit.union(next).maxY <= lowest else { break }
            lit = lit.union(next)
        }
        if lit.maxY > lowest { lit.size.height = max(min(row, lit.height), lowest - lit.minY) }
        return lit
    }

    /// The card: `gap` under what is lit, or over it where only there is room for all of it or there is more; its middle on the lit
    /// part's as far as its room lets it; no taller than there is room, its words scrolling. Nothing lit (its rows went meanwhile): in the middle.
    static func place(card: CGSize, lit: CGRect?, room: Room) -> TourPlacement {
        let w = min(card.width, room.width), h = max(0, card.height), tall = room.bottom - room.top
        let middle = lit?.midX ?? room.x + room.width / 2
        let x = min(max(middle - w / 2, room.x), room.x + room.width - w)
        guard let lit else {
            let height = min(h, tall)
            return TourPlacement(card: CGRect(x: x, y: room.top + (tall - height) / 2, width: w, height: height), tail: nil)
        }
        let below = room.bottom - lit.maxY - TourPolicy.gap, above = lit.minY - TourPolicy.gap - room.top
        guard max(below, above) >= none else {
            let height = min(h, tall)
            return TourPlacement(card: CGRect(x: x, y: room.bottom - height, width: w, height: height), tail: nil, coversTargets: true)
        }
        let tip = w < 2 * TourPolicy.tailCorner ? x + w / 2 : min(max(middle, x + TourPolicy.tailCorner), x + w - TourPolicy.tailCorner)
        if h <= below || below >= above {
            let from = lit.maxY + TourPolicy.gap
            if let bend = room.bend, from < bend.maxY, from + min(h, below) > bend.minY, room.bottom - bend.maxY - TourPolicy.gap >= min(h, least) {
                let y = max(from, bend.maxY + TourPolicy.gap)
                return TourPlacement(card: CGRect(x: x, y: y, width: w, height: min(h, room.bottom - y)), tail: nil)
            }
            return TourPlacement(card: CGRect(x: x, y: lit.maxY + TourPolicy.gap, width: w, height: min(h, below)), tail: TourTail(edge: .up, x: tip))
        }
        let height = min(h, above)
        return TourPlacement(card: CGRect(x: x, y: lit.minY - TourPolicy.gap - height, width: w, height: height), tail: TourTail(edge: .down, x: tip))
    }

    /// The room kept under a page's rows while the tour is on it, so the last of them can go up and leave the card its place. It stays
    /// until the page is left, so that nothing on it jumps as the tour ends.
    static func roomUnder(height: CGFloat) -> CGFloat { min(400, max(0, height) * 0.55) }
    /// Where in its list a lit row is scrolled to: near the top, a little of what is over it in sight.
    static let anchor: CGFloat = 0.1

    // MARK: The words

    static func copy(_ topic: SettingsTourTopic, _ f: SettingsTourFacts, mac: String, device: String, voiceOver: Bool) -> TourCopy {
        let mac = TourPolicy.named(mac)
        let hint = topic.page.map { String(localized: "On the page \($0.title).") } ?? String(localized: "On the first page of Settings.")
        func card(_ title: String, _ rows: [TourRow]) -> TourCopy { TourCopy(title: title, subtitle: nil, rows: rows, hint: hint) }
        func row(_ symbol: String, _ sentence: String) -> TourRow { TourPolicy.marked(symbol, sentence) }
        switch topic {
        case .favorites:
            return card(String(localized: "Keep Your Favorites Up Front"), [
                row("star", String(localized: "**Add a Favorite** puts any setting right here, so you don’t have to go looking for it.")),
                row("magnifyingglass", String(localized: "**Search settings**, at the top, finds everything else.")),
            ])
        case .calls:
            let rows: [TourRow]
            switch (f.mac.camera, f.mac.microphone) {
            case (true, false):
                rows = [row("video", String(localized: "**Share Camera** lets FaceTime, Zoom and other apps on \(mac) use this \(device)’s camera.")),
                        row("checkmark", String(localized: "In the app on your Mac, choose **Sill Camera**."))]
            case (false, true):
                rows = [row("mic", String(localized: "**Share Microphone** lets FaceTime, Zoom and other apps on \(mac) use this \(device)’s microphone.")),
                        row("checkmark", String(localized: "In the app on your Mac, choose **Sill Microphone**."))]
            default:
                rows = [row("video", String(localized: "**Share Camera** and **Share Microphone** let FaceTime, Zoom and other apps on \(mac) use this \(device)’s.")),
                        row("checkmark", String(localized: "In the app on your Mac, choose **Sill Camera** and **Sill Microphone**."))]
            }
            return card(String(localized: "Take Calls With This \(device)"), rows)
        case .keyRow:
            return card(String(localized: "Make the Key Row Yours"), [
                row("keyboard", String(localized: "**Key Row** changes the keys you see above the trackpad: which ones, in what order and how wide.")),
            ] + (f.mac.runsKeys ? [row("square.stack.3d.up", String(localized: "Some keys run your shortcuts on \(mac), move its windows or switch its speakers."))] : []))
        case .laptop:
            return card(String(localized: "Fold It Like a Laptop"), [
                row("laptopcomputer", String(localized: "**Laptop Keyboard** turns the lower half into Mac keys and a trackpad when your iPhone is folded like a laptop.")),
                row("plus", f.laptopOn
                    ? String(localized: "It’s on. Under it are **Controls in the Crease**, **Use When Open Flat** and **Swipe to Type**.")
                    : String(localized: "Turn it on and you’ll see more: **Controls in the Crease**, **Use When Open Flat** and **Swipe to Type**.")),
            ])
        case .clipboard:
            return card(String(localized: "Copy There, Paste Here"), [
                row("doc.on.clipboard", String(localized: "With **Share Clipboard** on, what you copy on \(mac) is ready to paste on this \(device).")),
                row("hand.tap", voiceOver
                    ? String(localized: "To go the other way, copy something here, choose **Paste**, then press ⌘V on your Mac.")
                    : String(localized: "To go the other way, copy something here, tap **Paste**, then press ⌘V on your Mac.")),
            ])
        case .games:
            return card(String(localized: "Play Your Mac’s Games"), [
                row("gamecontroller", String(localized: "**Game Controller**: connect one to this \(device) and play on \(mac).")),
                row("dpad", String(localized: "**Touch Controller** puts the sticks and buttons on your screen when you don’t have one with you.")),
            ])
        case .files:
            return card(String(localized: "Get Files From Your Mac"), [
                row("square.and.arrow.down", String(localized: "**Get Files**: pick them on \(mac) and they’re saved on this \(device).")),
            ] + (f.here.syncFolder ? [row("folder", String(localized: "**Sync the Sill Folder** keeps one folder the same on both."))] : []))
        case .unlock:
            let name = f.unlockName ?? ""
            return card(String(localized: "Unlock Your Mac With \(name)"), [
                row(name == "Touch ID" ? "touchid" : "faceid", f.unlockOn
                    ? String(localized: "When \(mac) is locked, you can unlock it from here with **\(name)**.")
                    : String(localized: "Turn this on, and when \(mac) is locked you can unlock it from here with **\(name)**.")),
            ] + (f.here.macSettings && f.here.awayFromHome
                 ? [row("globe", String(localized: "**Away from home**, higher up on this page, says how this \(device) reaches \(mac) when you’re out."))] : []))
        case .away:
            return card(String(localized: "Use Your Mac From Anywhere"), [
                row("globe", String(localized: "**Away from home** says how this \(device) reaches \(mac) when you’re out.")),
            ])
        case .skipped:
            let skipped = questions(f)
            var rows: [TourRow] = []
            if skipped.contains(.touch) { rows.append(row("hand.tap", String(localized: "**Touch Mode**: touch what you see, or use the picture as a trackpad."))) }
            if skipped.contains(.keyboard) { rows.append(row("keyboard", String(localized: "**Keyboard for Text Fields**: have the keyboard come up by itself."))) }
            if skipped.contains(.sound) { rows.append(row("speaker.slash", String(localized: "**Mute**: keep your Mac’s sound off this \(device)."))) }
            if skipped.contains(.desktop) { rows.append(row("rectangle.dashed", String(localized: "**Virtual Desktop**: an extra desktop, sized for this \(device)."))) }
            // The two looks are one line.
            switch (skipped.contains(.icon), skipped.contains(.camera)) {
            case (true, true): rows.append(row("app.badge", String(localized: "**App Icon** and **Around the Camera**: pick the ones you like.")))
            case (true, false): rows.append(row("app.badge", String(localized: "**App Icon**: pick the one you like.")))
            case (false, true): rows.append(row("camera", String(localized: "**Around the Camera**: pick the one you like.")))
            case (false, false): break
            }
            return card(String(localized: "The Questions You Skipped"), rows)
        }
    }

    enum Copy {
        /// The offer: its question, what it is, its two buttons.
        static var question: String { String(localized: "Want a quick tour of Settings?") }
        static var offer: String { String(localized: "It points out the good stuff that’s easy to miss. You can always find it later in About and Help.") }
        static var notNow: String { SetupCopy.notNow }
        static var showMe: String { String(localized: "Show Me") }
        /// Settings › About and Help, the row's hint (its name is TourPolicy.settingsTourTitle).
        static func hint(device: String) -> String { String(localized: "Shows what’s in Settings on this \(device).") }
        /// Skip's hint, and the last card's button for who skipped the setup.
        static var skipHint: String { String(localized: "Ends the tour. Settings Tour in About and Help shows it again.") }
        static var setUp: String { String(localized: "Set Up Sill") }
        static func setUpHint(device: String) -> String { SetupCopy.settingsHint(device: device) }
    }
}
