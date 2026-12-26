// HardwareKeyboardPolicy (iOSClient/HardwareKeyboardPolicy.swift) on its own: when the stream's input
// view holds the keyboard for a hardware keyboard, when the person's own keyboard is up, and what each
// event does (docs/hardware-keyboard-plan.md §2). Put through a model of what InputOverlayProxy and
// UIKit do with its answers (`Sim`: the current view's first responder, confirmations, another
// responder taking the keyboard, UIKit giving it back), scenario by scenario with the exact actions,
// then 20,000 random sessions against the plan's invariants:
//   I1 a hardware keyboard's hold only with a keyboard attached, a view in a window and nothing open;
//   I2 what the rule says is held is what UIKit has;
//   I3 the person's own keyboard comes only from the person (the button, a restore) or UIKit giving
//      back the person's own;
//   I4 every moment that should take it takes it (a view joining, a keyboard attaching, the last
//      taker closing, the button);
//   I5 another responder's keyboard is not fought until the next moment;
//   I6 the rule never takes the person's own away (a keyboard coming or going, a taker opening).
// And PointerScroll (#130, PR #217): a trackpad's or a wheel's scroll, every event of it at the pointer, its
// readings added up, as measured in the simulator, then 10,000 random scrolls in that model.
//   swiftc -O iOSClient/HardwareKeyboardPolicy.swift Tests/checks/hardware-keyboard/main.swift -o check && ./check
import CoreGraphics
import Foundation

typealias P = HardwareKeyboardPolicy
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) {
    if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") }
}

// MARK: - The proxy and UIKit, as a model

/// What can happen to the stream screen and its input view.
enum Event: CustomStringConvertible, Equatable {
    case join            // a view joins a window: a session's start, a rotation, a reconnect
    case leave           // the current view leaves its window
    case attach(Bool)    // GameController: a keyboard attached, or the last one went
    case takers(Set<P.Taker>)   // what is open now (the stream screen sends it on every change, and the rule sees repeats too)
    case toggle          // the Keyboard button
    case show(Bool)      // setKeyboard(shown:): a restore of the person's keyboard, or a taker taking it down
    case otherTakes      // another responder (a text field the rule does not know) takes the keyboard
    case givesBack       // UIKit makes the view first responder by itself

    var description: String {
        switch self {
        case .join: return "join"
        case .leave: return "leave"
        case .attach(let a): return a ? "attach" : "detach"
        case .takers(let t): return "takers{\(t.map(\.rawValue).sorted().joined(separator: ","))}"
        case .toggle: return "toggle"
        case .show(let s): return "show(\(s))"
        case .otherTakes: return "otherTakes"
        case .givesBack: return "givesBack"
        }
    }
}

struct Sim {
    var policy: P
    // The truth, as UIKit and the stream screen have it.
    var attached: Bool
    var takers: Set<P.Taker> = []
    var inWindow = false
    /// The current view's first responder and its input views: none, the hardware keyboard's, the person's.
    var responder: P.Hold = .none
    /// Every action, in order, for the scenarios.
    var actions: [P.Action] = []
    var problems: [String] = []
    /// The event under way, and whether it issued a take.
    var event: Event = .join
    var took = false

    init(attached: Bool) {
        self.attached = attached
        policy = P(attached: attached)
    }

    /// The proxy: each action done as UIKit does it, its confirmation told back at once.
    mutating func perform(_ list: [P.Action]) {
        for action in list {
            actions.append(action)
            switch action {
            case .take(let automatic):
                took = true
                guard inWindow else { problems.append("\(event): take with no view in a window"); continue }
                responder = automatic ? .automatic : .own
                perform(policy.became(automatic: automatic))
            case .makeOwn:
                guard responder != .none else { problems.append("\(event): makeOwn with nothing held"); continue }
                responder = .own
            case .makeAutomatic:
                guard responder != .none else { problems.append("\(event): makeAutomatic with nothing held"); continue }
                responder = .automatic
            case .letGo:
                guard responder != .none else { continue }
                responder = .none
                policy.resigned()
            case .makeOwnWhenPlaced:
                // The standing hold's swap, a moment later (these scenarios run without it).
                guard responder != .none else { problems.append("\(event): makeOwnWhenPlaced with nothing held"); continue }
                responder = .own
            case .claimWindow:
                // Only as the picture comes back from Picture in Picture, which these scenarios never start.
                problems.append("\(event): claimWindow with no Picture in Picture")
            }
        }
    }

    mutating func apply(_ e: Event) {
        event = e
        took = false
        switch e {
        case .join:
            inWindow = true
            responder = .none   // a new view; the old one's resignation is the old view's (the proxy drops it)
            perform(policy.joined())
        case .leave:
            inWindow = false
            responder = .none
            policy.left()
        case .attach(let a):
            attached = a
            perform(policy.keyboard(attached: a))
        case .takers(let t):
            takers = t
            perform(policy.takers(t))
        case .toggle:
            perform(policy.toggled())
        case .show(let s):
            perform(policy.shown(s))
        case .otherTakes:
            guard responder != .none else { return }
            responder = .none
            policy.resigned()
        case .givesBack:
            guard inWindow, responder == .none else { return }
            // The view asks the rule for the kind before it becomes first responder (its input view).
            responder = policy.unpromptedKind
            perform(policy.became(automatic: nil))
        }
    }

    var wanted: Bool { inWindow && attached && takers.isEmpty }
}

/// A scenario: events from a fresh rule, then the actions they made and the state.
func run(_ events: [Event], attached: Bool = true) -> Sim {
    var sim = Sim(attached: attached)
    for e in events { sim.apply(e) }
    return sim
}

let none: Set<P.Taker> = []

// MARK: - Scenarios

