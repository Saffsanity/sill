import Foundation
import StreamProtocol

/// The arguments a program takes, read from one table: SillHost's (HostArgument, Sources/SillHostCLI) and Sill.app's
/// (AppArgument, Sources/SillMenuBar). A program reads its arguments here before it does anything else, and one it does not
/// know, or a known one with a value it does not take, ends it there with one line on stderr. Until 2026-12-26 an unknown
/// one was ignored: `SillHost --help` started a real host, which advertised itself, asked the hardware encoder for a frame
/// and read the Mac's windows. The parsing and `--help`'s list read the same table, so neither can know an argument the
/// other does not. Pure but for `orExit`; `Tests/checks/cli-arguments`.
package protocol ArgumentName: CaseIterable, Hashable, RawRepresentable, Sendable where RawValue == String {
    /// The program, as its lines name it.
    static var program: String { get }
    /// `--help`'s first lines, before the list.
    static var about: String { get }
    /// What `--help` calls an argument with no dash, and what it does; nil: the program lists none.
    static var word: (name: String, help: String)? { get }
    /// Whether an argument with a single dash is macOS's or a saved setting for this run (`-key value`), left to them.
    static var leavesSingleDash: Bool { get }
    /// Why these arguments with no dash cannot be, beside the ones given; nil: they can.
    static func refusal(words: [String], given: Set<Self>) -> String?
    /// What follows its `=`.
    var value: ArgumentValue { get }
    /// What it does, for `--help`: one line.
    var help: String { get }
    /// It prints or tests something and ends, starting nothing.
    var exits: Bool { get }
    /// The argument it means nothing without.
    var needs: Self? { get }
}

/// What an argument takes after its `=`.
package enum ArgumentValue {
    case none
    /// `--name` alone or `--name=VALUE`. `shown` is VALUE as the list writes it; `refusal`, why a value cannot be.
    case optional(_ shown: String, refusal: @Sendable (String) -> String?)
    /// `--name=VALUE` only.
    case required(_ shown: String, refusal: @Sendable (String) -> String?)

    /// One of these words.
    package static func oneOf(_ words: [String], _ meaning: String) -> ArgumentValue {
        .required(words.joined(separator: "|")) { words.contains($0) ? nil : "takes " + words.joined(separator: " or ") + " (\(meaning))." }
    }
}

/// What a program was given, every argument known and its value one it takes.
package struct GivenArguments<Name: ArgumentName> {
    /// Each argument in the order given, with its value; one given twice counts as the first, as it always did.
    package let named: [(name: Name, value: String?)]
    /// The arguments with no dash, in the order given.
    package let words: [String]

    package func has(_ name: Name) -> Bool { named.contains { $0.name == name } }
    /// The value after its `=`; nil without one, or when it was not given.
    package func value(_ name: Name) -> String? { named.first { $0.name == name }?.value }
    /// It as it was typed, "--lock-wait=5".
    package func typed(_ name: Name) -> String { name.rawValue + (value(name).map { "=" + $0 } ?? "") }
}

package enum ArgumentsRead<Name: ArgumentName> {
    case run(GivenArguments<Name>)
    /// `--help` or `-h`: the list, printed; exit status 0.
    case help(String)
    /// The first argument that cannot be, in one line; exit status 2.
    case refused(String)

    package static var refusedStatus: Int32 { 2 }

    /// What was given; otherwise the program ends here, the list on stdout or the refusal on stderr.
    package func orExit() -> GivenArguments<Name> {
        switch self {
        case .run(let given): return given
        case .help(let text):
            fputs(text + "\n", stdout)
            exit(0)
        case .refused(let line):
            fputs(line + "\n", stderr)
            exit(Self.refusedStatus)
        }
    }
}

