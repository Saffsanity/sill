#if DEBUG
import CoreGraphics
import Foundation
import UIKit

/// `-SillSettingsGo '<s> <step>[; …]'` (DEBUG, ContentView's harness): Settings' own moves, s seconds after the pane
/// appears, each by the path a finger's takes, since the harness photographs one still a launch and nothing puts a finger on
/// a simulator. With `-SillSlowMotion F` a photo at a wait shows one frame of a move. A step is
/// * `open <page>` — that menu's row tapped (a `SettingsMenus.Page`: `touch`, `sound`…);
/// * `back` — a page's "‹ Settings";
/// * `scroll <page>|<row>` — the rows scrolled so that menu's row, or that group of rows (a `SettingsMenus.Row`:
///   `fullScreen`, `version`…), stands in the middle, as a finger would leave them;
/// * `swipe <0…1>` — a finger's swipe in from the leading edge, holding the page drawn back that share of the width;
/// * `lift` — that finger lifted: the page goes back;
/// * `roll <s>` — the rows scrolled up and down for that long, a step at each refresh, as a finger that never rests would
///   (FullRate.roll), for the frames' count (`-SillMoveFrames 1`);
/// * `touch` — says whose rows a finger in the middle of the screen would land on now (`SettingsTouch`): the first screen's from
///   the moment a page is told to go;
/// * `rest <pt>` — those rows let go of by a finger so that they would stop that far down (past the end: at it), through the
///   scroll view's own question of where to stop (SettingsFold): the console says where they do;
/// * `turn <W>x<H> [laptop|book]` — the pane laid out as on a stream screen that size, folded across the middle of its longer
///   side as those poses are, at the top leading corner of this one: a turn or a fold while a page is open, on a still
///   simulator;
/// * the search (SettingsSearch): `seek <words>` — typed in it (nothing: cleared); `reach <setting>` — the name over what was found
///   tapped, so its menu opens at that setting;
/// * Favorites (SettingsFavorites): `add` — Add a Favorite; `type <words>` — typed in its search; `pick <setting>` — a line of it
///   tapped (a `SettingsMenus.Setting`: `touchMode`, `mute`…); `shut` — its Done; `edit` — Edit, and Done again; `minus <setting>` —
///   that row's minus, so Delete shows; `carry <setting> <pt>` — that row held by its handle so far from its place;
///   `finger <setting> <pt>[ <pt>…]` — a finger on that row's handle, by the handle's own code: down, so far in turn (up negative),
///   half a second's rest after each, and it stays; the console says where it and the row are; `up` — it lifts.
enum SettingsHarness {
    /// `-SillFavorites none|three|many|<names>`: Favorites for this run alone, nothing kept; a setting's name each, a comma between.
    static let favorites: String? = UserDefaults.standard.string(forKey: "SillFavorites").map {
        switch $0 {
        case "none": return ""
        case "three": return "touchMode,touchController,functionKeys"
        case "many": return "touchMode,touchController,functionKeys,mute,trackpadSpeed,textFields,smoothing,statsForNerds,microphone,recording,connectionTest,appIcon"
        default: return $0
        }
    }

    enum Step: Equatable {
        case open(SettingsMenus.Page)
        case back
        case scrollToMenu(SettingsMenus.Page)
        case scrollToRow(SettingsMenus.Row)
        case swipe(CGFloat)
        case lift
        case roll(Double)
        case touch
        case rest(CGFloat)
        case turn(CGSize, FoldInfo)
        case seek(String)
        case reach(SettingsMenus.Setting)
        case add, shut, edit
        case type(String)
        case pick(SettingsMenus.Setting)
        case minus(SettingsMenus.Setting)
        case carry(SettingsMenus.Setting, CGFloat)
        case finger(SettingsMenus.Setting, [CGFloat])
        case up
    }

    struct Timed: Equatable {
        let at: Double
        let step: Step
    }

    /// The steps in time's order; what it cannot read is said on the console and left out.
    static func parse(_ raw: String) -> [Timed] {
        raw.split(separator: ";").compactMap { part -> Timed? in
            let words = part.split(separator: " ").map(String.init)
            guard words.count >= 2, let at = Double(words[0]), let step = reading(words[1], Array(words.dropFirst(2))) else {
                print("harness: -SillSettingsGo: not a step: \(part)")
                return nil
            }
            return Timed(at: at, step: step)
        }
        .sorted { $0.at < $1.at }
    }