// A session's start: with a keyboard the view takes it for the keyboard, not as the person's.
do {
    let s = run([.join])
    check("start with a keyboard: the hardware keyboard's hold", s.actions == [.take(automatic: true)] && s.policy.hold == .automatic && !s.policy.isOwn)
    let n = run([.join], attached: false)
    check("start with no keyboard: nothing", n.actions.isEmpty && n.policy.hold == .none)
    check("wantsAutomatic: on screen, attached, nothing open", s.policy.wantsAutomatic && !n.policy.wantsAutomatic)
}
// A keyboard attaching and going mid-session.
do {
    var s = run([.join], attached: false)
    s.apply(.attach(true))
    check("a keyboard attaching: taken", s.actions == [.take(automatic: true)] && s.policy.hold == .automatic)
    s.actions = []
    s.apply(.attach(false))
    check("the keyboard going: let go", s.actions == [.letGo] && s.policy.hold == .none)
    s.actions = []
    s.apply(.attach(false))
    check("a second detach: nothing", s.actions.isEmpty)
}
// The person's own keyboard stays when the keyboard goes (they asked for it).
do {
    var s = run([.join, .toggle])
    check("the button over the hardware keyboard's hold: the person's", s.actions == [.take(automatic: true), .makeOwn] && s.policy.isOwn)
    s.actions = []
    s.apply(.attach(false))
    check("the keyboard going with the person's up: it stays", s.actions.isEmpty && s.policy.isOwn)
}
// The Settings panel, as StreamScreen does it: taken down, then the taker; closed: the taker goes.
do {
    var s = run([.join])
    s.actions = []
    s.apply(.show(false)); s.apply(.takers([.settings]))
    check("Settings opening: let go", s.actions == [.letGo] && s.policy.hold == .none)
    s.actions = []
    s.apply(.takers(none))
    check("Settings closing: taken again for the keyboard", s.actions == [.take(automatic: true)] && s.policy.hold == .automatic && !s.policy.isOwn)
}
// The Settings panel over the person's own keyboard: put back as theirs, not taken for the keyboard.
do {
    var s = run([.join, .toggle])
    s.actions = []
    s.apply(.show(false)); s.apply(.takers([.settings]))
    check("Settings over the person's: let go", s.actions == [.letGo])
    s.actions = []
    s.apply(.show(true)); s.apply(.takers(none))
    check("Settings closing: the person's back, nothing more", s.actions == [.take(automatic: false)] && s.policy.isOwn)
}
// The drawer and the Menus pull-down never took the person's own keyboard, and still do not; the
// hardware keyboard's hold lets go while they are open and comes back after.
for taker in [P.Taker.drawer, .menus] {
    var s = run([.join])
    s.actions = []
    s.apply(.takers([taker]))
    check("\(taker) opening: the keyboard's hold lets go", s.actions == [.letGo])
    s.actions = []
    s.apply(.takers(none))
    check("\(taker) closing: taken again", s.actions == [.take(automatic: true)])
    var own = run([.join, .toggle])
    own.actions = []
    own.apply(.takers([taker]))
    check("\(taker) opening over the person's: it stays", own.actions.isEmpty && own.policy.isOwn)
    own.apply(.takers(none))
    check("\(taker) closing over the person's: still theirs", own.actions.isEmpty && own.policy.isOwn)
}
// The tour and the pairing overlay: put away first (StreamScreen's putAwayForOverlay), then open.
for taker in [P.Taker.tour, .pairing] {
    var s = run([.join])
    s.actions = []
    s.apply(.show(false)); s.apply(.takers([taker]))
    check("\(taker): let go", s.actions == [.letGo] && s.policy.hold == .none)
    s.actions = []
    s.apply(.takers(none))
    check("\(taker) ending: taken again for the keyboard", s.actions == [.take(automatic: true)] && !s.policy.isOwn)
}
// One taker giving way to another (the Apps button closes Settings and opens the drawer): nothing.
do {
    var s = run([.join, .show(false), .takers([.settings])])
    s.actions = []
    s.apply(.takers([.drawer]))
    check("Settings giving way to the drawer: nothing taken", s.actions.isEmpty && s.policy.hold == .none)
}
// A keyboard attaching while something is open: taken only when it closes.
do {
    var s = run([.join, .takers([.drawer])], attached: false)
    s.actions = []
    s.apply(.attach(true))
    check("a keyboard attaching with the drawer open: nothing yet", s.actions.isEmpty)
    s.apply(.takers(none))
    check("then the drawer closing: taken", s.actions == [.take(automatic: true)])
}
// The Keyboard button in each state.
do {
    var s = run([.join], attached: false)
    s.actions = []
    s.apply(.toggle)
    check("the button with nothing held and no keyboard: the person's (the software keyboard)", s.actions == [.take(automatic: false)] && s.policy.isOwn)
    s.actions = []
    s.apply(.toggle)
    check("again, no keyboard: let go", s.actions == [.letGo] && s.policy.hold == .none)
    var k = run([.join])
    k.actions = []
    k.apply(.toggle)
    check("the button over the keyboard's hold: the person's, in place", k.actions == [.makeOwn] && k.policy.isOwn)
    k.actions = []
    k.apply(.toggle)
    check("again with the keyboard: back to the keyboard's, in place (the software keyboard goes, keys go on)",
          k.actions == [.makeAutomatic] && k.policy.hold == .automatic && !k.policy.isOwn)
    var t = run([.join, .takers([.drawer])])
    t.actions = []
    t.apply(.toggle)
    check("the button with the drawer open: the person's", t.actions == [.take(automatic: false)] && t.policy.isOwn)
    t.actions = []
    t.apply(.toggle)
    check("again with the drawer still open: let go (the keyboard's hold waits for it to close)", t.actions == [.letGo])
}
// setKeyboard(shown: true) over the keyboard's hold (DEBUG -SillKeyboard 1, a restore): the person's.
do {
    var s = run([.join])
    s.actions = []
    s.apply(.show(true))
    check("show over the keyboard's hold: the person's, in place", s.actions == [.makeOwn] && s.policy.isOwn)
    s.actions = []
    s.apply(.show(true))
    check("show over the person's: nothing", s.actions.isEmpty)
    var n = run([.join], attached: false)
    n.actions = []
    n.apply(.show(false))
    check("taken down with nothing held: nothing", n.actions.isEmpty)
}
// Another responder takes the keyboard: not fought, not even by a repeat of what is already so.
do {
    var s = run([.join, .otherTakes])
    s.actions = []
    s.apply(.attach(true)); s.apply(.takers(none)); s.apply(.show(false))
    check("after another responder took it: no take on repeats", s.actions.isEmpty && s.policy.hold == .none)
    s.apply(.takers([.drawer])); s.apply(.takers(none))
    check("then a taker closing: taken back", s.actions == [.take(automatic: true)])
}
// UIKit gives the keyboard back by itself (after a presentation): what the view held.
do {
    var s = run([.join, .takers([.menus])])
    s.actions = []
    s.apply(.givesBack)
    check("given back while the menus are open: counted as the keyboard's, and let go", s.actions == [.letGo] && s.policy.hold == .none)
    s.apply(.takers(none))
    s.actions = []
    s.apply(.otherTakes)
    s.apply(.givesBack)
    check("given back with nothing open: the keyboard's again", s.actions.isEmpty && s.policy.hold == .automatic && !s.policy.isOwn)
    var o = run([.join, .toggle, .otherTakes])
    o.actions = []
    o.apply(.givesBack)
    check("the person's given back: theirs", o.actions.isEmpty && o.policy.isOwn)
    check("unpromptedKind: what the view last held", o.policy.unpromptedKind == .own)
}
// A new view knows nothing of the old one's: given the keyboard by UIKit with no keyboard attached, it
// is the person's, whatever the old view held.
do {
    var s = run([.join, .otherTakes])   // the old view held the keyboard's, then lost it
    s.apply(.attach(false))
    s.apply(.join)                      // a rotation's new view
    s.actions = []
    s.apply(.givesBack)
    check("a new view given the keyboard with none attached: the person's", s.actions.isEmpty && s.policy.isOwn)
}
// A rotation: the new view joins and takes it (the old one's resignation is dropped by the proxy).
do {
    var s = run([.join])
    s.actions = []
    s.apply(.join)
    check("a rotation: the new view takes it", s.actions == [.take(automatic: true)] && s.policy.hold == .automatic)
    var o = run([.join, .toggle])
    o.actions = []
    o.apply(.join)
    check("a rotation over the person's: the new view takes it for the keyboard (the person's goes, as before)",
          o.actions == [.take(automatic: true)] && !o.policy.isOwn)
    var n = run([.join, .toggle], attached: false)
    n.apply(.join)
    check("a rotation over the person's with no keyboard: nothing held (as before)", n.policy.hold == .none)
}
// The view leaving: nothing held, and nothing taken while none is in a window.
do {
    var s = run([.join, .leave])
    check("the view leaving: nothing held", s.policy.hold == .none && !s.policy.onScreen)
    s.actions = []
    s.apply(.attach(false)); s.apply(.attach(true)); s.apply(.takers([.drawer])); s.apply(.takers(none))
    check("no view in a window: nothing taken", s.actions.isEmpty)
    s.apply(.join)
    check("a view again: taken", s.actions == [.take(automatic: true)])
}
// The descriptions the console prints.
check("actions read", P.Action.take(automatic: true).description == "take (hardware keyboard)"
      && P.Action.take(automatic: false).description == "take (the person's)" && P.Action.letGo.description == "let go")

