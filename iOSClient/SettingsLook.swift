import Foundation

/// How Settings' first screen looks: the test build's (`current`) and three others, made for Noah to choose from (2026-12-22, of
/// Settings on his iPhone Duo's cover: "Look is cluttered and looks worse than the old UI"; the same day, of the inner screen
/// sideways: "much closer than expected"). Every row, control and menu is the same in all four, and so is what each page holds
/// and how it looks (SettingsMenus, HostSettingsPanel); a look only says what the first screen shows of them, and in how many
/// words.
///
/// His pick is one line, `standard`. Until then DEBUG `-SillSettingsLook current|a|b|c` shows one for a run. When he has
/// picked, the others go, with their cases here.
///
/// Pure (Foundation), so Tests/checks/settings-look compiles it with SettingsMenus.swift.
enum SettingsLook: String, CaseIterable, Sendable {
    /// The test build's: each menu's name over all its page holds, two lines of it on the cover, under a heading; the card's
    /// two footnotes; Full Screen its own card with its footnote.
    case current
    /// The old page's rows: one line a menu, its name and an arrow, no heading and nothing under it; the card and Full Screen
    /// with the footnotes the old page had under them.
    case a
    /// The old page's rows, lighter: the four everyday controls in one card with one footnote, the menus one line each in
    /// four small cards by what they are about.
    case b
    /// The inner screen's look on every screen: the test build's rows and cards, each with as many lines of words as it has
    /// there. One line under a menu's name, as many of its words as fit whole; one footnote under the card, one line under
    /// Full Screen.
    case c

    /// The look Sill has. Noah's pick goes here.
    static let standard: SettingsLook = .c

    /// The look this run shows: `standard`, or DEBUG's `-SillSettingsLook`.
    static let shown: SettingsLook = {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillSettingsLook"), let look = SettingsLook(rawValue: raw) { return look }
        #endif
        return standard
    }()

    // MARK: - The card and Full Screen

    /// The words under Quality, Resolution and Frame Rate, in order. The away note (which of the Mac's two qualities these
    /// rows set) shows in every look whenever there is one: it changes what the rows do.
    enum Note: Equatable, Sendable {
        /// What Quality counts, what its top choices need and what this device shows.
        case quality
        /// Only what matters for what is chosen now (`qualityNow`), then that every device gets it.
        case now
        /// Which of the rows are every device's (`applies(device:mac:)`).
        case applies
    }
    var notes: [Note] {
        switch self {
        case .current: return [.quality, .applies]
        case .a: return [.quality]
        case .b, .c: return [.now]
        }
    }

    /// The one footnote of `b` and `c`: only what matters for what is chosen now. `fps`, the rate chosen; `fastLink`, the
    /// quality chosen needs the cable or very fast Wi-Fi (`fastLinkNote`, its words); `shows`, what this device shows where
    /// that is less than the rate chosen (`showsNote`, its words).
    static func qualityNow(fps: Int, fastLink: Bool, fastLinkNote: String, showsNote: String?, applies: String) -> String {
        var parts: [String] = []
        if fps > 60, showsNote == nil { parts.append(share(fps)) }
        if fastLink { parts.append(fastLinkNote) }
        if let showsNote { parts.append(showsNote) }
        return (parts + [applies]).joined(separator: sentenceGap)
    }

    /// Under the first screen's three rows: which every device shares. Frame Rate is each device's own since 2026-12-27, but a rate over the
    /// Mac's limit raises that for every device (StreamFrameRate.picked). `limit`: the Mac's, where this device's row offers a rate over it.
    static func applies(device: String, mac: String, limit: Int? = nil) -> String {
        guard let limit else { return String(localized: "Frame Rate is for this \(device). The others apply to every device streaming from \(mac). The stream restarts for a moment.") }
        return String(localized: "Frame Rate is for this \(device), but one above \(mac)’s limit, \(limit) fps, raises that limit for every device. The others apply to every device streaming from \(mac). The stream restarts for a moment.")
    }

    /// Under the Mac's rows on Picture and Display, which has no Frame Rate: every row above the note is every device's, those under it this device's.
    static func appliesAbove(mac: String) -> String {
        String(localized: "The settings above apply to every device streaming from \(mac). The stream restarts for a moment.")
    }

    /// How much of Quality's rate, which is per 60 fps, a faster stream gets (StreamRate.bitrate).
    private static func share(_ fps: Int) -> String {
        fps == 120 ? String(localized: "At \(fps) fps the stream gets twice Quality’s rate.")
            : fps == 80 ? String(localized: "At \(fps) fps the stream gets a third more than Quality’s rate.")
            : String(localized: "At \(fps) fps the stream gets more than Quality’s rate.")
    }

    /// Full Screen the last row of the everyday card, not a card of its own with its own footnote.
    var fullScreenInCard: Bool { self == .b }

    /// Under Full Screen's own card: `whole`, today's two lines on the cover, or in `c` its one line, the way back.
    func fullScreenNote(whole: String) -> String { self == .c ? Self.fullScreenLine : whole }
    static let fullScreenLine = String(localized: "Swipe in from the left edge to come back.")

    // MARK: - The menus

    /// "More Settings" over the menus.
    var heading: Bool { self == .current || self == .c }

    /// The words under a menu's name, of what its page holds (`items`, SettingsMenus.summaryItems): none; all of them, on as
    /// many lines as that takes; or in `c` one line, the first here that fits: all of them, else without the last, and so on
    /// to the first alone, so a line never ends within a word or in "…".
    func lines(_ items: [String]) -> [String] {
        guard !items.isEmpty else { return [] }
        switch self {
        case .current: return [SettingsMenus.line(items)]
        case .a, .b: return []
        case .c: return (1...items.count).reversed().map { SettingsMenus.line(Array(items.prefix($0))) }
        }
    }

    /// The menus' cards: one for all, or (`b`) four, in the menus' own order: what you see and hear, what you touch and type,
    /// what goes back and forth, and Sill itself. A menu that does not show here leaves its card shorter, a card with none
    /// goes.
    func cards(_ menus: [SettingsMenus.Page]) -> [[SettingsMenus.Page]] {
        guard self == .b else { return menus.isEmpty ? [] : [menus] }
        return Self.subjects.map { subject in menus.filter(subject.contains) }.filter { !$0.isEmpty }
    }
    static let subjects: [[SettingsMenus.Page]] = [[.picture, .sound], [.touch, .bar, .keyboard, .controllers, .pencil],
                                                   [.files, .recording], [.connection, .look, .about]]
}

/// Between two sentences joined into one footnote: a space in English, none in Chinese and Japanese.
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
