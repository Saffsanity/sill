import Foundation

/// The Language row in both apps' Settings (Noah, 2026-12-25: "Settings get a Language row that opens the system's own
/// language page for Sill? Suggested: yes - yes"): whether it shows, and the language it says. The system keeps the
/// choice, so there is no list of Sill's own: the row opens iOS's page for Sill, or macOS's Language & Region.
///
/// Pure: Foundation only, checked in Tests/checks/app-language.
public enum AppLanguage {
    /// The row's title in both apps.
    public static var title: String { String(localized: "Language") }

    /// What the row says: the language the app is in now, in its own name ("English", "日本語"); nil, no row, while the
    /// app has only one language (or none: the bare binary). `localizations` and `preferred` are the app's bundle's:
    /// what it has, and of those what the system chose for it, the first being the one shown.
    public static func shown(localizations: [String], preferred: [String]) -> String? {
        guard Set(localizations).subtracting(["Base"]).count > 1, let now = preferred.first else { return nil }
        return name(now)
    }

    /// This app's. Read once: iOS closes an app whose language changes, and on the Mac it changes at the next launch.
    public static let ofThisApp = shown(localizations: Bundle.main.localizations, preferred: Bundle.main.preferredLocalizations)

    /// A language's name in that language, begun with a capital as it stands alone ("Français"); its code where the
    /// system has no name for it.
    public static func name(_ language: String) -> String {
        let locale = Locale(identifier: language)
        guard let name = locale.localizedString(forIdentifier: language), let first = name.first else { return language }
        return String(first).uppercased(with: locale) + name.dropFirst()
    }

    /// Language & Region in System Settings. macOS has no link to its list of apps (the pane names no part of itself to
    /// open at, macOS 27.3), so the row's footnote says where that is.
    public static let macSettings = "x-apple.systempreferences:com.apple.Localization-Settings.extension"
}