    private static func reading(_ verb: String, _ rest: [String]) -> Step? {
        let what = rest.first, folded = rest.count > 1
        let setting = what.flatMap(SettingsMenus.Setting.init(rawValue:))
        switch verb {
        case "seek": return .seek(rest.joined(separator: " "))
        case "reach": return setting.map(Step.reach)
        case "add": return .add
        case "shut": return .shut
        case "edit": return .edit
        case "type": return .type(rest.joined(separator: " "))
        case "pick": return setting.map(Step.pick)
        case "minus": return setting.map(Step.minus)
        case "carry": return setting.map { .carry($0, CGFloat(rest.count > 1 ? Double(rest[1]) ?? 0 : 0)) }
        case "finger": return setting.map { .finger($0, rest.dropFirst().compactMap { Double($0) }.map { CGFloat($0) }) }
        case "up": return .up
        case "open": return what.flatMap(SettingsMenus.Page.init(rawValue:)).map(Step.open)
        case "back": return .back
        case "scroll":
            if let page = what.flatMap(SettingsMenus.Page.init(rawValue:)) { return .scrollToMenu(page) }
            return what.flatMap(SettingsMenus.Row.init(rawValue:)).map(Step.scrollToRow)
        case "swipe": return what.flatMap { Double($0) }.map { Step.swipe(CGFloat($0)) }
        case "lift": return .lift
        case "touch": return .touch
        case "rest": return what.flatMap { Double($0) }.map { Step.rest(CGFloat($0)) }
        case "roll": return what.flatMap { Double($0) }.map(Step.roll)
        case "turn":
            let sides = (what ?? "").split(separator: "x").compactMap { Double($0) }
            guard sides.count == 2 else { return nil }
            let size = CGSize(width: sides[0], height: sides[1])
            return .turn(size, folded ? .known(DuoPosture.standInFold(size)) : .known(nil))
        default: return nil
        }
    }

    /// Plays this launch's steps through `play`, once: Settings opened again (`-SillSettingsToggleAt`) plays none.
    @MainActor private static var played = false
    @MainActor static func run(_ play: @MainActor (Step) -> Void) async {
        guard !played else { return }
        played = true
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

/// `-SillSettingsGo`'s `touch`: the scroll view under the middle of the window, by UIKit's own search, which asks SwiftUI whose the
/// place is. Each has a number, in the order they were first met.
@MainActor enum SettingsTouch {
    private static var met: [ObjectIdentifier] = []

    /// The scroll view under the middle of the window, and that place.
    private static func rows() -> (at: CGPoint, view: UIScrollView?)? {
        guard let window = UIApplication.shared.connectedScenes.flatMap({ ($0 as? UIWindowScene)?.windows ?? [] }).first(where: \.isKeyWindow) else { return nil }
        let at = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        var view = window.hitTest(at, with: nil)
        while let here = view, !(here is UIScrollView) { view = here.superview }
        return (at, view as? UIScrollView)
    }

    /// `rest`: a finger drags them, lifts at rest, and they go where the scroll view's delegate, SwiftUI, says.
    static func letGo(_ down: CGFloat) {
        guard let rows = rows()?.view else { print("rest: no rows"); return }
        let furthest = max(0, rows.contentSize.height + rows.adjustedContentInset.bottom - rows.bounds.height)
        let would = min(max(0, down), furthest)
        var to = CGPoint(x: rows.contentOffset.x, y: would)
        let asked = rows.delegate?.responds(to: #selector(UIScrollViewDelegate.scrollViewWillEndDragging(_:withVelocity:targetContentOffset:))) == true
        rows.delegate?.scrollViewWillBeginDragging?(rows)
        rows.delegate?.scrollViewWillEndDragging?(rows, withVelocity: .zero, targetContentOffset: &to)
        rows.delegate?.scrollViewDidEndDragging?(rows, willDecelerate: false)
        rows.setContentOffset(to, animated: false)
        print("rest: would stop at \(Int(would)) of \(Int(furthest)), stops at \(String(format: "%.1f", Double(to.y)))\(asked ? "" : ", nobody asked")")
    }

    static func say() {
        guard let (at, view) = rows() else { return }
        guard let rows = view else { print("touch: at \(at): no rows"); return }
        let id = ObjectIdentifier(rows)
        if !met.contains(id) { met.append(id) }
        print("touch: at \(at): rows \(met.firstIndex(of: id)! + 1), \(Int(rows.contentSize.height)) pt of them")
    }
}

/// One suspect each of a move of Settings' that is short of the screen's rate, taken away (docs/full-rate-plan.md, "Reading it on a
/// device"); each says itself on the console as it is used.
enum SettingsTry {
    private static func on(_ key: String, _ value: String) -> Bool {
        guard UserDefaults.standard.string(forKey: key) == value else { return false }
        print("settings try: -\(key) \(value)")
        return true
    }
    /// `-SillSettingsPlain 1`: each group of rows a plain card, none of its controls.
    static let plain = on("SillSettingsPlain", "1")
    /// `-SillSettingsFade 0`: the rows' edges not faded, so nothing is masked.
    static let unfaded = on("SillSettingsFade", "0")
    /// `-SillSettingsStill 0`: what is inside a screen animated by what moves it.
    static let animated = on("SillSettingsStill", "0")
    /// `-SillSettingsSpring 1`: SwiftUI's spring, over when it says so, as until 2026-12-24.
    static let spring = on("SillSettingsSpring", "1")
    /// `-SillSettingsScrollTo 1`: the rows scrolled to their place as the pane appears, and made twice to see whether they fit, as
    /// until 2026-12-24.
    static let scrolled = on("SillSettingsScrollTo", "1")
}
#endif
