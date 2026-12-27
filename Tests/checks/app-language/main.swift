// Sources/StreamProtocol/AppLanguage.swift on its own, then its two rows and the iOS app's two Info.plist files as text
// (the arguments, in run.sh's order).
import Foundation

typealias A = AppLanguage
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }

// MARK: - When it shows

check("two languages: the one Sill is in, in its own name", A.shown(localizations: ["en", "ja"], preferred: ["en"]) == "English"
      && A.shown(localizations: ["en", "ja"], preferred: ["ja", "en"]) == "日本語")
check("one language: no row", A.shown(localizations: ["en"], preferred: ["en"]) == nil)
check("none (the bare binary): no row", A.shown(localizations: [], preferred: ["en"]) == nil && A.shown(localizations: [], preferred: []) == nil)
check("Base is no language", A.shown(localizations: ["Base", "en"], preferred: ["en"]) == nil
      && A.shown(localizations: ["Base", "en", "ja"], preferred: ["en"]) == "English")
check("one said twice is one", A.shown(localizations: ["en", "en"], preferred: ["en"]) == nil)
check("three", A.shown(localizations: ["en", "ja", "de"], preferred: ["de"]) == "Deutsch")
check("nothing chosen: no row", A.shown(localizations: ["en", "ja"], preferred: []) == nil)
check("this check has no languages, so no row", A.ofThisApp == nil)

// MARK: - The names

for (code, name) in ["en": "English", "ja": "日本語", "de": "Deutsch", "fr": "Français", "es": "Español", "ru": "Русский", "zh-Hans": "简体中文"] {
    check("\(code): \(name)", A.name(code) == name)
}
check("a capital by the language's own rule", A.name("tr") == "Türkçe" && A.name("pt-BR").hasPrefix("Português"))
check("no name: the code", A.name("qqx").lowercased() == "qqx")
check("the title", A.title == "Language")
check("Language & Region's own link", A.macSettings == "x-apple.systempreferences:com.apple.Localization-Settings.extension" && URL(string: A.macSettings) != nil)

// MARK: - The two rows

let args = Array(CommandLine.arguments.dropFirst())
func text(_ i: Int) -> String { args.count > i ? (try? String(contentsOfFile: args[i], encoding: .utf8)) ?? "" : "" }
/// `source` from `start` to the first line that is only `end`.
func part(_ source: String, from start: String, to end: String) -> String {
    guard let a = source.range(of: start), let b = source.range(of: "\n\(end)\n", range: a.upperBound..<source.endIndex) else { return "" }
    return String(source[a.lowerBound..<b.lowerBound])
}
let panel = text(0), panes = text(1)
// The group's lines and the row itself, which Favorites and the search show too (SettingsMenus.Setting.language).
let row = part(panel, from: "@ViewBuilder private var languageRow: some View {", to: "    }") + part(panel, from: "@ViewBuilder private var languageControl: some View {", to: "    }")
check("the row in its group", row.contains("one(.language)") && panel.contains("case .language: return AnyView(languageControl)"))
check("the device's row: only with a language to say, opening Sill's page in the Settings app", row.contains("if let language = AppLanguage.ofThisApp {")
      && row.contains("URL(string: UIApplication.openSettingsURLString)") && row.contains("AdaptiveRow(title: AppLanguage.title, since: nil)") && row.contains("Text(language)"))
check("VoiceOver: its name, the language, where it goes", row.contains(".accessibilityLabel(AppLanguage.title)") && row.contains(".accessibilityValue(language)")
      && row.contains(".accessibilityHint(Self.languageHint)"))
check("its footnote says how to get iOS's choice", row.contains("Footnote(text: Self.languageFooter)")
      && panel.contains("If Language isn’t there, first add a second language in the Settings app under General › Language & Region.\")"))
check("never on a Mac running the iPad app", panel.contains("h.language = AppLanguage.ofThisApp != nil && !Self.onAMac\n"))
let mac = part(panes, from: "struct LanguageSection: View {", to: "}")
check("General's row: only with a language to say", panes.contains("if let language = previewLanguage ?? AppLanguage.ofThisApp { LanguageSection(language: language) }"))
check("it says the language and opens Language & Region", mac.contains("LabeledContent(AppLanguage.title) { Text(language) }") && mac.contains("URL(string: AppLanguage.macSettings)"))
check("its footnote says where macOS's list is", mac.contains("under Applications in Language & Region: click +, then choose Sill and a language."))
check("no list of Sill's own, on either", !row.isEmpty && !mac.isEmpty && !(row + mac).contains("Picker") && !(row + mac).contains("AppleLanguages"))
for i in [2, 3] {
    let plist = (try? PropertyListSerialization.propertyList(from: Data(text(i).utf8), format: nil)) as? [String: Any]
    check("\(args.count > i ? args[i] : "?") asks Settings for Language with one language set too", plist?["UIPrefersShowingLanguageSettings"] as? Bool == true)
}

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
