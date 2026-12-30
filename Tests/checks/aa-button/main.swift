// iOSClient/AaButton.swift: Hide Aa When It Can’t Be Used, and the text size Aa keeps (README.md).
import Foundation
import SwiftUI

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }
typealias A = AaButton

check("on unless turned off, its own key", A.defaultOn && A.key == "Sill.hideAaUnusable")
// What a device that ran an earlier Sill has stored, read as the stream screen and Settings read it (their @AppStorage line:
// settings-menus). The key is written only as the switch is touched.
let suite = "sill-aa-button-check-\(ProcessInfo.processInfo.processIdentifier)"
let store = UserDefaults(suiteName: suite)!
func hides() -> Bool { AppStorage(wrappedValue: A.defaultOn, A.key, store: store).wrappedValue }
check("the switch never touched: hidden, and reading it stores nothing", hides() && store.object(forKey: A.key) == nil)
store.set(false, forKey: A.key)
check("turned on once and off again: it stays off, Aa dims", !hides())
store.set(true, forKey: A.key)
check("turned on by hand: it stays on", hides())
store.set("0", forKey: A.key)
check("-Sill.hideAaUnusable 0: off for that run", !hides())
store.removePersistentDomain(forName: suite)
check("a second's wait", A.hold == 1)

// What Aa can do, from what streams.
func use(_ s: StreamSource, full: Bool = false, locked: Bool = false) -> A.Use {
    A.Use(selectable: TextScale.selectable(streaming: s, fullScreen: full) && !locked, streaming: s)
}
check("a window: usable", use(.window(102)) == .usable && use(.window(0)) == .usable)
check("a window in the Mac's full screen, the off-console view, the Desktop: something it does not size",
      use(.window(102), full: true) == .unusable && use(.window(102), locked: true) == .unusable && use(.desktop) == .unusable
      && use(.desktop, locked: true) == .unusable)
check("nothing streams", use(.none) == .nothing && use(.none, locked: true) == .nothing)

// The rule, every case.
for u in [A.Use.usable, .nothing, .unusable] { for held in [true, false] { for ruler in [true, false] {
    check("the switch off: always in the bar (\(u), \(held), \(ruler))", A.inBar(hides: false, use: u, held: held, rulerOpen: ruler))
    let want = ruler || u == .usable || u == .nothing && held
    check("on: \(u), held \(held), ruler \(ruler): \(want)", A.inBar(hides: true, use: u, held: held, rulerOpen: ruler) == want)
} } }
check("the ruler shut unless said otherwise", !A.inBar(hides: true, use: .unusable, held: true))

// Sessions: what streams, and for how long; `held` as AaFollows keeps it. Whether the bar has Aa at each step's start and end.
func session(_ steps: [(StreamSource, Double)]) -> [Bool] {
    var held = false, out: [Bool] = []
    for (source, seconds) in steps {
        let u = use(source)
        out.append(A.inBar(hides: true, use: u, held: held))        // drawn before `held` hears of it
        held = A.held(after: u, was: held)
        out.append(A.inBar(hides: true, use: u, held: held))
        if u == .nothing, seconds >= A.hold { held = false }
        out.append(A.inBar(hides: true, use: u, held: held))
    }
    return out
}
let w = StreamSource.window(102), w2 = StreamSource.window(103)
check("a connection that starts on the Desktop never shows it", session([(.none, 0.4), (.desktop, 5), (.none, 5), (.desktop, 5)]).allSatisfy { !$0 })
check("the Desktop, a window, the Desktop: there with the window, at once both ways", session([(.desktop, 5), (w, 5), (.desktop, 5)])
      == [false, false, false, true, true, true, false, false, false])
check("one window after another: it stays", session([(w, 5), (w2, 5), (w, 1)]).allSatisfy { $0 })
check("a window off the list for a moment: nothing moves", session([(w, 5), (.none, 0.4), (w, 5)]).allSatisfy { $0 })
check("a window closed: gone after the wait", session([(w, 5), (.none, 3)]) == [true, true, true, true, true, false])
check("the Desktop, then nothing: not back for a moment", session([(w, 5), (.desktop, 0.2), (.none, 3)]).suffix(6).allSatisfy { !$0 })

