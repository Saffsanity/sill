#if DEBUG
import Foundation

/// `-SillSettingsGo '<s> <step>[; …]'` (DEBUG, ContentView's harness): Settings' own moves, s seconds after the pane
/// appears, each by the path a finger's takes, since the harness photographs one still a launch and nothing puts a finger on
/// a simulator. With `-SillSlowMotion F` a photo at a wait shows one frame of a move. A step is
/// * `open <page>` — that menu's row tapped (a `SettingsMenus.Page`: `touch`, `sound`…);
/// * `back` — a page's "‹ Settings";
/// * `scroll <page>|<row>` — the rows scrolled so that menu's row, or that group of rows (a `SettingsMenus.Row`:
///   `fullScreen`, `version`…), stands in the middle, as a finger would leave them;
/// * `swipe <0…1>` — a finger's swipe in from the leading edge, holding the page drawn back that share of the width;
/// * `lift` — that finger lifted: the page goes back.
enum SettingsHarness {
    enum Step: Equatable {
        case open(SettingsMenus.Page)
        case back
        case scrollToMenu(SettingsMenus.Page)
        case scrollToRow(SettingsMenus.Row)
        case swipe(CGFloat)
        case lift
    }

    struct Timed: Equatable {
        let at: Double
        let step: Step
    }

    /// The steps in time's order; what it cannot read is said on the console and left out.
    static func parse(_ raw: String) -> [Timed] {
        raw.split(separator: ";").compactMap { part -> Timed? in
            let words = part.split(separator: " ").map(String.init)
            guard words.count >= 2, let at = Double(words[0]), let step = reading(words[1], words.count > 2 ? words[2] : nil) else {
                print("harness: -SillSettingsGo: not a step: \(part)")
                return nil
            }
            return Timed(at: at, step: step)
        }
        .sorted { $0.at < $1.at }
    }

    private static func reading(_ verb: String, _ what: String?) -> Step? {
        switch verb {
        case "open": return what.flatMap(SettingsMenus.Page.init(rawValue:)).map(Step.open)
        case "back": return .back
        case "scroll":
            if let page = what.flatMap(SettingsMenus.Page.init(rawValue:)) { return .scrollToMenu(page) }
            return what.flatMap(SettingsMenus.Row.init(rawValue:)).map(Step.scrollToRow)
        case "swipe": return what.flatMap { Double($0) }.map { Step.swipe(CGFloat($0)) }
        case "lift": return .lift
        default: return nil
        }
    }

    /// Plays this launch's steps through `play`.
    @MainActor static func run(_ play: @MainActor (Step) -> Void) async {
        var now = 0.0
        for timed in parse(UserDefaults.standard.string(forKey: "SillSettingsGo") ?? "") {
            if timed.at > now {
                try? await Task.sleep(for: .seconds(timed.at - now))
                now = timed.at
            }
            guard !Task.isCancelled else { return }
            print("harness: settings: \(timed.step) at \(timed.at) s")
            play(timed.step)
        }
    }
}
#endif
