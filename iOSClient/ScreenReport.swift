#if DEBUG
import UIKit

/// DEBUG `-SillScreenReport <word>` (Scripts/harness-photos.sh --sweep; ContentView's contract): once the harness's screen
/// has come to rest the app writes what is on it to screen-report.json in its tmp folder, so that the sweep takes its photo then
/// instead of after a fixed wait, and can say what looks wrong with the layout without a picture to compare: every
/// accessibility element (its words, what it is, its place in the window's points) and every scroll view. `<word>` is the
/// launch's own, written back, so that a report of the launch before is never taken for this one's.
/// `-SillScreenReportAfter S`: not before S seconds, for a screen that opens something by itself after a while.
/// SwiftUI has elements only once the simulator was told that something reads them (as `-SillAXDump`); without
/// that the report comes all the same, with none. Reads only: nothing is drawn, changed or sent.
@MainActor enum ScreenReport {
    /// At rest: the same elements in the same places twice, this long apart; given up after `longest`, and said so.
    private static let step = 0.3, longest = 9.0
    private static var started = false

    static func start(screen: CGSize) {
        guard !started, let word = UserDefaults.standard.string(forKey: "SillScreenReport"), !word.isEmpty else { return }
        started = true
        let after = max(0.9, UserDefaults.standard.double(forKey: "SillScreenReportAfter"))
        DispatchQueue.main.asyncAfter(deadline: .now() + after) { look(word, screen, since: Date(), last: nil) }
    }

    private static func look(_ word: String, _ screen: CGSize, since: Date, last: NSDictionary?) {
        let now = onScreen()
        let atRest = last?.isEqual(now) == true
        guard atRest || Date().timeIntervalSince(since) > longest else {
            DispatchQueue.main.asyncAfter(deadline: .now() + step) { look(word, screen, since: since, last: now) }
            return
        }
        guard var report = now as? [String: Any] else { return }
        report["word"] = word
        report["atRest"] = atRest
        report["screen"] = [screen.width, screen.height]
        report["languages"] = Bundle.main.preferredLocalizations
        guard let data = try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]) else { return }
        // The app's own tmp: Documents is what the person sees in Files, and SillDocuments' alone.
        try? data.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("screen-report.json"), options: .atomic)
        print("screen report: \((report["elements"] as? [Any])?.count ?? 0) elements" + (atRest ? "" : ", still moving"))
    }

    /// What the window has now: its size and safe area, its scroll views, and its elements as VoiceOver finds them (an element,
    /// else its elements, else its subviews; of siblings of which one is modal, that one alone), each with the scroll view it
    /// is in and the part of it that shows there. In tenths of a point.
    private static func onScreen() -> NSDictionary {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return [:] }
        var elements: [[String: Any]] = [], scrolls: [[String: Any]] = [], known: [ObjectIdentifier: Int] = [:]
        var seen = Set<ObjectIdentifier>()

        /// The scroll view round a scroll view: a row that moves sideways in a page that moves down.
        func above(_ scroll: UIScrollView) -> UIScrollView? {
            sequence(first: scroll as UIView, next: \.superview).dropFirst().lazy.compactMap { $0 as? UIScrollView }.first
        }
        func number(_ scroll: UIScrollView) -> Int {
            if let n = known[ObjectIdentifier(scroll)] { return n }
            var one: [String: Any] = ["frame": numbers(scroll.convert(scroll.bounds, to: nil)),
                                      "content": [tenth(scroll.contentSize.width), tenth(scroll.contentSize.height)]]
            if let outer = above(scroll) { one["scroll"] = number(outer) }
            scrolls.append(one)
            known[ObjectIdentifier(scroll)] = scrolls.count - 1
            return scrolls.count - 1
        }
        /// The scroll view round an element: the first on the way up, through SwiftUI's own containers and then the views.
        func scroll(round element: NSObject) -> UIScrollView? {
            var at: NSObject? = element
            for _ in 0..<80 {
                guard let here = at else { return nil }
                if let found = here as? UIScrollView { return found }
                if let view = here as? UIView { at = view.superview; continue }
                let container = NSSelectorFromString("accessibilityContainer")
                at = here.responds(to: container) ? here.perform(container)?.takeUnretainedValue() as? NSObject : nil
            }
            return nil
        }
        func visit(_ object: NSObject, _ depth: Int, segment: Bool = false) {
            guard depth < 60, seen.count < 5000, !object.accessibilityElementsHidden, seen.insert(ObjectIdentifier(object)).inserted else { return }
            if object.isAccessibilityElement {
                let frame = object.accessibilityFrame
                var e: [String: Any] = ["frame": numbers(frame), "kind": kind(object.accessibilityTraits)]
                if let label = object.accessibilityLabel, !label.isEmpty { e["label"] = label }
                if let value = object.accessibilityValue, !value.isEmpty { e["value"] = value }
                if object.accessibilityTraits.contains(.notEnabled) { e["dimmed"] = true }
                if segment { e["segment"] = true }      // iOS's own control, at iOS's own size
                if let around = scroll(round: object) {
                    e["scroll"] = number(around)
                    var shown = frame, at: UIScrollView? = around
                    while let one = at { shown = shown.intersection(one.convert(one.bounds, to: nil)); at = above(one) }
                    e["shown"] = numbers(shown.isNull ? CGRect(origin: frame.origin, size: .zero) : shown)
                }
                elements.append(e)
                return
            }
            var children = (object.accessibilityElements ?? []).compactMap { $0 as? NSObject }
            if children.isEmpty {
                let count = object.accessibilityElementCount()
                if count != NSNotFound, count > 0 { children = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject } }
            }
            if children.isEmpty, let view = object as? UIView { children = view.subviews.filter { !$0.isHidden && $0.alpha > 0 } }
            if let modal = children.last(where: { $0.accessibilityViewIsModal }) { children = [modal] }
            children.forEach { visit($0, depth + 1, segment: segment || object is UISegmentedControl) }
        }
        visit(window, 0)
        let safe = window.safeAreaInsets
        return ["window": [tenth(window.bounds.width), tenth(window.bounds.height)],
                "safeArea": [safe.top, safe.left, safe.bottom, safe.right].map(tenth), "elements": elements, "scrolls": scrolls] as NSDictionary
    }

    private static func kind(_ traits: UIAccessibilityTraits) -> String {
        if #available(iOS 17.0, *), traits.contains(.toggleButton) { return "switch" }
        if traits.contains(.button) { return "button" }
        if traits.contains(.link) { return "link" }
        if traits.contains(.adjustable) { return "adjustable" }
        if traits.contains(.header) { return "header" }
        if traits.contains(.image) { return "image" }
        return traits.contains(.staticText) ? "text" : "other"
    }

    private static func tenth(_ x: CGFloat) -> Double { x.isFinite ? (Double(x) * 10).rounded() / 10 : 0 }
    private static func numbers(_ r: CGRect) -> [Double] { [r.minX, r.minY, r.width, r.height].map(tenth) }
}
#endif
