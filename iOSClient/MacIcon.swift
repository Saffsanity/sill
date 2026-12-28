import Foundation

/// The picture that stands for a Mac, wherever Sill draws one (Noah, 2026-12-25: "anywhere that a Mac icon is shown, it
/// should look like the Mac itself"): the shape of that Mac's kind, which the Mac says of itself (MacKind) and the saved
/// Mac keeps (SavedMac.kind).
///
/// Foundation alone, so that Sill's widgets can compile it too. The names are SF Symbols', every one in iOS 17, looked up in
/// iOS 27.1's own list; its MacBook, Mac mini, Mac Studio and Mac Pro may be drawn only for those Macs and only as they
/// are, which is what this does.
enum MacIcon {
    /// A Mac's screen with its menu bar and Dock: a Mac that has not said its kind, or a kind this build does not know. It
    /// looks like no particular Mac.
    static let unknown = "menubar.dock.rectangle"

    /// The symbol for a kind as `MacKind` spells it: a MacBook with or without a notch, a Mac mini of its own height. SF Symbols has no
    /// iMac by that name: its "desktopcomputer" is one. Its two Mac minis are told apart from iOS 18.4 on.
    static func symbol(_ kind: String?) -> String {
        switch kind {
        case "macbookair", "macbookpro": return "macbook.gen2"
        case "macbookairgen1", "macbookprogen1", "macbookneo", "macbook": return "macbook.gen1"
        case "macmini":
            if #available(iOS 18.4, macOS 15.4, *) { return "macmini.gen3" }
            return "macmini"
        case "macminigen2":
            if #available(iOS 18.4, macOS 15.4, *) { return "macmini.gen2" }
            return "macmini"
        case "imac": return "desktopcomputer"
        case "macstudio": return "macstudio"
        case "macpro": return "macpro.gen3"
        default: return unknown
        }
    }
}
