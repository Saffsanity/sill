import Foundation

/// The Mac's version of Sill in its Bonjour TXT record, `v` (#496, Sill for Mac 0.8.0): the connect screen shows it
/// beside how the device reaches the Mac, "Wi‑Fi · 0.7.1", so a Mac on an older build is told apart before connecting.
/// A release says its version ("0.8.0"); a nightly says its build too ("0.8.0 (1712)"). A Mac before 0.8.0, SillHost
/// and the bare binary (whose version is "dev") advertise none, and their rows show nothing extra.
///
/// Additive: a device before 0.8.0 reads only `r` and `p` and skips `v`. The record is the network's to read and
/// anyone's to forge, so a device shows a value only in exactly this form (digits and dots, a build in parentheses),
/// never other words, and nothing a Mac's row does depends on it.
///
/// Pure: Foundation only, checked in Tests/checks/version-txt.
public enum VersionTXT {
    /// The TXT key.
    public static let key = "v"

    /// What a Mac advertises: its version ("0.8.0"), with its build for a nightly ("0.8.0 (1712)"); nil when the version
    /// is not one (`dev`, empty) or is too long to be one. A build that is not digits is left out.
    public static func value(version: String?, build: String?, nightly: Bool) -> String? {
        guard let version, isVersion(version) else { return nil }
        guard nightly, let build, isBuild(build) else { return version }
        return "\(version) (\(build))"
    }

    /// What a device shows from a record's `v`: the value when it is in `value`'s form, else nil (a later Mac's other
    /// form, a forged or broken one).
    public static func shown(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let parts = raw.split(separator: " ", omittingEmptySubsequences: false)
        if parts.count == 1 { return isVersion(raw) ? raw : nil }
        guard parts.count == 2, isVersion(String(parts[0])), parts[1].hasPrefix("("), parts[1].hasSuffix(")"),
              isBuild(String(parts[1].dropFirst().dropLast())) else { return nil }
        return raw
    }

    /// A row's word with the version beside it, in the same quiet words: "Wi‑Fi · 0.8.0". Only beside a word that says
    /// how the device reaches the Mac (`saysRoute`: "Wired", "Wi‑Fi", "Direct"), never beside "Not paired" or
    /// "Update Sill"; the word alone without a version.
    public static func beside(_ word: String, version: String?, saysRoute: Bool) -> String {
        guard saysRoute, let version else { return word }
        return "\(word) · \(version)"
    }

    /// VoiceOver's: ", Sill 0.8.0" after the row's label, under the same rule; "" otherwise.
    public static func spoken(version: String?, saysRoute: Bool) -> String {
        guard saysRoute, let version else { return "" }
        return ", Sill \(version)"
    }

    /// "0.8.0", "1.0", "10.12.3.4": two to four numbers of one to four ASCII digits, dot between.
    static func isVersion(_ s: String) -> Bool {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        return (2...4).contains(parts.count) && parts.allSatisfy { (1...4).contains($0.count) && $0.allSatisfy(isDigit) }
    }

    /// "1712": one to nine ASCII digits.
    static func isBuild(_ s: String) -> Bool { (1...9).contains(s.count) && s.allSatisfy(isDigit) }

    static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
}
