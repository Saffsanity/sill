import CoreGraphics
import Foundation
import StreamProtocol

/// Sill's own keyboard under fingers (LaptopKeyboard, issue #403): each finger's key, and what goes to the Mac for it.
///
/// - **A key is a key.** It goes down on the Mac as a finger lands and comes up as that finger leaves, however many others
///   are down, so the Mac repeats a held one, and quick typing rolls from key to key. Two fingers on one key are two presses.
/// - **Shift, control, option and command** are both a keyboard's and the key row's. Held under one finger while another
///   presses a key, clicks or scrolls, they are held on the Mac: their own key goes down with the first use, or once it has
///   been held `holdSeconds`, and comes up with the finger (⌘ held and tab tapped twice goes two apps on). Tapped alone they
///   latch for the next key or click, tapped again they let go, and with Hold to Lock Modifiers on a hold locks them
///   (ModifierLock: the same latch the key row and the trackpad have). A tap by itself sends nothing.
/// - **fn** latches the same way, and shows F1 to F12 on the number row. Tapped first, a cap there presses what it does in the
///   key row (FunctionKey.presses): its icon, and a hold the F key itself. Held under a finger, as on a Mac, it presses the
///   other of the two at once. With fn, delete and the arrows are forward delete, home, end, page up and page down. Any key
///   spends it.
/// - **caps** makes capitals until it is tapped again: a letter goes with shift, as a hardware keyboard's does with Caps Lock on
///   (ForwardedKeys.carried). Where the Mac's own Caps Lock switches its input source, a tap switches it and a hold is for
///   capitals, as there.
/// - **The Keyboard key**: a tap puts the keyboard away, a hold brings iOS's.
///
/// Times are the caller's (systemUptime); `due` does what a hold does when its time comes, `next` says when. Pure: Foundation
/// and StreamProtocol with KeyChords.swift, FunctionKeys.swift and LaptopKeyboard.swift, checked in Tests/checks/laptop-keys.
struct LaptopKeys {
    /// What a press goes by, read as it happens.
    struct Rules: Equatable {
        /// Hold to Lock Modifiers (ModifierLock.switchKey).
        var holdToLock = false
        /// The Mac takes the function row's icons (SpecialKey), and Standard Function Keys (FunctionKey.standardKey).
        var macTakesSpecialKeys = false
        var standardFunctionKeys = false
        /// The Mac's own Caps Lock switches its input source, and the Mac takes that from a device (InputSource).
        var capsLockSwitches = false
        /// What the Mac's layout types (LaptopKeyboard.Legends): which keys Caps Lock makes capitals of.
        var legends = LaptopKeyboard.Legends()

        fileprivate var functions: (tap: FunctionKey.Press, hold: FunctionKey.Press?) {
            FunctionKey.presses(macTakes: macTakesSpecialKeys, standard: standardFunctionKeys)
        }
    }

    /// What the keyboard asks of the screen.
    enum Step: Equatable { case putAway, systemKeyboard }
    /// What a finger feels: a key going down, a hold doing its work.
    enum Tick: Equatable { case key, hold }

    struct Out: Equatable {
        var events: [InputEvent] = []
        var step: Step?
        var tick: Tick?
    }

    enum Function: Equatable { case off, latched, locked }

    /// What is latched, and the part of it a use does not spend (ModifierLock): the stream screen's, shared with the key row
    /// and the trackpad; the caller puts it in before each step and takes it out after.
    var latched: KeyModifiers = []
    var locked: KeyModifiers = []
    private(set) var function = Function.off
    private(set) var capitals = false

    /// How long a finger stays on a key whose hold does something else before it is one, as on the key row's function caps: a
    /// lift before is a tap. A modifier held alone goes down on the Mac then, so a menu or a drawing there sees it.
    static let holdSeconds = FunctionCaps.holdSeconds

