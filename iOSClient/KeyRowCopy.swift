import Foundation

/// Every sentence of the key row's editor (Settings › Bar and Keys › Key Row, KeyRowEditor) and of a row of one's own
/// for VoiceOver; the keys' and the presets' are theirs (KeyRowKeys). From the mockup Noah tried on 2026-12-27, in its words, but
/// where a mockup and an app are not the same. Pure (Foundation): Tests/checks/key-row-layout.
enum KeyRowCopy {
    static let title = "Key Row"
    /// Under it in Settings › Bar and Keys.
    static let rowNote = "Pick your keys, put them in order, make them wider and pin the ones you always want."
    /// The way back, at the editor's top.
    static let back = "Bar and Keys"
    static let backHint = "Goes back to Bar and Keys."

    /// The screen a layout is for: "this iPhone", "the inner screen".
    enum Screen: Equatable {
        case iPhone, iPad, outer, inner
        var noun: String {
            switch self {
            case .iPhone: return "this iPhone"
            case .iPad: return "this iPad"
            case .outer: return "the outer screen"
            case .inner: return "the inner screen"
            }
        }
        var opening: String { noun.prefix(1).uppercased() + noun.dropFirst() }
    }

    static func fits(_ across: Int, limit: Int) -> String { "\(across) fit across. You can pin up to \(limit)." }
    static let duoScreen = "Duo Screen"
    /// The Duo’s two screens as the picker names them (Noah, 2026-12-27: "Outer and Inner not Front and Inner").
    static let outer = "Outer", inner = "Inner"
    static func duoNote(inner: Bool) -> String {
        "Each Duo screen has its own keys, so what you change here stays on this one."
            + (inner ? " Folded like a laptop uses the inner screen’s." : "")
    }

    static let startFrom = "Start From"
    static func edited(_ preset: String) -> String { "Your own version of \(preset). Tap it to start over." }
    static let yourKeys = "Your Keys"
    static let yourKeysNote = "Hold a key and drag it to move it or pin it. Tap one to make it wider."

    /// What the hint shows, in words: for VoiceOver, and in its place with Reduce Motion.
    static let hint = "Tap a key to see what you can do with it. You can make it wider, pin it, move it or take it out."