// MARK: - Random sessions

struct Rng {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        var z = state
        z = (z ^ (z >> 33)) &* 0xff51afd7ed558ccd
        return z ^ (z >> 33)
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
}

var rng = Rng(state: 0x6B65_7962_6F61_7264)
var violations: [String: Int] = [:]
var firstViolation: [String: String] = [:]
func violated(_ what: String, _ detail: @autoclosure () -> String) {
    violations[what, default: 0] += 1
    if firstViolation[what] == nil { firstViolation[what] = detail() }
}
var events = 0, automaticHolds = 0, ownHolds = 0, fights = 0
for session in 0..<20_000 {
    var sim = Sim(attached: rng.chance(70))
    var history: [Event] = []
    /// Another responder has the keyboard and no moment has come since.
    var otherHolds = false
    if rng.chance(85) { sim.apply(.join); history.append(.join) }
    for _ in 0..<(10 + rng.below(50)) {
        let e: Event
        switch rng.below(13) {
        case 0: e = .join
        case 1: e = rng.chance(30) ? .leave : .join
        case 2, 3: e = .attach(rng.chance(55))
        case 4, 5:
            var t = sim.takers
            let taker = P.Taker.allCases[rng.below(P.Taker.allCases.count)]
            if t.contains(taker) { t.remove(taker) } else { t.insert(taker) }
            e = .takers(t)
        case 6: e = .takers(rng.chance(50) ? none : sim.takers)   // a close of everything, or a repeat
        case 7, 8: e = .toggle
        case 9: e = .show(rng.chance(50))
        case 10: e = .otherTakes
        case 11: e = .givesBack
        default: e = .takers(sim.takers.isEmpty ? [.drawer] : none)
        }
        let before = sim.responder
        let wasOwn = sim.policy.isOwn
        let lastHeld = sim.policy.lastHeld
        let wantedBefore = sim.wanted
        let attachedBefore = sim.attached
        let takersBefore = sim.takers
        sim.apply(e)
        history.append(e)
        events += 1
        let trail = { history.suffix(12).map(\.description).joined(separator: " ") }
        if sim.responder == .automatic { automaticHolds += 1 }
        if sim.responder == .own { ownHolds += 1 }
        for p in sim.problems { violated("the proxy asked for the impossible", "session \(session): \(p): \(trail())") }
        sim.problems = []
        // I1
        if sim.responder == .automatic, !(sim.attached && sim.inWindow && sim.takers.isEmpty) {
            violated("I1 a keyboard's hold without its conditions", "session \(session): attached \(sim.attached), in a window \(sim.inWindow), open \(sim.takers): \(trail())")
        }
        // I2
        if sim.policy.hold != sim.responder {
            violated("I2 the rule and UIKit disagree", "session \(session): rule \(sim.policy.hold), UIKit \(sim.responder): \(trail())")
        }
        // I3
        if sim.responder == .own, before != .own {
            let fromPerson: Bool
            switch e {
            case .toggle, .show(true): fromPerson = true
            case .givesBack: fromPerson = lastHeld == .own || (lastHeld == .none && !wantedBefore)
            default: fromPerson = false
            }
            if !fromPerson { violated("I3 the person's own made by the rule", "session \(session): \(e) made it the person's: \(trail())") }
        }
        // I4: the moments
        let moment: Bool
        switch e {
        case .join: moment = true
        case .attach(let a): moment = a && !attachedBefore
        case .takers(let t): moment = t.isEmpty && !takersBefore.isEmpty
        case .toggle: moment = before == .own
        default: moment = false
        }
        if moment, sim.wanted, sim.responder == .none {
            violated("I4 a moment that did not take it", "session \(session): \(e) left it untaken: \(trail())")
        }
        // I5
        if case .otherTakes = e, before != .none { otherHolds = true }
        if moment || e == .toggle || e == .show(true) || e == .givesBack || e == .leave { otherHolds = false }
        if otherHolds, sim.took {
            fights += 1
            violated("I5 another responder's keyboard fought", "session \(session): \(e) took it back: \(trail())")
        }
        // I6
        if wasOwn {
            let mayEnd: Bool
            switch e {
            case .toggle, .show(false), .otherTakes, .leave, .join: mayEnd = true
            default: mayEnd = false
            }
            if !mayEnd, !sim.policy.isOwn {
                violated("I6 the person's own taken away by the rule", "session \(session): \(e) ended it: \(trail())")
            }
        }
    }
}
for (what, count) in violations.sorted(by: { $0.key < $1.key }) {
    check("\(what): \(count) times; first: \(firstViolation[what] ?? "")", false)
}
check("20,000 random sessions, \(events) events (\(automaticHolds) after-states with the keyboard's hold, \(ownHolds) with the person's): every invariant",
      violations.isEmpty && automaticHolds > 10_000 && ownHolds > 10_000)

// MARK: - PointerScroll (#130, PR #217): a trackpad's or a wheel's scroll goes where the pointer was