    private enum Use {
        /// A key down on the Mac, as the usage it went down as; `alone`: the latched modifiers whose own keys went down for it;
        /// `capital`: a letter under Caps Lock.
        case key(UInt16, alone: KeyModifiers, capital: Bool)
        /// A function cap whose tap and hold press different things: neither yet.
        case function(FunctionKey)
        /// `used`: something was done with it held, so its lift is no tap. `down`: its own key is down on the Mac.
        case modifier(UInt16, used: Bool, down: Bool)
        case fn(used: Bool)
        /// `done`: capitals went on or off already.
        case capsLock(done: Bool)
        case keyboard(done: Bool)
        /// The key shows its finger, and what it does went another way (`silent`).
        case silent
        /// Nothing more comes of this finger.
        case over
    }
    private struct Press {
        let key: LaptopKeyboard.Key
        let at: Double
        var use: Use
        /// fn makes this key another than the one it is.
        var byFunction: Bool {
            switch use {
            case .function: return true
            case .key(let usage, _, _): return key.code != .key(usage)
            default: return false
            }
        }
    }
    /// The fingers on the keys, each by the number its surface gave it, and the order they landed in.
    private var presses: [Int: Press] = [:]
    private var order: [Int] = []

    // MARK: What shows

    /// The keys under fingers.
    var pressed: Set<Int> { Set(presses.values.filter { if case .over = $0.use { return false } else { return true } }.map(\.key.id)) }
    /// The modifiers held under fingers.
    var held: KeyModifiers {
        presses.values.reduce(into: []) { if case .modifier(let usage, _, _) = $1.use { $0.formUnion(LaptopKeyboard.flag(usage)) } }
    }
    /// What a key, a click or a scroll carries now, and which modifier caps are lit.
    var active: KeyModifiers { latched.union(held) }
    /// fn is on for the next key: latched, locked or held.
    var functionOn: Bool { function != .off || functionHeld }
    private var functionHeld: Bool { presses.values.contains { if case .fn = $0.use { return true } else { return false } } }
    /// The caps show what fn makes of them: while it is on, and until the finger leaves the key that spent it.
    var functionShown: Bool { functionOn || presses.values.contains(where: \.byFunction) }
    /// The F key that is down on the Mac for the cap `id`.
    func functionDown(_ id: Int) -> Bool {
        presses.values.contains { if case .key(let usage, _, _) = $0.use { return $0.key.id == id && (0x3A...0x45).contains(usage) } else { return false } }
    }

    // MARK: Fingers

    /// A finger landed on `key`.
    mutating func down(_ touch: Int, on key: LaptopKeyboard.Key, at time: Double, _ rules: Rules) -> Out {
        var out = Out(tick: .key)
        var use = Use.over
        switch key.code {
        case .modifier(let usage): use = .modifier(usage, used: false, down: false)
        case .fn: use = .fn(used: false)
        case .capsLock:
            if rules.capsLockSwitches { use = .capsLock(done: false) } else { capitals.toggle(); use = .capsLock(done: true) }
        case .keyboard: use = .keyboard(done: false)
        case .key(let usage):
            let function = functionOn ? LaptopKeyboard.function(usage) : nil
            let (tap, hold) = rules.functions
            if let function, !functionHeld, hold != nil {
                use = .function(function)                      // its lift or its hold says which of the two
            } else if let function, (functionHeld ? hold ?? tap : tap) == .icon {
                out.events = icon(function)
            } else {
                let other = functionOn ? function?.usage ?? LaptopKeyboard.fnUsage(usage) : nil
                (out.events, use) = keyDown(other ?? usage, rules)
            }
            spendFunction()
        }
        if presses[touch] == nil { order.append(touch) }
        presses[touch] = Press(key: key, at: time, use: use)
        return out
    }

    /// A finger landed on `key`, whose work is done already or went another way (Swipe to Type: the space after a swiped word is
    /// there, a delete took the whole word): the cap shows it and it ticks, and nothing of it goes to the Mac.
    mutating func silent(_ touch: Int, on key: LaptopKeyboard.Key, at time: Double) -> Out {
        if presses[touch] == nil { order.append(touch) }
        presses[touch] = Press(key: key, at: time, use: .silent)
        return Out(tick: .key)
    }

