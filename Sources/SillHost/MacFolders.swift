import Foundation
import StreamProtocol

/// Documents, Desktop and Downloads: the folders macOS asks the person about, once each, before Sill may open them with the
/// Open key (kind 67; Noah, 2026-12-27: "Open with Documents Desktop and Downloads. Should do A.": keep the three, and give
/// them a row in Settings › Permissions, AGENT-RULES rule 16).
///
/// macOS has no public call that says how this permission stands without asking for it. So nothing here asks or looks: this
/// is what Sill saw the last time each folder was opened, by the key on a device or by the row's own button (`saw`), kept
/// across launches. The command that opens them says only whether it did, never that macOS refused, so the words say
/// "opened" and "didn't open", not "allowed" and "refused".
///
/// Pure (Foundation). Tests/checks/mac-keys.
package struct MacFolders: Equatable, Sendable {
    package enum Folder: String, CaseIterable, Sendable {
        case documents, desktop, downloads

        /// Its folder's name on the disk, the same in every language.
        var name: String {
            switch self {
            case .documents: return "Documents"
            case .desktop: return "Desktop"
            case .downloads: return "Downloads"
            }
        }
        /// As the Finder names it in the person's language, and Files & Folders.
        package var shown: String {
            switch self {
            case .documents: return String(localized: "Documents")
            case .desktop: return String(localized: "Desktop")
            case .downloads: return String(localized: "Downloads")
            }
        }
        var place: MacPlace { .folder("~/\(name)") }
    }

    enum Seen: String, Sendable { case opened, failed }

    private(set) var last: [Folder: Seen] = [:]

    package init() {}

    /// As it was kept; what a later Sill may have written beside it is left out.
    package init(kept: Any?) {
        for (name, seen) in kept as? [String: Any] ?? [:] {
            guard let folder = Folder(rawValue: name), let seen = (seen as? String).flatMap(Seen.init) else { continue }
            last[folder] = seen
        }
    }

    var kept: [String: String] { Dictionary(uniqueKeysWithValues: last.map { ($0.key.rawValue, $0.value.rawValue) }) }

    /// The one of the three that a whole path is or lies in, by the path alone: a look at the folder could make macOS ask.
    static func folder(of path: String, home: String = NSHomeDirectory()) -> Folder? {
        // As the Mac's disk reads names: ~/documents is Documents.
        let path = path.lowercased()
        return Folder.allCases.first { folder in
            let own = "\(home)/\(folder.name)".lowercased()
            return path == own || path.hasPrefix(own + "/")
        }
    }

    /// How opening `path` ended. Ended by Sill (nobody answered macOS, or Sill quits) or never begun, it says nothing.
    mutating func saw(_ path: String, _ end: CommandRun.End, home: String = NSHomeDirectory()) {
        guard case .exited(let code) = end, let folder = Self.folder(of: path, home: home) else { return }
        last[folder] = code == 0 ? .opened : .failed
    }

    // MARK: Settings › Permissions

    /// A folder's line in the row.
    package struct Line: Equatable, Sendable {
        package enum Mark: Sendable { case none, good, warning }
        package var words: String
        package var mark: Mark
        /// Opens the folder at the Mac, which is what makes macOS ask.
        package var button: String?
    }

    package func line(_ folder: Folder) -> Line {
        switch last[folder] {
        case nil: return Line(words: String(localized: "Not opened yet"), mark: .none, button: String(localized: "Allow…"))
        case .opened: return Line(words: String(localized: "Opened last time"), mark: .good, button: nil)
        case .failed: return Line(words: String(localized: "Didn’t open last time"), mark: .warning, button: String(localized: "Try Again"))
        }
    }

    package static let title = String(localized: "Documents, Desktop, and Downloads")
    package var explanation: String {
        let what = String(localized: "Lets the Open key on your iPhone or iPad open these folders on this Mac. macOS asks about each one the first time, and Allow… opens it now so you can answer while you’re here.")
        return last.values.contains(.failed) ? what + foldersGap + String(localized: "If one didn’t open, check that it’s on for Sill in \(Self.place).") : what
    }
    package static let openSettings = String(localized: "Open System Settings…")
    /// Where the row's button goes, and where the device's words send the person (MacKeyPolicy.folderNotOpened).
    static let place = String(localized: "Privacy & Security › Files & Folders")
}

private var foldersGap: String {
    String(localized: "SentenceGap", defaultValue: " ", comment: "Between two sentences joined into one footnote: a space in English; empty in Chinese.")
}

/// What was seen, kept: Sill.app's in its settings, a test host's and the command line's only while it runs. Main actor,
/// MacKeyDoing's.
@MainActor
final class MacFolderMemory {
    private(set) var now: MacFolders
    var changed: (MacFolders) -> Void = { _ in }
    private let keep: ([String: String]) -> Void

    init(kept: Any? = nil, keep: @escaping ([String: String]) -> Void = { _ in }) {
        now = MacFolders(kept: kept)
        self.keep = keep
    }

    func saw(_ path: String, _ end: CommandRun.End) {
        var next = now
        next.saw(path, end)
        guard next != now else { return }
        now = next
        keep(next.kept)
        changed(next)
    }
}