func near(_ a: CGPoint, _ b: CGPoint, _ tolerance: CGFloat = 0.000_1) -> Bool {
    abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
}
/// What the scroll path sends for a run of totals (InputOverlayView's `scrolled(to:at:)`, which diffs each
/// against the last one it sent, starting from nothing as a pan begins): one delta per total.
func sent(_ totals: [CGPoint]) -> [CGPoint] {
    var last = CGPoint.zero
    return totals.map { t in defer { last = t }; return CGPoint(x: t.x - last.x, y: t.y - last.y) }
}
/// A scroll through the rule: the pan's first location and reading, then the later readings. The place
/// after each event, and the totals.
func run(_ location: CGPoint, _ first: CGPoint, _ later: [CGPoint], into scroll: inout PointerScroll) -> (places: [CGPoint], totals: [CGPoint]) {
    scroll.began(at: location, reading: first)
    var places = [scroll.at], totals = [scroll.total]
    for r in later { scroll.moved(r); places.append(scroll.at); totals.append(scroll.total) }
    return (places, totals)
}
do {
    // The simulator (iOS 27.0, keyrig): three notches of a wheel over a pointer at 458.79,308.79. UIKit's
    // pan began at y 311.79 with 3 pt in its translation, then changed at 314.79 and 317.79 (6 and 9 pt), and
    // ended 0.2 s later where it was; zeroed after every reading, its readings were 3, 3, 3 and 0.
    var s = PointerScroll()
    let (places, totals) = run(CGPoint(x: 458.79, y: 311.79), CGPoint(x: 0, y: 3), [CGPoint(x: 0, y: 3), CGPoint(x: 0, y: 3), .zero], into: &s)
    check("three notches: every event at the pointer (458.79,308.79), not where the pan ran to",
          places.allSatisfy { near($0, CGPoint(x: 458.79, y: 308.79)) })
    check("three notches: 3, 6, 9 and 9 pt so far", zip(totals, [3.0, 6, 9, 9]).allSatisfy { near($0, CGPoint(x: 0, y: $1)) })
    check("three notches: the scroll path sends 3, 3, 3 pt and nothing at the end",
          zip(sent(totals), [3.0, 3, 3, 0]).allSatisfy { near($0, CGPoint(x: 0, y: $1)) })
}
do {
    // A lone notch: the pan began with the notch already in it and ended with no change (the plan's
    // lone-notch fix): the notch goes out, at the pointer.
    var s = PointerScroll()
    let (places, totals) = run(CGPoint(x: 200, y: 103), CGPoint(x: 0, y: 3), [.zero], into: &s)
    check("a lone notch: 3 pt, at the pointer", near(totals.last!, CGPoint(x: 0, y: 3)) && places.allSatisfy { near($0, CGPoint(x: 200, y: 100)) })
}
do {
    // Phased scroll events through the same pan in the simulator, zeroed after each reading: 7.10, 7.90,
    // 10.00, 5.88, 7.09, 7.03 and 0 (UIKit's own translation 7.10, 15.00, 25.00, 30.88, 37.97, 45.00, 45.00),
    // the pan beginning at y 315.89 over the pointer at 308.79.
    var s = PointerScroll()
    let readings: [CGFloat] = [7.90, 10.00, 5.88, 7.09, 7.03, 0]
    let (places, totals) = run(CGPoint(x: 458.79, y: 315.89), CGPoint(x: 0, y: 7.10), readings.map { CGPoint(x: 0, y: $0) }, into: &s)
    check("a phased scroll: at the pointer throughout", places.allSatisfy { near($0, CGPoint(x: 458.79, y: 308.79)) })
    check("a phased scroll: 45 pt in all, as UIKit's own translation had it", near(totals.last!, CGPoint(x: 0, y: 45), 0.001))
    check("a phased scroll: the scroll path sends each reading as it came",
          zip(sent(totals), [7.10] + readings).allSatisfy { near($0, CGPoint(x: 0, y: $1), 0.001) })
}
do {
    // Both ways at once, and a second scroll: it starts afresh from where the pointer is then.
    var s = PointerScroll()
    let first = run(CGPoint(x: 100, y: 200), CGPoint(x: -4, y: 2), [CGPoint(x: -6, y: 3), CGPoint(x: -1, y: -0.5)], into: &s)
    check("a diagonal scroll: at 104,198 throughout", first.places.allSatisfy { near($0, CGPoint(x: 104, y: 198)) })
    check("a diagonal scroll: -11, 4.5 in all", near(first.totals.last!, CGPoint(x: -11, y: 4.5)))
    let second = run(CGPoint(x: 300, y: 50), CGPoint(x: 0, y: -5), [CGPoint(x: 0, y: -5)], into: &s)
    check("the next scroll: from its own pointer (300,55) with nothing of the last one",
          second.places.allSatisfy { near($0, CGPoint(x: 300, y: 55)) } && near(second.totals.last!, CGPoint(x: 0, y: -10)))
}
do {
    // 10,000 random scrolls in the simulator's model (the pan's location = the pointer + UIKit's own running
    // translation; the readings, zeroed each time, whatever moved since the last): the place is the pointer
    // throughout, the total UIKit's own translation, and what the scroll path sends is each reading.
    var rng = SystemRandomNumberGenerator()
    var s = PointerScroll()
    var bad = 0, events = 0
    for _ in 0..<10_000 {
        let pointer = CGPoint(x: CGFloat.random(in: 0...1400, using: &rng), y: CGFloat.random(in: 0...1000, using: &rng))
        let n = Int.random(in: 1...40, using: &rng)
        let readings = (0..<n).map { _ in CGPoint(x: CGFloat.random(in: -30...30, using: &rng), y: CGFloat.random(in: -60...60, using: &rng)) }
        var uikit = readings[0]
        s.began(at: CGPoint(x: pointer.x + uikit.x, y: pointer.y + uikit.y), reading: readings[0])
        var totals = [s.total]
        if !near(s.at, pointer, 0.001) { bad += 1 }
        for r in readings.dropFirst() {
            uikit = CGPoint(x: uikit.x + r.x, y: uikit.y + r.y)
            s.moved(r)
            events += 1
            totals.append(s.total)
            if !near(s.at, pointer, 0.001) || !near(s.total, uikit, 0.001) { bad += 1 }
        }
        if !zip(sent(totals), readings).allSatisfy({ near($0, $1, 0.001) }) { bad += 1 }
    }
    check("10,000 random scrolls (\(events) later events): at the pointer, UIKit's own total, each reading sent as it came", bad == 0)
}

// MARK: - The standing hold (keys-flash): no hardware keyboard, the view holds the keyboard all session

