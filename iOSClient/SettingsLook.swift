import Foundation

/// How Settings' first screen and its pages' headers look: the test build's (`current`) and three others, made for Noah to
/// choose from (2026-12-22, of Settings on his iPhone Duo's cover: "Look is cluttered and looks worse than the old UI").
/// Every row, control, footnote and menu is the same in all four, and so is what each page holds (SettingsMenus); a look only
/// says what the first screen shows of them, and how a page's header is laid out.
///
/// His pick is one line, `standard`. Until then DEBUG `-SillSettingsLook current|a|b|c` shows one for a run. When he has
/// picked, the others go, with their cases here.
///
/// Pure (Foundation), so Tests/checks/settings-look compiles it with SettingsMenus.swift.
enum SettingsLook: String, CaseIterable, Sendable {
    /// The test build's: each menu two or three lines, its name over what it holds, under a heading; the card's two
    /// footnotes; Full Screen its own card with its footnote.
    case current
    /// The old page's rows: one line a menu, its name and an arrow, no heading and no summaries; the card and Full Screen
    /// with the footnotes the old page had under them.
    case a
    /// The old page's rows, lighter: the four everyday controls in one card with one footnote, the menus one line each in
    /// four small cards by what they are about.
    case b
    /// Everything on one screen: the four everyday controls as in `b`, and the menus as the stream screen's own buttons, a
    /// symbol over a short name.
    case c

    /// The look Sill has. Noah's pick goes here.
    static let standard: SettingsLook = .current

    /// The look this run shows: `standard`, or DEBUG's `-SillSettingsLook`.
    static let shown: SettingsLook = {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillSettingsLook"), let look = SettingsLook(rawValue: raw) { return look }
        #endif
        return standard
    }()

    // MARK: - The first screen

    /// "More Settings" over the menus.
    var heading: Bool { self == .current }
    /// What a menu's page holds, in a line under its name.
    var summaries: Bool { self == .current }
    /// Full Screen the last row of the everyday card, not a card of its own with its own footnote.
    var fullScreenInCard: Bool { self == .b || self == .c }

    /// The words under Quality, Resolution and Frame Rate, in order. The away note (which of the Mac's two qualities these
    /// rows set) shows in every look whenever there is one: it changes what the rows do.
    enum Note: Equatable, Sendable {
        /// What Quality counts, what its top choices need and what this device shows.
        case quality
        /// Only what matters for what is chosen now (`qualityNow`), then that every device gets it.
        case now
        /// "Applies to every device streaming from ‹Mac›. The stream restarts for a moment."
        case applies
    }
    var notes: [Note] {
        switch self {
        case .current: return [.quality, .applies]
        case .a: return [.quality]
        case .b, .c: return [.now]
        }
    }

    /// The menus' cards: one for all, or (`b`) four, in the menus' own order: what you see and hear, what you touch and type,
    /// what goes back and forth, and Sill itself. A menu that does not show here leaves its card shorter, a card with none
    /// goes.
    func cards(_ menus: [SettingsMenus.Page]) -> [[SettingsMenus.Page]] {
        guard self == .b else { return menus.isEmpty ? [] : [menus] }
        return Self.subjects.map { subject in menus.filter(subject.contains) }.filter { !$0.isEmpty }
    }
    static let subjects: [[SettingsMenus.Page]] = [[.picture, .sound], [.touch, .keyboard, .controllers, .pencil],
                                                   [.files, .recording], [.connection, .look, .about]]

    /// The menus as buttons (`c`), while the text is no larger than the names under them can take; larger, one line each.
    func buttons(largeType: Bool) -> Bool { self == .c && !largeType }

    // MARK: - A page's header

    /// The way back and the page's name on one line, the name where the first screen has the Mac's; else the way back on a
    /// line of its own ("‹ Settings") with the name under it.
    var titleBesideBack: Bool { self == .b || self == .c }

    // MARK: - Words

    /// Under the everyday card in `b` and `c`: only what matters for what is chosen now. `fps`, the rate chosen; `fastLink`,
    /// the quality chosen needs the cable or very fast Wi-Fi (`fastLinkNote`, its words); `shows`, what this device shows
    /// where that is less than the rate chosen (`showsNote`, its words).
    static func qualityNow(fps: Int, fastLink: Bool, fastLinkNote: String, showsNote: String?, applies: String) -> String {
        var parts: [String] = []
        if fps > 60, showsNote == nil { parts.append("At \(fps) fps the stream gets twice Quality’s rate.") }
        if fastLink { parts.append(fastLinkNote) }
        if let showsNote { parts.append(showsNote) }
        return (parts + [applies]).joined(separator: " ")
    }
}

extension SettingsMenus.Page {
    /// The name under a menu's button (`SettingsLook.c`): one word, the page's own first or plainest.
    var shortTitle: String {
        switch self {
        case .picture: return "Picture"
        case .sound: return "Sound"
        case .touch: return "Touch"
        case .keyboard: return "Keyboard"
        case .controllers: return "Controllers"
        case .pencil: return "Pencil"
        case .files: return "Files"
        case .recording: return "Recording"
        case .connection: return "Connection"
        case .look: return "Look"
        case .about: return "Help"
        }
    }

    /// The symbol over it (SF Symbols, all in iOS 17).
    var symbol: String {
        switch self {
        case .picture: return "display"
        case .sound: return "speaker.wave.2"
        case .touch: return "hand.tap"
        case .keyboard: return "keyboard"
        case .controllers: return "gamecontroller"
        case .pencil: return "applepencil"
        case .files: return "folder"
        case .recording: return "record.circle"
        case .connection: return "lock.shield"
        case .look: return "paintbrush"
        case .about: return "questionmark.circle"
        }
    }
}
