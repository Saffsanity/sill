import Foundation
import StreamProtocol

/// The key row's keys that Sill for Mac does itself (KeyRowKey.Need.mac; kind 67, MacKeyLink), as the row and its editor see them:
/// which of the Mac's keys one is, what it is given, and what is said over the picture once the Mac has answered. The Mac says
/// what is in the way in its own words (MacKeyPolicy.words); here is what a key that worked has to say, and what is said when no
/// answer came.
///
/// Pure (Foundation, StreamProtocol, KeyRowKeys). Tests/checks/key-row-layout.
enum KeyRowMac {
    /// The Mac's key behind one of the row's; nil for a key that is none of the Mac's, or that no Mac does.
    static func key(_ one: KeyRowKey) -> MacKey? {
        if case .mac(let name) = one.need { return MacKey(rawValue: name) } else { return nil }
    }

    /// What a Mac says it does now, for `KeyRowKey.Here`; nothing from an older Mac or a locked one.
    static func does(_ offered: [String]?) -> Set<String> { Set(offered ?? []) }

    /// The Mac has the keys but not Shortcut: Devices Can Run Your Shortcuts is off there.
    static func shortcutsAreOff(_ offered: [String]?) -> Bool { offered.map { !$0.isEmpty && !MacKey.shortcut.offered(by: $0) } ?? false }

    /// The toggles among the row's keys that this Mac has, which are asked how they stand as the row comes.
    static func toggles(_ entries: [KeyRowLayout.Entry], here: KeyRowKey.Here) -> [MacKey] {
        entries.compactMap { entry in KeyRowKeys.byID[entry.key].flatMap { here.has($0.need) ? key($0) : nil } }.filter(\.isToggle)
    }

    /// A line over the picture, as Sound's is.
    struct Notice: Equatable {
        var symbol: String
        var text: String
        /// Something was in the way.
        var bad = false
        /// Long enough to read it, and never up for good.
        var seconds: Double { min(12, max(4, Double(text.count) / 14)) }
    }

    /// What an answer to a press has to say; nil where the key itself shows it. `answer` nil: none came.
    static func notice(_ key: MacKey, _ answer: MacKeyAnswer?) -> Notice? {
        guard let answer else { return Notice(symbol: warning, text: String(localized: "Your Mac didn’t answer. Try that again."), bad: true) }
        guard answer.done == true else {
            if answer.why == MacKeyAnswer.Why.cancelled.rawValue { return nil }
            return Notice(symbol: warning, text: answer.say ?? String(localized: "Your Mac couldn’t do that."), bad: true)
        }
        switch key {
        case .soundOutput: return answer.say.map { Notice(symbol: "hifispeaker", text: String(localized: "Your Mac’s sound comes out of \($0) now.")) }
        case .pickColor: return answer.say.map { Notice(symbol: "eyedropper", text: String(localized: "\($0) is copied on your Mac.")) }
        case .sleep: return Notice(symbol: "powersleep", text: String(localized: "Your Mac is going to sleep."))
        case .ejectDisks: return answer.say.map { Notice(symbol: "eject", text: $0) }
        // Where it opened, when that is not in the picture.
        case .forceQuit, .notificationCenter, .controlCenter, .gameOverlay, .askSiri:
            return answer.say.map { Notice(symbol: opens[key] ?? warning, text: $0) }
        default: return answer.say.map { Notice(symbol: warning, text: $0) }
        }
    }
    private static let warning = "exclamationmark.circle"
    /// The pictures on their keys.
    private static let opens: [MacKey: String] = [.forceQuit: "exclamationmark.octagon", .notificationCenter: "bell.badge", .controlCenter: "switch.2",
                                                  .gameOverlay: "gamecontroller", .askSiri: "sparkles"]

    /// Sleep was tapped and not held.
    static let holdSleep = Notice(symbol: "powersleep", text: String(localized: "Hold Sleep for a second and your Mac goes to sleep."))
    static let holdSeconds = 1.0

    // MARK: Open

    /// Where Open goes, as a person typed it: what is asked of the Mac, and the word on the key when they leave its name empty.
    static func place(_ typed: String) -> (with: String, name: String)? {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let place = MacPlace.read(typed) else { return nil }
        switch place {
        case .folder(let path):
            let last = path.split(separator: "/").last.map(String.init) ?? "/"
            return (typed, String((last == "~" ? String(localized: "Home (the folder)", defaultValue: "Home", comment: "A person's home folder, as the word on a key: nine letters at most") : last).prefix(KeyRowKeys.mostName)))
        case .web(let url):
            var host = url.host ?? typed
            if host.hasPrefix("www.") { host.removeFirst(4) }
            return (typed, String((host.split(separator: ".").first.map(String.init) ?? host).prefix(KeyRowKeys.mostName)))
        }
    }

    /// The first `mostName` letters of a shortcut's or an app's name, never ending in a space.
    static func name(_ full: String) -> String { String(full.prefix(KeyRowKeys.mostName)).trimmingCharacters(in: .whitespaces) }
}