do {
    // The session's start takes it with nothing drawn; the button swaps input views both ways and never asks
    // UIKit for a new first responder.
    var p = P(attached: false, standing: true)
    let start = p.joined()
    _ = p.became(automatic: true)
    let up = p.toggled()
    let upHold = p.hold
    let down = p.toggled()
    check("standing: the start takes the keyboard with nothing drawn", start == [.take(automatic: true)])
    check("standing: the button brings the person's keyboard by a swap", up == [.makeOwn] && upHold == .own && p.wantsAutomatic)
    check("standing: the button takes it down by a swap, still held", down == [.makeAutomatic] && p.hold == .automatic)
    // A hardware keyboard coming and going changes nothing while the hold stands.
    let attach = p.keyboard(attached: true)
    let detach = p.keyboard(attached: false)
    check("standing: a hardware keyboard attached, then gone: still held, nothing done", attach.isEmpty && detach.isEmpty && p.hold == .automatic)
    // Settings opens: let go. It closes: taken again with nothing drawn.
    let open = p.takers([.settings])
    p.resigned()
    let closed = p.takers([])
    check("standing: something open lets go, the last one closed takes it again", open == [.letGo] && closed == [.take(automatic: true)])
    // The person's keyboard, put down by iOS itself (the keyboard's own hide key): the next press takes it again.
    _ = p.became(automatic: true)
    _ = p.toggled()
    p.resigned()
    let again = p.toggled()
    let placed = p.became(automatic: true)
    check("standing: after iOS takes the person's keyboard down, the button takes it with nothing drawn, then swaps",
          again == [.take(automatic: true)] && placed == [.makeOwnWhenPlaced] && p.hold == .own)
    // Settings opens over the person's keyboard (taken down), closes, and puts it back: never a fresh ask.
    _ = p.shown(false); p.resigned(); _ = p.takers([.settings])
    let reopened = p.takers([])
    _ = p.became(automatic: true)
    check("standing: Settings closed takes the keyboard with nothing drawn", reopened == [.take(automatic: true)] && p.hold == .automatic)
    check("standing: the person's keyboard put back after Settings is a swap", p.shown(true) == [.makeOwn] && p.hold == .own)
    // The same, with the put-back arriving before the takers empty (nobody holds it yet).
    _ = p.shown(false); p.resigned(); _ = p.takers([.settings])
    let early = p.shown(true)
    let then = p.became(automatic: true)
    check("standing: put back while Settings still counts as open: taken with nothing drawn, then swapped",
          early == [.take(automatic: true)] && then == [.makeOwnWhenPlaced] && p.hold == .own)
    _ = p.takers([])
    // UIKit gives the keyboard back by itself after the person's was up: nothing drawn, then the swap.
    p.resigned()
    check("standing: a first responder UIKit gives back is taken with nothing drawn", p.unpromptedKind == .automatic)
    check("standing: and the person's keyboard it had comes back by a swap", p.became(automatic: nil) == [.makeOwnWhenPlaced] && p.hold == .own)
    // No event under the standing hold ever asks for the person's keyboard with a new first responder.
    var rng = SystemRandomNumberGenerator()
    var fresh = 0
    for _ in 0..<5_000 {
        var r = P(attached: Bool.random(using: &rng), standing: true)
        var acts: [P.Action] = []
        for _ in 0..<30 {
            switch Int.random(in: 0..<9, using: &rng) {
            case 0: acts += r.joined()
            case 1: r.left()
            case 2: acts += r.toggled()
            case 3: acts += r.shown(Bool.random(using: &rng))
            case 4: acts += r.takers(Bool.random(using: &rng) ? [] : [.drawer])
            case 5: acts += r.keyboard(attached: Bool.random(using: &rng))
            case 6: acts += r.became(automatic: Bool.random(using: &rng) ? true : nil)
            case 7: r.resigned()
            default: acts += r.toggled()
            }
        }
        if acts.contains(.take(automatic: false)) { fresh += 1 }
    }
    check("standing: 5,000 random sessions: the person's keyboard is never asked for with a new first responder", fresh == 0)
    // Picture in Picture (keyboard-flash): nothing holds the keyboard while its window has the picture.
    do {
        // The session's hold: let go as it starts, not taken by the view iOS makes anew in the background, back at its end.
        var p = P(attached: false, standing: true)
        _ = p.joined(); _ = p.became(automatic: true)
        let out = p.picture(out: true)
        p.resigned()
        check("picture out: the hold lets go as Picture in Picture starts", out == [.letGo] && p.pictureOut && !p.wantsAutomatic)
        check("picture out: said twice, nothing more", p.picture(out: true).isEmpty)
        check("picture out: a view made anew in the background takes nothing", p.joined().isEmpty && p.hold == .none)
        check("picture out: Settings closing, a keyboard attached: nothing taken",
              p.takers([.settings]).isEmpty && p.takers([]).isEmpty && p.keyboard(attached: true).isEmpty)
        _ = p.keyboard(attached: false)
        check("picture out: a first responder UIKit gives back is let go", p.became(automatic: nil) == [.letGo])
        p.resigned()
        check("picture back: the window is claimed, then the hold taken again, with nothing drawn",
              p.picture(out: false) == [.claimWindow, .take(automatic: true)])
        _ = p.became(automatic: true)
        check("picture back: the keyboard stays down", p.hold == .automatic)
        check("picture back: said twice, nothing more", p.picture(out: false).isEmpty)
        // The person's own was up: it comes back, by a swap, through a view made anew.
        _ = p.toggled()
        let ownOut = p.picture(out: true)
        p.resigned(); p.left(); _ = p.joined()
        let ownBack = p.picture(out: false)
        let swap = p.became(automatic: true)
        check("picture back: the person's keyboard comes back, by a swap once placed",
              ownOut == [.letGo] && ownBack == [.claimWindow, .take(automatic: true)] && swap == [.makeOwnWhenPlaced] && p.hold == .own)
        // Said again while it is out (the stream screen says it as it shows): the person's is not forgotten.
        _ = p.picture(out: true); p.resigned()
        let again = p.picture(out: true)
        _ = p.picture(out: false)
        check("picture out, said again: the person's keyboard still comes back", again.isEmpty && p.became(automatic: true) == [.makeOwnWhenPlaced])
        // Taken down while the picture is out: it stays down, and an earlier time's is not brought back.
        _ = p.picture(out: true); p.resigned()
        _ = p.shown(false)
        _ = p.picture(out: false); _ = p.became(automatic: true)
        check("picture back: a keyboard taken down meanwhile stays down", p.hold == .automatic)
        // Asked for while the picture is out (a text field on the Mac): nothing then, up as it comes back.
        _ = p.picture(out: true); p.resigned()
        let asked = p.shown(true)
        let back = p.picture(out: false)
        check("picture out: the person's keyboard asked for waits for the picture",
              asked.isEmpty && back == [.claimWindow, .take(automatic: true)] && p.became(automatic: true) == [.makeOwnWhenPlaced])
        // Asked for and not yet there as the picture goes out: still wanted after.
        var w = P(attached: false, standing: true)
        _ = w.joined(); _ = w.became(automatic: true); w.resigned()
        _ = w.toggled()
        _ = w.picture(out: true)
        _ = w.picture(out: false)
        check("picture back: a keyboard asked for just before it left comes back", w.became(automatic: true) == [.makeOwnWhenPlaced])
        // With nobody holding it and Settings open: nothing to let go of, nothing taken back.
        var n = P(attached: false, standing: true)
        _ = n.joined(); _ = n.became(automatic: true); _ = n.takers([.settings]); n.resigned()
        check("picture out and back with Settings open: nothing let go of, nothing taken, the window claimed all the same",
              n.picture(out: true).isEmpty && n.picture(out: false) == [.claimWindow])
        check("picture back: Settings closed later takes it", n.takers([]) == [.take(automatic: true)])
        // Without the standing hold and with no keyboard: the person's own alone, put away and back.
        var o = P(attached: false)
        _ = o.joined(); _ = o.toggled(); _ = o.became(automatic: false)
        let away = o.picture(out: true); o.resigned()
        check("not standing: the person's keyboard goes and comes back",
              away == [.letGo] && o.picture(out: false) == [.claimWindow, .take(automatic: false)])
        // Ended behind: the rule hears that the picture is back only with the view in a window whose scene is in front.
        check("picture back: told only with a view in a window in front (ended behind, the keyboard waits for the front)",
              P.pictureIsBack(inWindow: true, sceneInFront: true) && !P.pictureIsBack(inWindow: true, sceneInFront: false)
                  && !P.pictureIsBack(inWindow: false, sceneInFront: true) && !P.pictureIsBack(inWindow: false, sceneInFront: false))
        // Until it is told, the picture counts as out: a view iOS makes anew behind takes nothing, and neither does Settings closing.
        var behind = P(attached: false, standing: true)
        _ = behind.joined(); _ = behind.became(automatic: true)
        _ = behind.picture(out: true); behind.resigned()
        behind.left()
        check("picture ended behind and not yet told: a view made anew takes nothing, then front: claimed and taken",
              behind.joined().isEmpty && behind.takers([.settings]).isEmpty && behind.takers([]).isEmpty
                  && behind.picture(out: false) == [.claimWindow, .take(automatic: true)])
        // The window is claimed only with a view in one, and first: a session that ended while the picture was out claims none.
        var gone = P(attached: false, standing: true)
        _ = gone.joined(); _ = gone.became(automatic: true)
        _ = gone.picture(out: true); gone.resigned(); gone.left()
        check("picture back with no view in a window: nothing claimed, nothing taken", gone.picture(out: false).isEmpty)
        // Random sessions: whatever happens while the picture is out, no action takes the keyboard or draws one.
        var rng = SystemRandomNumberGenerator()
        var bad = 0, claimed = 0, backs = 0
        for _ in 0..<5_000 {
            var r = P(attached: Bool.random(using: &rng), standing: Bool.random(using: &rng))
            for _ in 0..<40 {
                let act: [P.Action]
                switch Int.random(in: 0..<10, using: &rng) {
                case 0: act = r.joined()
                case 1: r.left(); act = []
                case 2: act = r.toggled()
                case 3: act = r.shown(Bool.random(using: &rng))
                case 4: act = r.takers(Bool.random(using: &rng) ? [] : [.drawer])
                case 5: act = r.keyboard(attached: Bool.random(using: &rng))
                case 6: act = r.pictureOut || r.hold == .none ? r.became(automatic: nil) : []
                case 7, 8: act = r.picture(out: Bool.random(using: &rng))
                default: r.resigned(); act = []
                }
                if act.contains(.letGo) { r.resigned() }
                for a in act { if case .take(let automatic) = a { _ = r.became(automatic: automatic) } }
                if r.pictureOut, r.hold != .none || act.contains(where: { $0 != .letGo }) { bad += 1 }
                // The window is claimed by nothing but the picture coming back, once, before whatever is taken.
                let claims = act.filter { $0 == .claimWindow }.count
                if claims > 1 || (claims == 1 && (act.first != .claimWindow || r.pictureOut || !r.onScreen)) { claimed += 1 }
                if claims == 1 { backs += 1 }
            }
        }
        check("picture out: 5,000 random sessions: never held, never taken while it is", bad == 0)
        check("picture back: in those sessions the window is claimed only as the picture comes back to a view, and first (\(backs) times)",
              claimed == 0 && backs > 1_000)
    }
    // Without the standing hold and without a keyboard: as before, nothing taken at the start, a detach lets go.
    var q = P(attached: false)
    check("not standing, no keyboard: nothing taken at the start", q.joined().isEmpty && !q.wantsAutomatic)
    var r = P(attached: true)
    _ = r.joined(); _ = r.became(automatic: true)
    check("not standing: the last keyboard gone lets its hold go", r.keyboard(attached: false) == [.letGo])
}

