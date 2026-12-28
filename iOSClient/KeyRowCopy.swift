import Foundation

/// Every sentence of the key row's editor (Settings › Bar and Keys › Key Row, KeyRowEditor) and of a row of one's own
/// for VoiceOver; the keys' and the presets' are theirs (KeyRowKeys). From the mockup Noah tried on 2026-12-27, in its words, but
/// where a mockup and an app are not the same. Pure (Foundation): Tests/checks/key-row-layout.
enum KeyRowCopy {
    static let title = String(localized: "Key Row")
    /// Under it in Settings › Bar and Keys.
    static let rowNote = String(localized: "Pick your keys, put them in order, make them wider and pin the ones you always want.")
    /// The way back, at the editor's top.
    static let back = String(localized: "Bar and Keys")
    static let backHint = String(localized: "Goes back to Bar and Keys.")

    /// The screen a layout is for: "this iPhone", "the inner screen".
    enum Screen: Equatable {
        case iPhone, iPad, outer, inner
        var noun: String {
            switch self {
            case .iPhone: return String(localized: "this iPhone")
            case .iPad: return String(localized: "this iPad")
            case .outer: return String(localized: "the outer screen")
            case .inner: return String(localized: "the inner screen")
            }
        }
        var opening: String { noun.prefix(1).uppercased() + noun.dropFirst() }
    }

    static func fits(_ across: Int, limit: Int) -> String { String(localized: "\(across) fit across. You can pin up to \(limit).") }
    static let duoScreen = String(localized: "Duo Screen")
    /// The Duo’s two screens as the picker names them (Noah, 2026-12-27: "Outer and Inner not Front and Inner").
    static let outer = String(localized: "Outer"), inner = String(localized: "Inner")
    static func duoNote(inner: Bool) -> String {
        String(localized: "Each Duo screen has its own keys, so what you change here stays on this one.")
            + (inner ? sentenceGap + String(localized: "Folded like a laptop uses the inner screen’s.") : "")
    }

    static let startFrom = String(localized: "Start From")
    static func edited(_ preset: String) -> String { String(localized: "Your own version of \(preset). Tap it to start over.") }
    static let yourKeys = String(localized: "Your Keys")
    static let yourKeysNote = String(localized: "Hold a key and drag it to move it or pin it. Tap one to make it wider.")

    /// What the hint shows, in words: for VoiceOver, and in its place with Reduce Motion.
    static let hint = String(localized: "Tap a key to see what you can do with it. You can make it wider, pin it, move it or take it out.")

    static let pinned = String(localized: "Pinned")
    /// "2½ of 3": counted in Regular keys.
    static func count(_ pinned: Double, of limit: Int) -> String { String(localized: "\(half(pinned)) of \(limit)") }
    static func half(_ size: Double) -> String {
        let whole = Int(size.rounded(.down))
        guard size > Double(whole) else { return "\(whole)" }
        return (whole > 0 ? "\(whole)" : "") + "½"
    }
    static let pinnedEmpty = String(localized: "Drag keys here to keep them in the row.")
    static func out(_ names: [String]) -> String {
        names.count > 1 ? String(localized: "\(list(names)) don’t fit in Pinned here, so they’re first on page 1 until there’s room.")
            : String(localized: "\(list(names)) doesn’t fit in Pinned here, so it’s first on page 1 until there’s room.")
    }
    static func full(_ screen: Screen) -> String { String(localized: "That’s all \(screen.noun) can pin. Take one out first.") }
    /// The keys this Mac cannot do now, which are not drawn.
    static func hidden(_ names: [String]) -> String {
        names.count > 1 ? String(localized: "\(list(names)) aren’t in the row right now, because your Mac can’t use them. They keep their places.")
            : String(localized: "\(list(names)) isn’t in the row right now, because your Mac can’t use it. It keeps its place.")
    }
    static func list(_ names: [String]) -> String {
        guard let last = names.last, names.count > 1 else { return names.first ?? "" }
        let others = names.dropLast().joined(separator: String(localized: "ListSeparator", defaultValue: ", ", comment: "Between the items of a list but the last two"))
        return String(localized: "\(others) and \(last)", comment: "The end of a list of keys: “Mic, Camera and Flip”")
    }

    static func page(_ number: Int) -> String { String(localized: "Page \(number)") }
    static func join(_ number: Int) -> String { String(localized: "Join with Page \(number)") }
    static let removePage = String(localized: "Remove Page")
    static let undo = String(localized: "Undo"), newPage = String(localized: "New Page")
    static let newPageMade = String(localized: "There’s an empty page at the end now. Drag a key onto it.")
    static let newPageThere = String(localized: "There’s an empty page already. Drag a key onto it.")
    static let pinnedSide = String(localized: "Pinned Side"), left = String(localized: "Left"), right = String(localized: "Right")
    static func carry(to screen: Screen) -> String { screen == .outer ? String(localized: "Use These Keys on the Outer Screen") : String(localized: "Use These Keys on the Inner Screen") }
    static func carried(to screen: Screen) -> String { String(localized: "Done. \(screen.opening) has these keys too.") }
    static let reset = String(localized: "Reset Key Row")
    static let wasReset = String(localized: "Back to Sill’s Own.")

    static let moreKeys = String(localized: "More Keys")
    static let moreKeysNote = String(localized: "Tap one to add it, or hold it and drag it up.")
    static let allGroups = String(localized: "All")
    static let allUsed = String(localized: "They’re all in your row.")
    static func removed(_ name: String) -> String { String(localized: "\(name) is back in More Keys.") }
    static func added(_ name: String, page: Int, does: String) -> String { String(localized: "\(name) is on page \(page). \(does)") }