    /// The finger lifted off its key.
    mutating func up(_ touch: Int, at time: Double, _ rules: Rules) -> Out {
        guard let press = presses[touch] else { return Out() }
        var out = Out()
        let tapped = time - press.at < Self.holdSeconds
        switch press.use {
        case .function(let function):
            switch rules.functions.tap {
            case .icon: out.events = icon(function)
            case .key:
                let (down, use) = keyDown(function.usage, rules)
                presses[touch]?.use = use
                out.events = down + letGo(touch)
            }
        case .modifier(let usage, let used, _):
            out.events = letGo(touch)
            if !used, tapped { (latched, locked) = ModifierLock.tapped(LaptopKeyboard.flag(usage), latched: latched, locked: locked) }
        case .fn(let used):
            if !used, tapped { function = function == .off ? .latched : .off }
        case .capsLock(let done):
            if !done { if capitals { capitals = false } else { out.events = [.inputSource(language: nil)] } }
        case .keyboard(let done):
            if !done { out.step = .putAway }
        case .key, .silent, .over:
            out.events = letGo(touch)
        }
        forget(touch)
        return out
    }

    /// The finger slid off its key, or the system took it: what it has down comes up, and no tap comes of it.
    mutating func slid(_ touch: Int) -> Out {
        guard presses[touch] != nil else { return Out() }
        let out = Out(events: letGo(touch))
        forget(touch)
        return out
    }

    /// When the next hold's time comes, nil while none waits.
    func next(_ rules: Rules) -> Double? {
        presses.values.flatMap { press -> [Double] in
            let hold = press.at + Self.holdSeconds, lock = press.at + ModifierLock.holdSeconds
            switch press.use {
            case .modifier(_, let used, let down): return (down ? [] : [hold]) + (rules.holdToLock && !used ? [lock] : [])
            case .fn(let used): return rules.holdToLock && !used ? [lock] : []
            case .function: return [hold]
            case .capsLock(let done), .keyboard(let done): return done ? [] : [hold]
            case .key, .silent, .over: return []
            }
        }.min()
    }

    /// `next`'s time has come: every hold due by `time` does its work.
    mutating func due(at time: Double, _ rules: Rules) -> Out {
        var out = Out()
        for touch in order {
            guard let press = presses[touch] else { continue }
            let hold = time >= press.at + Self.holdSeconds, lock = rules.holdToLock && time >= press.at + ModifierLock.holdSeconds
            switch press.use {
            case .modifier(let usage, let used, _):
                if hold { out.events += ownKeyDown(touch) }
                guard lock, !used else { continue }
                (latched, locked) = ModifierLock.held(LaptopKeyboard.flag(usage), latched: latched, locked: locked)
                markUsed(touch)
            case .fn(let used):
                guard lock, !used else { continue }
                function = .locked
                markUsed(touch)
            case .function(let function):
                guard hold else { continue }
                let (tap, held) = rules.functions
                if held ?? tap == .icon {
                    out.events += icon(function)
                    presses[touch]?.use = .over          // an icon's press is over at once
                } else {
                    let (down, use) = keyDown(function.usage, rules)
                    out.events += down
                    presses[touch]?.use = use
                }
            case .capsLock(let done):
                guard hold, !done else { continue }
                capitals.toggle()
                presses[touch]?.use = .capsLock(done: true)
            case .keyboard(let done):
                guard hold, !done else { continue }
                presses[touch]?.use = .keyboard(done: true)
                out.step = .systemKeyboard
            case .key, .silent, .over: continue
            }
            out.tick = .hold
        }
        return out
    }

    /// The trackpad uses what is held, for a click, a drag or a scroll: the modifiers under fingers go down on the Mac, and
    /// their lift is no tap.
    mutating func padUsed() -> [InputEvent] {
        let events = heldDown()
        for touch in order { markUsed(touch) }
        return events
    }

    /// The keyboard goes from the screen: everything it has down on the Mac comes up, and no tap comes of what was held.
    mutating func releaseAll() -> [InputEvent] {
        var events: [InputEvent] = []
        for touch in order.reversed() { events += letGo(touch) }
        presses = [:]
        order = []
        function = .off
        return events
    }

    // MARK: On the Mac

    /// The modifiers' own keys that are down on the Mac, each with how many hold it there: fingers, or the key it was latched
    /// for. It goes down for the first and up after the last, so none is pressed twice nor let go under a finger.
    private var holders: [UInt16: Int] = [:]
    /// What every event says is held: exactly those.
    private var onMac: KeyModifiers { holders.keys.reduce(into: []) { $0.formUnion(LaptopKeyboard.flag($1)) } }
    /// What a key's event says: those, and for a letter under Caps Lock shift, as a hardware keyboard's goes, but in a shortcut.
    private func says(capital: Bool) -> UInt64 {
        onMac.union(capital && onMac.isDisjoint(with: .shortcutMakers) ? .shift : []).rawValue
    }