    static let pinned = "Pinned"
    /// "2½ of 3": counted in Regular keys.
    static func count(_ pinned: Double, of limit: Int) -> String { "\(half(pinned)) of \(limit)" }
    static func half(_ size: Double) -> String {
        let whole = Int(size.rounded(.down))
        guard size > Double(whole) else { return "\(whole)" }
        return (whole > 0 ? "\(whole)" : "") + "½"
    }
    static let pinnedEmpty = "Drag keys here to keep them in the row."
    static func out(_ names: [String]) -> String {
        names.count > 1 ? "\(list(names)) don’t fit in Pinned here, so they’re first on page 1 until there’s room."
            : "\(list(names)) doesn’t fit in Pinned here, so it’s first on page 1 until there’s room."
    }
    static func full(_ screen: Screen) -> String { "That’s all \(screen.noun) can pin. Take one out first." }
    /// The keys this Mac cannot do now, which are not drawn.
    static func hidden(_ names: [String]) -> String {
        names.count > 1 ? "\(list(names)) aren’t in the row right now, because your Mac can’t use them. They keep their places."
            : "\(list(names)) isn’t in the row right now, because your Mac can’t use it. It keeps its place."
    }
    static func list(_ names: [String]) -> String {
        guard let last = names.last, names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    static func page(_ number: Int) -> String { "Page \(number)" }
    static func join(_ number: Int) -> String { "Join with Page \(number)" }
    static let removePage = "Remove Page"
    static let undo = "Undo", newPage = "New Page"
    static let newPageMade = "There’s an empty page at the end now. Drag a key onto it."
    static let newPageThere = "There’s an empty page already. Drag a key onto it."
    static let pinnedSide = "Pinned Side", left = "Left", right = "Right"
    static func carry(to screen: Screen) -> String { "Use These Keys on \(screen == .outer ? "the Outer Screen" : "the Inner Screen")" }
    static func carried(to screen: Screen) -> String { "Done. \(screen.opening) has these keys too." }
    static let reset = "Reset Key Row"
    static let wasReset = "Back to Sill’s Own."

    static let moreKeys = "More Keys"
    static let moreKeysNote = "Tap one to add it, or hold it and drag it up."
    static let allGroups = "All"
    static let allUsed = "They’re all in your row."
    static func removed(_ name: String) -> String { "\(name) is back in More Keys." }
    static func added(_ name: String, page: Int, does: String) -> String { "\(name) is on page \(page). \(does)" }

    // A key's own choices.
    static func width(_ width: KeyRowLayout.Width) -> String {
        switch width {
        case .regular: return "Regular"
        case .wide: return "Wide"
        case .extraWide: return "Extra Wide"
        }
    }
    static func onlyRoom(_ size: Double) -> String { size > 0 ? "Pinned only has room for \(half(size)) more" : "Pinned is full" }
    static let tooWide = "Too wide for a page here"
    static let setUp = "Set Up…", pin = "Pin", unpin = "Unpin", moveLeft = "Move Left", moveRight = "Move Right"
    /// Move Left and Move Right in one word, in the hint.
    static let move = "Move"
    static let newPageHere = "Start a New Page Here", remove = "Remove"
    /// Why a key cannot be pinned: more than there is room for ever, or for now.
    static func noPin(size: Double, arrows: Bool, limit: Int, _ screen: Screen) -> String {
        size > Double(limit) ? "\(arrows ? "They’re four keys" : "It’s \(half(size)) keys wide"), and \(screen.noun) can pin \(limit)"
            : "\(screen.opening) can pin \(limit). Take one out first."
    }
    /// VoiceOver on a key of the editor: "cmd, Wide, pinned".
    static func spoken(_ name: String, _ width: KeyRowLayout.Width, pinned: Bool) -> String {
        name + (width == .regular ? "" : ", " + Self.width(width)) + (pinned ? ", pinned" : "")
    }
    static let opensChoices = "Opens its choices."
    static func addsIt(_ name: String, _ does: String) -> String { "Add \(name). \(does)" }

    /// Under More Keys, and under the row where it has one: the Mac's switch is off (MacKeyWords.shortcutsToggle).
    static let shortcutsOff = "Shortcut isn’t here because devices can’t run your Mac’s shortcuts right now. Turn on Devices Can Run Your Shortcuts in Sill’s settings on your Mac, under Devices."

    // Setting up Shortcut and Open.
    static let pickShortcut = "Pick a Shortcut", findShortcut = "Search"
    static let noShortcuts = "You haven’t made any shortcuts on your Mac yet. Make one in the Shortcuts app there, then come back."
    static let noneFound = "No shortcut has that in its name."
    static let readingShortcuts = "Getting your shortcuts…"
    /// When the Mac's own words did not come.
    static let noList = "Your Mac didn’t send its shortcuts."
    static let tryAgain = "Try Again"
    static let moreShortcuts = "Your Mac has more than 500 shortcuts, so this isn’t all of them."
    static let opens = "What It Opens", anApp = "App", aPlace = "Folder or Website", findApp = "Search"
    static let placeExample = "~/Documents or getsill.app"
    static let placeNote = "A folder on your Mac, like ~/Documents, or a web address."
    static let notAPlace = "That’s not a folder or a web address yet."

    // Setting up Key Combo and Snippet.
    static let holdDown = "Hold These Down", thisKey = "And This Key", otherKeys = "Other Keys"
    static let whatItTypes = "What It Types", snippetExample = "Thank you so much!"
    static let nameOnKey = "Name on the Key"
    static let done = "Done", cancel = "Cancel"

    /// Under the card, of keys a preset brought that say nothing yet.
    static func setUpFirst(_ names: [String]) -> String {
        names.count > 1 ? "\(list(names)) aren’t set up yet. Tap one, then Set Up." : "\(list(names)) isn’t set up yet. Tap it, then Set Up."
    }

    // On the row.
    static let waitsForSetUp = "Set it up in Settings, under Bar and Keys."
    /// VoiceOver's way to press Sleep, which a finger holds for a second.
    static let sleepNow = "Put Your Mac to Sleep"
    /// What VoiceOver hears of a key the Mac did, where nothing else is said.
    static let macDid = "Done."
    static let on = "On", off = "Off"
    static let spotlightWaits = "Spotlight shows while you’re on the Desktop."
    /// The word on Save to Photos for a moment after a tap, and VoiceOver's.
    static let saving = "Saving", saved = "Saved", notSaved = "Not Saved", noAccess = "No Access"
    static let savedSpoken = "Saved to Photos.", notSavedSpoken = "The picture wasn’t saved. Try again."
    static let noAccessSpoken = "Sill can’t add to Photos. Turn it on in the Settings app, under Sill."
    // Copy Text.
    static let copyText = "Copy Text", drawBox = "Draw a box around the words."
    static let noWords = "No words there. Try a bigger box.", copied = "Copied"
    static let noPicture = "The picture didn’t come. Close this and try again."
    static let copyAll = "Copy Everything"
    static let nextPage = "Show the next page", previousPage = "Show the page before"
}
