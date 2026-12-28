import CoreGraphics
import StreamProtocol

/// The kind of place that has the Mac's keyboard (`TextFocus.place`, kind 64), for a device whose own keyboard suggests and
/// corrects (Autocorrect and Suggestions, `SystemSuggestions` on the device; docs/steps/2026-12-27-ios-suggestions.md). One
/// word of four and whether nothing is written there yet: never the text, the app or the field's name. Looked at only while
/// a device asks (`TextFocusAsk.places`).
///
/// - `code`: the app is a terminal (`TextFocusPolicy.terminals`) or a code editor (`editors`), by its bundle identifier, so
///   a terminal inside an editor counts too. A person's own lists go first (`Lists`).
/// - `search`: a search field or a box with a list, Spotlight, and a browser's own one-line field, its address bar.
/// - `closed`: the Mac cannot read what stands before the cursor there: an app that says nothing of its contents, a page's
///   hidden text area. A correction could not be checked, so the device makes none.
/// - `text`: everywhere else.
///
/// Pure: checked in Tests/checks/text-focus. TextFocusReader reads it.
enum TextPlacePolicy {
    /// Code editors, by bundle identifier. What is missing here a person adds (`Lists.offKey`).
    static let editors: Set<String> = [
        "com.apple.dt.Xcode", "com.apple.ScriptEditor2", "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.vscodium",
        "com.todesktop.230313mzl4w4u92", "com.exafunction.windsurf", "dev.zed.Zed", "dev.zed.Zed-Preview", "com.sublimetext.3",
        "com.sublimetext.4", "com.panic.Nova", "com.barebones.bbedit", "com.macromates.TextMate", "com.coteditor.CotEditor",
        "org.vim.MacVim", "org.gnu.Emacs", "com.google.android.studio",
    ]
    /// A family of them: every one of its apps begins so.
    static let editorFamily = "com.jetbrains."

    /// Browsers, whose one-line field outside the page is the address bar.
    static let browsers: Set<String> = [
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome", "org.chromium.Chromium", "org.mozilla.firefox",
        "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser", "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
        "com.duckduckgo.macos.browser", "app.zen-browser.zen",
    ]
    static let spotlight = "com.apple.Spotlight"

    /// A person's own word on an app, where the lists above are wrong: two lists of bundle identifiers in Sill for Mac's
    /// defaults (docs/BUILD-AND-RUN.md, "Autocorrect and Suggestions"). Off wins over on. On lifts `code` alone: a search
    /// box, a password field and a place the Mac cannot read stay as they are.
    struct Lists: Equatable, Sendable {
        static let offKey = "SuggestionsOffApps"
        static let onKey = "SuggestionsOnApps"
        var off: Set<String> = []
        var on: Set<String> = []

        /// true: suggestions there; false: none; nil: the lists above decide.
        func choice(_ app: String?) -> Bool? {
            guard let app else { return nil }
            return off.contains(app) ? false : on.contains(app) ? true : nil
        }
    }

    /// Whether what is written in an app is code.
    static func isCode(_ app: String?) -> Bool {
        guard let app else { return false }
        return TextFocusPolicy.terminals.contains(app) || editors.contains(app) || app.hasPrefix(editorFamily)
    }

    /// The kind of the place a look found, for a focus that takes text.
    static func place(_ look: TextFocusLook, _ lists: Lists) -> String {
        let app = look.details?.app
        let choice = lists.choice(app)
        if choice == false || (choice == nil && (look.terminal || isCode(app))) { return TextPlace.code }
        guard case .element(let e) = look.focus, let details = look.details else { return TextPlace.closed }
        if app == spotlight || e.subrole == "AXSearchField" || e.role == "AXSearchField" || e.role == "AXComboBox" { return TextPlace.search }
        if let app, browsers.contains(app), e.role == "AXTextField", !details.inPage { return TextPlace.search }
        // A hidden text area takes the typing for a page that draws its own text: what it says stands before the cursor is
        // not what the person sees there.
        if let frame = e.frame, frame.width < TextFocusPolicy.least.width || frame.height < TextFocusPolicy.least.height { return TextPlace.closed }
        return details.caretReadable ? TextPlace.text : TextPlace.closed
    }

    /// A focus as told to a device that asks for the kind of place; unchanged while none does (`details` nil).
    static func placed(_ focus: TextFocus, _ look: TextFocusLook, _ lists: Lists) -> TextFocus {
        guard look.details != nil, focus.editable, !focus.secure else { return focus }
        return TextFocus(editable: true, tap: focus.tap == true, place: place(look, lists), empty: look.details?.empty == true)
    }
}

/// A device's checked correction (kind 56, `DictatedBreak.after`): typed only while what stands before the Mac's cursor ends
/// with what the device typed. The keys the device sent just before may not have reached the app yet, so an answer that does
/// not match is asked for again, for a quarter of a second at most, while whatever else comes waits behind it. Anything but
/// a match in that time drops the correction: a word of the person's stays as they typed it.
///
/// Pure: checked in Tests/checks/text-focus.
enum CaretCheck {
    /// What stands before the cursor, as far back as was asked.
    enum Read: Equatable, Sendable {
        case text(String)
        /// Something is selected, so there is no cursor to stand before (an app's own completion is, for a moment).
        case selection
        /// The app does not say.
        case unreadable
    }

    enum Verdict: Equatable { case matches, wait, no }

    /// When it is looked at, in seconds after the correction came. The last one decides.
    static let looks: [Double] = [0, 0.015, 0.03, 0.06, 0.1, 0.16, 0.24]
    /// How long other input may wait for it: past the last look, so none overtakes the correction.
    static let hold = 0.3

    static func judge(_ read: Read, after: String, last: Bool) -> Verdict {
        switch read {
        case .unreadable: return .no
        case .selection: return last ? .no : .wait
        case .text(let text): return ends(text, with: after) ? .matches : last ? .no : .wait
        }
    }

    /// Whether `text` ends with `after`, but for what macOS makes of quotes and spaces as they are typed: those are one
    /// character for one, so the backspaces still count right.
    static func ends(_ text: String, with after: String) -> Bool {
        !after.isEmpty && String(text.map(plain)).hasSuffix(String(after.map(plain)))
    }

    private static func plain(_ c: Character) -> Character {
        switch c {
        case "\u{2018}", "\u{2019}": return "'"
        case "\u{201C}", "\u{201D}": return "\""
        case "\u{A0}": return " "
        default: return c
        }
    }
}