// MARK: - The record's marks (KeyboardReportSpace; keyboard-flash-2): the frames of Noah's iPhone Duo on 2026-12-25

do {
    typealias S = KeyboardReportSpace
    func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
    let upright = CGSize(width: 669, height: 951), sideways = CGSize(width: 951, height: 669), cover = CGSize(width: 466, height: 678)
    // A keyboard's place on the screen: up, hidden under the foot, a line at the foot, the laptop pose's page, the holder's point.
    let own: [(CGRect, CGSize)] = [(r(0, 624, 669, 327), upright), (r(0, 621, 669, 330), upright), (r(0, 951, 669, 327), upright),
                                   (r(0, 951, 669, 0), upright), (r(0, 455.5, 669, 495.5), upright), (r(0, 950, 669, 1), upright),
                                   (r(0, 428, 951, 241), sideways), (r(0, 669, 951, 0), sideways), (r(0, 424, 951, 245), sideways),
                                   (r(0, 678, 466, 0), cover), (r(0, 416, 466, 262), cover)]
    check("the record: a keyboard up, hidden under the foot, a line at the foot and the laptop pose's page are this screen's",
          own.allSatisfy { S.onScreen($0.0, screen: $0.1) && !S.elsewhere($0.0, screen: $0.1) })
    // Picture in Picture's window, as the reports of 2026-12-23, 12-24 and 12-25 had it, and a turn's in-between frame.
    let others: [(CGRect, CGSize)] = [(r(254, 0, 327, 653), upright), (r(500, 0, 178, 274), upright), (r(0, 408, 653, 0), upright),
                                      (r(-187, 270, 653, 0), upright), (r(528, 798, 467, 0), upright), (r(0, 171, 274, 0), upright),
                                      (r(0, 567, 935, 0), sideways), (r(765, 562, 664, 0), sideways), (r(512, 101, 166, 0), sideways),
                                      (r(0, 669, 669, 241), upright)]
    check("the record: Picture in Picture's frames and a turn's in-between one are marked, each of the ten",
          others.allSatisfy { !S.onScreen($0.0, screen: $0.1) && S.elsewhere($0.0, screen: $0.1) })
    check("the record: a line at the foot of a narrower window is not this screen's", S.elsewhere(r(0, 951, 654, 0), screen: upright))
    check("the record: a keyboard off the leading edge is not this screen's", S.elsewhere(r(282, 624, 669, 327), screen: upright))
    check("the record: the frame a screen had before a turn is not this screen's",
          S.elsewhere(r(0, 951, 669, 0), screen: sideways) && S.elsewhere(r(0, 669, 951, 0), screen: upright))
    check("the record: nowhere (0,0 0×0) is no frame to mark, and nothing is marked without a frame or a screen",
          S.nowhere(.zero) && !S.elsewhere(.zero, screen: upright) && !S.elsewhere(nil, screen: upright)
              && !S.elsewhere(r(254, 0, 327, 653), screen: nil) && !S.elsewhere(r(254, 0, 327, 653), screen: .zero))
    check("the record: a line at the origin as wide as the screen is somewhere, and so is anything with a size or a place",
          !S.nowhere(r(0, 0, 669, 0)) && !S.nowhere(r(0, 951, 0, 0)) && !S.nowhere(r(0, 0, 0, 327)) && !S.nowhere(r(254, 0, 0, 0)))
    // FROM THE TOP: only a keyboard that begins there. The day's five openings that ended in the other window's space
    // and the three before them all began as a line at the screen's foot.
    let upKeyboard = r(0, 624, 669, 327)
    check("the record: the standing hold's line at the foot is not the top (2026-12-25: 72 lines marked so, none of them was)",
          !S.fromTheTop(begin: r(0, 951, 669, 0), end: upKeyboard) && !S.fromTheTop(begin: r(0, 951, 669, 0), end: r(254, 0, 327, 653))
              && !S.fromTheTop(begin: r(0, 669, 951, 0), end: r(0, 428, 951, 241)))
    check("the record: from nowhere, or with no begin frame, is the top",
          S.fromTheTop(begin: .zero, end: upKeyboard) && S.fromTheTop(begin: nil, end: upKeyboard))
    check("the record: from nowhere to the laptop pose's page is the top too", S.fromTheTop(begin: .zero, end: r(0, 455.5, 669, 495.5)))
    check("the record: from above the screen is the top", S.fromTheTop(begin: r(0, -241, 951, 241), end: r(0, 428, 951, 241)))
    check("the record: a keyboard reopened while it goes, and a switch of keyboards, are not the top",
          !S.fromTheTop(begin: r(0, 669, 951, 241), end: r(0, 428, 951, 241)) && !S.fromTheTop(begin: r(0, 555, 669, 396), end: r(0, 456, 669, 496)))
    check("the record: one that begins in the picture's space is not the top (it is marked as another's)",
          !S.fromTheTop(begin: r(0, 567, 935, 0), end: r(0, 424, 951, 245)) && S.elsewhere(r(0, 567, 935, 0), screen: sideways))
}