    private mutating func modifierDown(_ usage: UInt16) -> [InputEvent] {
        holders[usage, default: 0] += 1
        return holders[usage] == 1 ? [.key(hidUsage: usage, down: true, modifiers: onMac.rawValue)] : []
    }

    private mutating func modifierUp(_ usage: UInt16) -> [InputEvent] {
        guard let count = holders[usage] else { return [] }
        holders[usage] = count > 1 ? count - 1 : nil
        return count > 1 ? [] : [.key(hidUsage: usage, down: false, modifiers: onMac.rawValue)]
    }

    /// Before a key, an icon or the trackpad: what was latched for the key before is let go, which it was for alone, and the
    /// modifiers under fingers go down where they are not yet.
    private mutating func heldDown() -> [InputEvent] {
        var events: [InputEvent] = []
        for touch in order {
            guard case .key(let usage, let alone, let capital)? = presses[touch]?.use, !alone.isEmpty else { continue }
            presses[touch]?.use = .key(usage, alone: [], capital: capital)
            for key in alone.keys.reversed() { events += modifierUp(key.usage) }
        }
        for touch in order { events += ownKeyDown(touch) }
        return events
    }

    /// The own key of the modifier under `touch` going down, once.
    private mutating func ownKeyDown(_ touch: Int) -> [InputEvent] {
        guard case .modifier(let usage, let used, false)? = presses[touch]?.use else { return [] }
        presses[touch]?.use = .modifier(usage, used: used, down: true)
        return modifierDown(usage)
    }

    /// `usage` going down with what is held and latched: the held modifiers' own keys first, then those that are only latched,
    /// for this key alone. The latch is spent.
    private mutating func keyDown(_ usage: UInt16, _ rules: Rules) -> (events: [InputEvent], use: Use) {
        var events: [InputEvent] = []
        // The same key under another finger: that press is over, or this one would be a repeat of it.
        for touch in order {
            if case .key(usage, _, _)? = presses[touch]?.use { events += letGo(touch) }
        }
        events += padUsed()
        let alone = latched.subtracting(onMac)
        for key in alone.keys { events += modifierDown(key.usage) }
        let capital = capitals && rules.legends.isLetter(usage)
        events.append(.key(hidUsage: usage, down: true, modifiers: says(capital: capital)))
        latched = ModifierLock.spent(locked: locked)
        return (events, .key(usage, alone: alone, capital: capital))
    }

    /// `function`'s icon pressed, down and up at once (`InputEvent.specialKey`), with what is held and latched.
    private mutating func icon(_ function: FunctionKey) -> [InputEvent] {
        var events = padUsed()
        let alone = latched.subtracting(onMac)
        for key in alone.keys { events += modifierDown(key.usage) }
        events.append(.specialKey(name: function.special.rawValue, modifiers: onMac.rawValue))
        for key in alone.keys.reversed() { events += modifierUp(key.usage) }
        latched = ModifierLock.spent(locked: locked)
        return events
    }

    /// Something was done with the modifier or fn under `touch` held: its lift is no tap.
    private mutating func markUsed(_ touch: Int) {
        switch presses[touch]?.use {
        case .modifier(let usage, _, let down)?: presses[touch]?.use = .modifier(usage, used: true, down: down)
        case .fn?: presses[touch]?.use = .fn(used: true)
        default: break
        }
    }

    /// What `touch` has down on the Mac, going up: a key first, then the modifiers it had for itself.
    private mutating func letGo(_ touch: Int) -> [InputEvent] {
        guard let use = presses[touch]?.use else { return [] }
        presses[touch]?.use = .over
        switch use {
        case .key(let usage, let alone, let capital):
            var events: [InputEvent] = [.key(hidUsage: usage, down: false, modifiers: says(capital: capital))]
            for key in alone.keys.reversed() { events += modifierUp(key.usage) }
            return events
        case .modifier(let usage, _, true): return modifierUp(usage)
        default: return []
        }
    }

    private mutating func forget(_ touch: Int) {
        presses[touch] = nil
        order.removeAll { $0 == touch }
    }

    /// A key has used fn: a latched one is spent (a held one is marked used by the press, `padUsed`).
    private mutating func spendFunction() { if function == .latched { function = .off } }
}