// The text size Aa was set to, kept on this device (issue #788).
typealias K = KeptTextSize
check("the text size: its own key", K.key == "Sill.textSize" && K.key != A.key)
let kept = UserDefaults(suiteName: suite)!
kept.removePersistentDomain(forName: suite)
check("the text size: a device that never set Aa, new or from an earlier Sill, starts at Off, and reading keeps nothing",
      K.load(from: kept) == nil && kept.object(forKey: K.key) == nil)
/// A connection: Aa starts at what is kept, is set to each of `sets` in turn, and the connection ends. Aa at its start and end.
func connection(_ sets: [Double?], offersOff: Bool = true) -> (start: Double?, end: Double?) {
    let start = K.load(from: kept)
    for s in sets { K.keep(s, offersOff: offersOff, in: kept) }
    return (start, sets.last ?? start)
}
for offersOff in [true, false] {
    for s in TextScale.scales where offersOff || s != 1 {
        kept.removePersistentDomain(forName: suite)
        let first = connection([0.5, s], offersOff: offersOff), dropped = connection([], offersOff: offersOff), later = connection([], offersOff: offersOff)
        check("the text size \(TextScale.title(at: s)) set, the connection dropped, then a new launch: still \(TextScale.title(at: s)) (Off \(offersOff ? "" : "not ")offered)",
              first.start == nil && first.end == s && dropped.start == s && later.start == s)
    }
}
_ = connection([1.25, nil])
check("the text size: slid back to Off, it starts at Off", connection([]).start == nil && kept.object(forKey: K.key) == nil)
_ = connection([1.25]); _ = connection([1], offersOff: false)
check("the text size: back to 1× on the Mac's virtual display is an untouched Aa: 1× there, and Off for a window in place",
      connection([]).start == nil && TextScale.position(of: K.load(from: kept), offered: false) == 1)
check("the text size: only 1× is, and only where the ruler has no Off", TextScale.scales.allSatisfy { K.toKeep($0, offersOff: true) == $0 }
      && TextScale.scales.filter { K.toKeep($0, offersOff: false) == nil } == [1] && K.toKeep(nil, offersOff: false) == nil)
check("the text size: read as a launch argument gives it", K.scale(stored: "1.25") == 1.25 && K.scale(stored: "off") == nil)
check("the text size: one between Aa's own goes to the nearest", K.scale(stored: 1.3) == 1.25 && K.scale(stored: 0.6) == 0.5)
check("the text size: nothing Aa never sets", [0, 0.25, 0.49, 1.51, 40, -1, Double.nan, Double.infinity].allSatisfy { K.scale(stored: $0) == nil }
      && K.scale(stored: Data()) == nil && K.scale(stored: nil) == nil)
kept.removePersistentDomain(forName: suite)

// And the stream screen, made anew for every connection, starts at it and keeps it (its text; `SILL_CHECK_SOURCES`: a mutant's).
let folder = ProcessInfo.processInfo.environment["SILL_CHECK_SOURCES"] ?? "iOSClient"
let screen = (try? String(contentsOfFile: folder + "/StreamScreen.swift", encoding: .utf8)) ?? ""
check("the stream screen starts at the kept text size", screen.contains("@State private var textScale: Double? = KeptTextSize.load()\n")
      && screen.contains("_textScale = State(initialValue: textScale ?? KeptTextSize.load())\n"))
check("the stream screen keeps what Aa is set to", screen.contains(".onChange(of: textScale) { _, scale in client.noteAction(); keepTextSize(scale) }\n")
      && screen.contains("        KeptTextSize.keep(scale, offersOff: client.textScaleOffersOff)\n"))

// The words.
check("the switch's name", A.Copy.title == "Hide Aa When It Can’t Be Used")
check("its line: what Aa is for, where it goes, that it comes back, what off does", A.Copy.footnote
      == "Aa changes a window’s text size, so it can’t do anything on the Desktop. With this on, it’s hidden there and comes back with your next window. With it off, it just dims.")

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