// MARK: - Running the iPad app on a Mac (ProcessInfo.processInfo.isiOSAppOnMac, #129)

check("isAttached: on a Mac (isiOSAppOnMac), attached even before GameController reports a keyboard",
      P.isAttached(coalesced: false, isiOSAppOnMac: true, override: nil))
check("isAttached: on an iPad or iPhone, follows GameController's coalesced keyboard",
      !P.isAttached(coalesced: false, isiOSAppOnMac: false, override: nil)
        && P.isAttached(coalesced: true, isiOSAppOnMac: false, override: nil))
check("isAttached: DEBUG -SillHardwareKeyboard override wins on both iPad and Mac",
      !P.isAttached(coalesced: true, isiOSAppOnMac: true, override: false)
        && P.isAttached(coalesced: false, isiOSAppOnMac: false, override: true))
// Every case: GameController's keyboard or none, a Mac or not, and the override's three states.
do {
    var wrong: [String] = []
    for coalesced in [false, true] {
        for onMac in [false, true] {
            for override in [Bool?.none, false, true] {
                let want = override ?? (coalesced || onMac)
                if P.isAttached(coalesced: coalesced, isiOSAppOnMac: onMac, override: override) != want {
                    wrong.append("coalesced \(coalesced), Mac \(onMac), override \(override.map { $0 ? "1" : "0" } ?? "none")")
                }
            }
        }
    }
    check("isAttached, all 12 cases: the override if set, else a keyboard or a Mac" + (wrong.isEmpty ? "" : ": " + wrong.joined(separator: "; ")),
          wrong.isEmpty)
}

// MARK: - Send ⌘ Shortcuts to ‹Mac› (MacKeyCommands, #129's key commands behind a switch, 2026-11-30)
//
// On a Mac running the iPad app the input view claims ⌘W, ⌘C, ⌘V and the rest with key commands while the
// switch is on (on unless turned off, the pull request's behaviour); never on an iPad or an iPhone; DEBUG
// -SillMacKeyCommands over both. Settings shows the switch on a Mac alone.
do {
    let K = MacKeyCommands.self
    check("MacKeyCommands: the key, and on unless turned off (#404's behaviour on every Mac)",
          K.key == "Sill.macKeyCommands" && K.defaultOn == true)
    // What UserDefaults holds: never set, the pane's Bool, a launch argument's string, something else.
    let stored: [(Any?, Bool, String)] = [(nil, true, "never set"), (true, true, "true"), (false, false, "false"),
                                         ("1", true, "\"1\""), ("0", false, "\"0\""), ("YES", true, "\"YES\""),
                                         ("NO", false, "\"NO\""), ("true", true, "\"true\""), ("false", false, "\"false\""),
                                         (Date(timeIntervalSince1970: 0), true, "a date (anything else): the default")]
    var misread: [String] = []
    for (value, want, what) in stored where K.on(stored: value) != want { misread.append(what) }
    check("MacKeyCommands.on(stored:): the Bool, a launch argument's string as UserDefaults reads it, else on"
          + (misread.isEmpty ? "" : ": " + misread.joined(separator: ", ")), misread.isEmpty)
    // Every case of claims: a Mac or not, the switch on or off, the override's three states.
    var wrong: [String] = []
    for onMac in [false, true] {
        for switchOn in [false, true] {
            for override in [Bool?.none, false, true] {
                let want = override ?? (onMac && switchOn)
                if K.claims(isiOSAppOnMac: onMac, switchOn: switchOn, override: override) != want {
                    wrong.append("Mac \(onMac), switch \(switchOn), override \(override.map { $0 ? "1" : "0" } ?? "none")")
                }
            }
        }
    }
    check("MacKeyCommands.claims, all 12 cases: the override if set, else a Mac with the switch on"
          + (wrong.isEmpty ? "" : ": " + wrong.joined(separator: "; ")), wrong.isEmpty)
    check("MacKeyCommands.claims: a Mac with the switch never set claims them, as #404 did",
          K.claims(isiOSAppOnMac: true, switchOn: K.on(stored: nil), override: nil))
    check("MacKeyCommands.claims: an iPad or an iPhone never, whatever the switch holds",
          !K.claims(isiOSAppOnMac: false, switchOn: true, override: nil) && !K.claims(isiOSAppOnMac: false, switchOn: false, override: nil))
    check("MacKeyCommands.offered: Settings shows the switch on a Mac alone",
          K.offered(isiOSAppOnMac: true) && !K.offered(isiOSAppOnMac: false))
    // The words: the Mac's name in the title and the footnote, ⌘Q's exception, the layout it is made for.
    let title = K.Copy.title(mac: "Mac mini"), note = K.Copy.footnote(mac: "Mac mini")
    check("MacKeyCommands.Copy: \"\(title)\"", title == "Send ⌘ Shortcuts to Mac mini")
    check("MacKeyCommands.Copy.footnote: where the shortcuts go, ⌘Q stays Sill's, the US layout and the way out",
          note.hasPrefix("⌘W, ⌘C, ⌘V and the other ⌘ shortcuts you type go to Mac mini")
            && note.contains("⌘Q still quits Sill.") && note.contains("US keyboard layout") && note.hasSuffix("so turn this off."))
}

// MARK: iPadOS's focus and the picture (#471)

