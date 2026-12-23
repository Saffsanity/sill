// iOSClient/AaButton.swift: Hide Aa When It Can’t Be Used (README.md).
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if !ok { fails += 1; print("FAIL", name) } else { passes += 1; print("ok  ", name) } }
typealias A = AaButton

check("off unless turned on, its own key", !A.defaultOn && A.key == "Sill.hideAaUnusable")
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

// The words.
check("the switch's name", A.Copy.title == "Hide Aa When It Can’t Be Used")
check("its line: what Aa is for, where it goes, that it comes back", A.Copy.footnote
      == "Aa works on windows only. With this on it leaves the bar on the Desktop, instead of dimming, and comes back with the next window.")

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