    // A key's own choices.
    static func width(_ width: KeyRowLayout.Width) -> String {
        switch width {
        case .regular: return String(localized: "Regular")
        case .wide: return String(localized: "Wide")
        case .extraWide: return String(localized: "Extra Wide")
        }
    }
    static func onlyRoom(_ size: Double) -> String { size > 0 ? String(localized: "Pinned only has room for \(half(size)) more") : String(localized: "Pinned is full") }
    static let tooWide = String(localized: "Too wide for a page here")
    static let setUp = String(localized: "Set Up…"), pin = String(localized: "Pin"), unpin = String(localized: "Unpin"), moveLeft = String(localized: "Move Left"), moveRight = String(localized: "Move Right")
    /// Move Left and Move Right in one word, in the hint.
    static let move = String(localized: "Move")
    static let newPageHere = String(localized: "Start a New Page Here"), remove = String(localized: "Remove")
    /// Why a key cannot be pinned: more than there is room for ever, or for now.
    static func noPin(size: Double, arrows: Bool, limit: Int, _ screen: Screen) -> String {
        guard size > Double(limit) else { return String(localized: "\(screen.opening) can pin \(limit). Take one out first.") }
        return arrows ? String(localized: "They’re four keys, and \(screen.noun) can pin \(limit)") : String(localized: "It’s \(half(size)) keys wide, and \(screen.noun) can pin \(limit)")
    }
    /// VoiceOver on a key of the editor: "cmd, Wide, pinned".
    static func spoken(_ name: String, _ width: KeyRowLayout.Width, pinned: Bool) -> String {
        name + (width == .regular ? "" : ", " + Self.width(width)) + (pinned ? ", " + String(localized: "pinned", comment: "VoiceOver on a key of the key row's editor: “cmd, Wide, pinned”") : "")
    }
    static let opensChoices = String(localized: "Opens its choices.")
    static func addsIt(_ name: String, _ does: String) -> String { String(localized: "Add \(name). \(does)") }

    /// Under More Keys, and under the row where it has one: the Mac's switch is off (MacKeyWords.shortcutsToggle).
    static let shortcutsOff = String(localized: "Shortcut isn’t here because devices can’t run your Mac’s shortcuts right now. Turn on Devices Can Run Your Shortcuts in Sill’s settings on your Mac, under Devices.")

    // Setting up Shortcut and Open.
    static let pickShortcut = String(localized: "Pick a Shortcut"), findShortcut = String(localized: "Search")
    static let noShortcuts = String(localized: "You haven’t made any shortcuts on your Mac yet. Make one in the Shortcuts app there, then come back.")
    static let noneFound = String(localized: "No shortcut has that in its name.")
    static let readingShortcuts = String(localized: "Getting your shortcuts…")
    /// When the Mac's own words did not come.
    static let noList = String(localized: "Your Mac didn’t send its shortcuts.")
    static let tryAgain = String(localized: "Try Again")
    static let moreShortcuts = String(localized: "Your Mac has more than 500 shortcuts, so this isn’t all of them.")
    static let opens = String(localized: "What It Opens"), anApp = String(localized: "App"), aPlace = String(localized: "Folder or Website"), findApp = String(localized: "Search")
    static let placeExample = String(localized: "~/Documents or getsill.app")
    static let placeNote = String(localized: "A folder on your Mac, like ~/Documents, or a web address.")
    static let notAPlace = String(localized: "That’s not a folder or a web address yet.")

    // Setting up Key Combo and Snippet.
    static let holdDown = String(localized: "Hold These Down"), thisKey = String(localized: "And This Key"), otherKeys = String(localized: "Other Keys")
    static let whatItTypes = String(localized: "What It Types"), snippetExample = String(localized: "Thank you so much!")
    static let nameOnKey = String(localized: "Name on the Key")
    static let done = String(localized: "Done"), cancel = String(localized: "Cancel")

    /// Under the card, of keys a preset brought that say nothing yet.
    static func setUpFirst(_ names: [String]) -> String {
        names.count > 1 ? String(localized: "\(list(names)) aren’t set up yet. Tap one, then Set Up.") : String(localized: "\(list(names)) isn’t set up yet. Tap it, then Set Up.")
    }

    // On the row.
    static let waitsForSetUp = String(localized: "Set it up in Settings, under Bar and Keys.")
    /// VoiceOver's way to press Sleep, which a finger holds for a second.
    static let sleepNow = String(localized: "Put Your Mac to Sleep")
    /// What VoiceOver hears of a key the Mac did, where nothing else is said.
    static let macDid = String(localized: "Done.")
    static let on = String(localized: "On"), off = String(localized: "Off")
    static let spotlightWaits = String(localized: "Spotlight shows while you’re on the Desktop.")
    /// The word on Save to Photos for a moment after a tap, and VoiceOver's.
    static let saving = String(localized: "Saving"), saved = String(localized: "Saved"), notSaved = String(localized: "Not Saved"), noAccess = String(localized: "No Access")
    static let savedSpoken = String(localized: "Saved to Photos."), notSavedSpoken = String(localized: "The picture wasn’t saved. Try again.")
    static let noAccessSpoken = String(localized: "Sill can’t add to Photos. Turn it on in the Settings app, under Sill.")
    // Copy Text.
    static let copyText = String(localized: "Copy Text"), drawBox = String(localized: "Draw a box around the words.")
    static let noWords = String(localized: "No words there. Try a bigger box."), copied = String(localized: "Copied")
    static let noPicture = String(localized: "The picture didn’t come. Close this and try again.")
    static let copyAll = String(localized: "Copy Everything")
    static let nextPage = String(localized: "Show the next page"), previousPage = String(localized: "Show the page before")
}

/// Between two sentences joined into one: a space in English, none in Japanese or Chinese (the same key as HostSettingsPanel's).
private var sentenceGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}
