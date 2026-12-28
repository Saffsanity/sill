import Foundation

/// The Dark Mode key: the whole Mac between light and dark, by a call of macOS's own that Apple does not publish
/// (docs/PRIVATE-CALLS.md). Noah, 2026-12-27: "I think you can use the private call for now, and if it breaks in a future version, we
/// should have tooling that checks that and figure out a new solution." The published ways ask the person for a permission.
///
/// So it is never taken at its word: the call is looked up by its name (`SystemMacKeys`), a macOS without it offers no such key,
/// and after a press AppKit is asked what the Mac looks like now. Done is only what it says.
///
/// Pure (Foundation). Tests/checks/mac-keys; Tests/checks/private-calls looks the name up on the macOS it runs on.
struct MacAppearance: Sendable {
    typealias No = MacKeyPolicy.No

    static let library = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    /// `void SLSSetAppearanceThemeLegacy(BOOL dark)`, which writes of it on the web have had since 2018 (macOS 10.14).
    static let name = "SLSSetAppearanceThemeLegacy"

    /// Whether the Mac is dark now, as macOS tells every app.
    var isDark: @MainActor @Sendable () -> Bool
    /// The call; made off the main thread.
    var set: @Sendable (Bool) async -> Void
    var pause: @Sendable (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    /// How long the Mac has to look the other way: thirty looks, a tenth of a second apart.
    static let every = 0.1, looks = 30

    /// Light to dark or back: nil once the Mac looks so. With the log's line.
    func flip() async -> (no: No?, line: String) {
        let dark = await !isDark()
        await set(dark)
        for n in 0...Self.looks {
            if n > 0 { await pause(Self.every) }
            if await isDark() == dark {
                return (nil, "Dark Mode: \(Self.name) asked for \(Self.word(dark)), and the Mac is \(Self.word(dark)) after \(String(format: "%.1f", Double(n) * Self.every)) s.")
            }
        }
        return (No(.failed), "Dark Mode: \(Self.name) was found and asked for \(Self.word(dark)), but the Mac is still \(Self.word(!dark)). This macOS may not let Sill do that any more (docs/PRIVATE-CALLS.md).")
    }
    static func word(_ dark: Bool) -> String { dark ? "dark" : "light" }

    static func missing(macOS: String) -> String {
        "Dark Mode: macOS \(macOS) has no \(name), so no device is offered the Dark Mode key. It needs a new way (docs/PRIVATE-CALLS.md)."
    }
}