extension ArgumentName {
    /// `arguments` as the system gives them, the program's own path first. In this order: `--help` or `-h` anywhere; the
    /// first argument that is not known or has a value it does not take; one that needs another; the words.
    package static func read(_ arguments: [String]) -> ArgumentsRead<Self> {
        var given = Array(arguments.dropFirst())
        // What Xcode adds to a program it runs, nobody's argument: `-NSDocumentRevisionsDebugMode YES`.
        if let at = given.firstIndex(of: xcodeAdds) { given.removeSubrange(at..<min(at + 2, given.count)) }
        if given.contains("--help") || given.contains("-h") { return .help(list) }
        var named: [(name: Self, value: String?)] = [], words: [String] = []
        for argument in given {
            // `—help`: what Notes, Mail and Messages make of `--help`. It would name a window, and start a host.
            if let first = argument.first, longDashes.contains(first) {
                return .refused("\(shown(argument)): that is one long dash; \(program)'s arguments start with two plain ones (\(program) --help lists them).")
            }
            guard argument.hasPrefix("-") else { words.append(argument); continue }
            if leavesSingleDash, !argument.hasPrefix("--") { continue }
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard let name = Self(rawValue: parts[0]) else {
                return .refused("\(shown(argument)): \(program) has no such argument (\(program) --help lists them).")
            }
            let value = parts.count == 2 ? parts[1] : nil
            if let why = name.refusal(value) { return .refused("\(shown(argument)): \(why)") }
            named.append((name, value))
        }
        let all = Set(named.map(\.name))
        for (name, _) in named {
            if let other = name.needs, !all.contains(other) { return .refused("\(name.rawValue) needs \(other.rawValue).") }
        }
        if let why = refusal(words: words, given: all) { return .refused(why) }
        return .run(GivenArguments(named: named, words: words))
    }

    package static var xcodeAdds: String { "-NSDocumentRevisionsDebugMode" }

    /// Every dash that is not the keyboard's own: hyphen, non-breaking hyphen, figure, en, em, bar, minus.
    private static var longDashes: Set<Character> { ["\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}", "\u{2212}"] }

    /// Why this value cannot be (nil: none was given); nil when it can.
    private func refusal(_ given: String?) -> String? {
        switch (value, given) {
        case (.none, nil), (.optional, nil): return nil
        case (.none, _?): return "\(rawValue) takes no value."
        case (.optional(_, let refusal), let value?): return refusal(value).map(sentence)
        // Nothing after the name is refused as an empty value is, by the same words.
        case (.required(let shown, let refusal), let value): return (refusal(value ?? "") ?? (value == nil ? "takes a value: \(rawValue)=\(shown)." : nil)).map(sentence)
        }
    }

    /// A refusal that starts with a verb is the argument's ("takes 5 or 30"); any other is a sentence of its own.
    private func sentence(_ why: String) -> String { why.hasPrefix("takes ") ? "\(rawValue) \(why)" : why }

    /// An argument as a refusal names it: one line, whatever it holds.
    package static func shown(_ argument: String) -> String {
        let label = SafeText.label(argument, limit: 120)
        return label.isEmpty ? "\"\"" : label
    }

    /// `--help`'s text.
    package static var list: String {
        func row(_ name: String, _ help: String) -> String {
            name.count < 32 ? "  " + name.padding(toLength: 32, withPad: " ", startingAt: 0) + help : "  \(name)\n" + String(repeating: " ", count: 34) + help
        }
        func rows(_ exits: Bool) -> [String] { allCases.filter { $0.exits == exits }.map { row($0.form, $0.help) } }
        return ([about, ""] + (word.map { [row($0.name, $0.help)] } ?? []) + rows(false)
                + ["", "These print or test something, then end:", ""] + rows(true) + [row("--help, -h", "this list")]).joined(separator: "\n")
    }

    /// The argument as the list writes it: "--remote[=PORT]".
    package var form: String {
        switch value {
        case .none: return rawValue
        case .optional(let shown, _): return "\(rawValue)[=\(shown)]"
        case .required(let shown, _): return "\(rawValue)=\(shown)"
        }
    }
}

/// The words after `--virtual-display-selftest`: a rate ("120"), a size in points ("800x830"), either order.
package enum SelfTestDisplay {
    package static func hz(_ word: String) -> Double? { Double(word).flatMap { (1...1000).contains($0) ? $0 : nil } }
    package static func points(_ word: String) -> (width: Int, height: Int)? {
        let parts = word.lowercased().split(separator: "x")
        guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]), w > 0, h > 0 else { return nil }
        return (w, h)
    }
    /// The first word that is neither, or a second of either; nil: none.
    package static func stray(_ words: [String]) -> String? {
        var rate = false, size = false
        for word in words {
            if hz(word) != nil, !rate { rate = true } else if points(word) != nil, !size { size = true } else { return word }
        }
        return nil
    }
}