do {
    typealias F = PictureFocus
    check("PictureFocus.takes: while the picture holds the keyboard, and never otherwise", F.takes(holdsKeyboard: true) && !F.takes(holdsKeyboard: false))
    check("PictureFocus.asks: only while it could have it and has not", F.asks(holdsKeyboard: true, hasIt: false) && !F.asks(holdsKeyboard: true, hasIt: true)
          && !F.asks(holdsKeyboard: false, hasIt: false) && !F.asks(holdsKeyboard: false, hasIt: true))

    /// iPadOS with Full Keyboard Access as the report describes it: one item of the window has the focus, Tab moves it on, and
    /// a key goes to the item that has it, or with none to the first responder. `rule` false: 0.7.0, whose picture could not
    /// have the focus. `fullAccess` false: no button of Sill's can.
    struct Pad {
        enum Item: CaseIterable, Equatable { case picture, apps, settings, search }
        let rule: Bool
        var fullAccess = true
        var holds = false                      // the picture is first responder
        var searchOpen = false
        var focus: Item?
        var macGot = 0, pressed: [Item] = [], typedInSearch = 0
        func can(_ i: Item) -> Bool {
            switch i {
            case .picture: return rule && PictureFocus.takes(holdsKeyboard: holds)
            case .apps, .settings: return fullAccess
            case .search: return searchOpen
            }
        }
        mutating func ask() { if rule, PictureFocus.asks(holdsKeyboard: holds, hasIt: focus == .picture), can(.picture) { focus = .picture } }
        /// The stream shows with a keyboard attached: with Full Keyboard Access iPadOS gives the first item that can the focus.
        mutating func streamShows() { focus = Item.allCases.first(where: can); holds = true; ask() }
        mutating func openSearch() { holds = false; searchOpen = true; focus = .search }
        mutating func closeSearch() { searchOpen = false; focus = fullAccess ? .apps : nil; holds = true; ask() }
        mutating func touchPicture() { ask() }
        mutating func tab() {
            guard fullAccess else { macGot += 1; return }      // the first responder's, as every key
            let all = Item.allCases.filter(can), at = focus.flatMap { all.firstIndex(of: $0) } ?? -1
            focus = all.isEmpty ? nil : all[(at + 1) % all.count]
        }
        mutating func space() {
            switch focus ?? (holds ? .picture : .search) {
            case .picture: macGot += 1
            case .search: typedInSearch += 1
            case let button: pressed.append(button)
            }
        }
    }
    var old = Pad(rule: false)
    old.streamShows()
    for _ in 0..<5 { old.space() }
    check("0.7.0 with Full Keyboard Access: Space presses Apps, and the Mac gets none (the report)", old.pressed == Array(repeating: .apps, count: 5) && old.macGot == 0)
    var now = Pad(rule: true)
    now.streamShows()
    for _ in 0..<5 { now.space() }
    check("now: five spaces on the Mac, and the drawer stays shut", now.macGot == 5 && now.pressed.isEmpty)
    now.tab(); now.space()
    check("Tab still goes on to the bar, and Space presses the button it is on", now.pressed == [.apps] && now.macGot == 5)
    now.tab(); now.space()
    check("and on to the next", now.pressed == [.apps, .settings] && now.macGot == 5)
    now.tab(); now.space()
    check("and round to the picture again", now.focus == .picture && now.macGot == 6)
    now.tab(); now.touchPicture(); now.space()
    check("a touch of the picture brings the keys back to it", now.macGot == 7 && now.pressed.count == 2)
    now.openSearch(); now.space(); now.touchPicture(); now.space()
    check("with the Apps drawer's search open Space types there, whatever is touched", now.typedInSearch == 2 && now.macGot == 7)
    now.tab()
    check("and Tab never lands on the picture then", now.focus != .picture)
    for _ in 0..<6 { now.tab(); check("nor later: \(now.focus.map { "\($0)" } ?? "nothing")", now.focus != .picture) }
    now.closeSearch(); now.space()
    check("the picture has both back when the drawer closes", now.macGot == 8 && now.focus == .picture)
    for rule in [false, true] {
        var plain = Pad(rule: rule, fullAccess: false)
        plain.streamShows(); plain.space(); plain.tab(); plain.space()
        check("without Full Keyboard Access every key is the Mac's, Tab too, as in 0.7.0", plain.macGot == 3 && plain.pressed.isEmpty)
    }
}

// MARK: - Keyboard When Apps Opens (AppsKeyboard; issue #447, Noah 2026-12-22: off by default)
//
// The Apps list opens ready to search, with the keyboard up, only with the switch on; or with a hardware keyboard, whose keys
// search at once with none drawn. The person's own keyboard is left as it is, and a locked Mac's list has no search box.
do {
    let A = AppsKeyboard.self
    check("AppsKeyboard: its key, and off unless turned on", A.key == "Sill.appsKeyboard" && A.defaultOn == false)
    let stored: [(Any?, Bool, String)] = [(nil, false, "never set"), (true, true, "true"), (false, false, "false"), ("1", true, "\"1\""), ("0", false, "\"0\""),
                                         ("YES", true, "\"YES\""), ("NO", false, "\"NO\""), (Date(timeIntervalSince1970: 0), false, "a date (anything else): the default")]
    let misread = stored.filter { A.on(stored: $0.0) != $0.1 }.map(\.2)
    check("AppsKeyboard.on(stored:): the Bool, a launch argument's string as UserDefaults reads it, else off" + (misread.isEmpty ? "" : ": " + misread.joined(separator: ", ")), misread.isEmpty)
    check("AppsKeyboard: off, no hardware keyboard: the list opens without the keyboard", !A.opensReady(switchOn: false, up: false, attached: false, searches: true))
    check("AppsKeyboard: on: ready to search, with the keyboard up", A.opensReady(switchOn: true, up: false, attached: false, searches: true))
    check("AppsKeyboard: a hardware keyboard's keys search at once, whatever the switch says",
          A.opensReady(switchOn: false, up: false, attached: true, searches: true) && A.opensReady(switchOn: true, up: false, attached: true, searches: true))
    var wrong: [String] = []
    for switchOn in [false, true] { for up in [false, true] { for attached in [false, true] { for searches in [false, true] {
        let want = up || !searches ? false : (switchOn || attached)
        if A.opensReady(switchOn: switchOn, up: up, attached: attached, searches: searches) != want {
            wrong.append("switch \(switchOn), their keyboard up \(up), hardware \(attached), search box \(searches)")
        }
    } } } }
    check("AppsKeyboard.opensReady, all 16 cases: never over the person's own keyboard nor without a search box" + (wrong.isEmpty ? "" : ": " + wrong.joined(separator: "; ")), wrong.isEmpty)
    check("AppsKeyboard.Copy: its title", A.Copy.title == "Keyboard When Apps Opens")
    check("AppsKeyboard.Copy: its footnote", A.Copy.footnote == "Apps opens its list ready to search, with the keyboard up. Off, the keyboard waits until you tap the search box.")
}

print(fails == 0 ? "ok: \(passes) checks" : "FAILED: \(fails) of \(passes + fails) checks")
exit(fails == 0 ? 0 : 1)
