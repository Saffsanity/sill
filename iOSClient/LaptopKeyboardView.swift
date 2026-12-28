import StreamProtocol
import SwiftUI
import UIKit

// Sill's own keyboard in the iPhone Duo's laptop pose and on an iPad held upright (issue #403, LaptopScreen): its caps, drawn as the key row's are, and the one surface
// over them that hears the fingers. The rules are LaptopKeyboard.swift's (what stands where), LaptopKeys.swift's (what a finger
// does) and TypingPalms.swift's (the hands on the trackpad under it); PortraitStreamScreen says when it shows.

/// The keyboard at work: every finger's step through LaptopKeys, what goes to the Mac sent at once, before anything is drawn
/// again. One per stream screen's upright half; the keyboard's view alone watches it.
@MainActor
final class LaptopTyping: ObservableObject {
    @Published private(set) var keys = LaptopKeys()
    /// The trackpad under the keyboard, told of each key (TypingPalms).
    let hands = TypingHands()
    /// Swipe to Type: what a finger's way over the keys makes of it (SwipeToTypeView.swift).
    let swipe = SwipeDesk()

    /// What the stream screen lends it, set as the keyboard shows; each is asked at the moment it is used.
    struct Link {
        var send: (InputEvent) -> Void = { _ in }
        /// What the key row and the trackpad latch with (ModifierLock), read and written.
        var latch: () -> (latched: KeyModifiers, locked: KeyModifiers) = { ([], []) }
        var setLatch: (_ latched: KeyModifiers, _ locked: KeyModifiers) -> Void = { _, _ in }
        var rules: () -> LaptopKeys.Rules = { LaptopKeys.Rules() }
        var step: (LaptopKeys.Step) -> Void = { _ in }
        /// Swipe to Type's: its switch, and the Mac's last word on its text field (StreamClient.textField).
        var swipes: () -> Bool = { false }
        var field: () -> TextFocus = { TextFocus(editable: false) }
        /// Word Suggestions' switch (TapSuggestions.on).
        var suggests: () -> Bool = { false }
        /// Whether the Mac looks before it puts a word there (TapSuggestions.macLooks), and the one checked edit it does so for.
        var looks: () -> Bool = { false }
        var check: (DictatedBreak) -> Void = { _ in }
        /// A line for the Mac's log (StreamClient.noteForMac).
        var note: (String) -> Void = { _ in }
    }
    var link = Link()
    /// `link`, with everything this keyboard sends marked as its own (`caretMayMove`).
    func marking(_ link: Link) -> Link {
        var marked = link
        marked.send = { [weak self] event in
            self?.sending = true
            link.send(event)
            self?.sending = false
        }
        return marked
    }

    /// A key's tick, the trackpad's own (`TrackpadSurface.clickHaptic`), lighter: many come a second.
    private lazy var haptic = UIImpactFeedbackGenerator(style: .rigid)
    private var timer: Task<Void, Never>?

    init() {
        hands.held = { [weak self] in self?.keys.held ?? [] }
        hands.used = { [weak self] in
            guard let self, !self.keys.held.isEmpty else { return }
            self.keys.padUsed().forEach(self.link.send)
        }
    }

    /// `place`: where on `board`, a finger's; without it the press is an assistive technology's, and no swipe begins.
    func down(_ touch: Int, on key: LaptopKeyboard.Key, at time: Double, place: CGPoint? = nil, board: LaptopKeyboard.Board? = nil) {
        // A key that types: the hands on the trackpad are at rest. With ⌃, ⌥ or ⌘ it is a shortcut, and they are not.
        if case .key = key.code, keys.held.union(link.latch().latched).isDisjoint(with: .shortcutMakers) { hands.key(at: time) }
        let rules = link.rules()
        let first = swipe.landed(touch, on: key, at: time, place: place, board: board, keys: keys, latched: link.latch().latched,
                                 legends: rules.legends, refusal: swipeRefusal, suggests: suggests, capsLockSwitches: rules.capsLockSwitches)
        put(first)
        if first.key { apply { $0.down(touch, on: key, at: time, $1) } } else { apply { keys, _ in keys.silent(touch, on: key, at: time) } }
    }
    func up(_ touch: Int, at time: Double) {
        swipe.up(touch, at: time)
        apply { $0.up(touch, at: time, $1) }
    }
    func slid(_ touch: Int) {
        swipe.up(touch, at: ProcessInfo.processInfo.systemUptime)
        swipe.slid(touch)
        apply { keys, _ in keys.slid(touch) }
    }

    private var swipeRefusal: SwipeWhy? { SwipeToType.refusal(switchOn: link.swipes(), field: link.field(), words: SwipeWordBook.shared.words != nil) }
    /// The keys are on the screen: with Swipe to Type on, the Mac's log is told how things stand.
    func up(missed: () -> [String]) { if link.swipes() { swipe.up(field: link.field(), missed: missed) } }
    /// The finger that swiped lifted: its word goes to the Mac, if the cursor still stands in a text field there.
    func swiped(_ touch: Int, to place: CGPoint, at time: Double) {
        put(swipe.lifted(touch, at: place, time: time, refusal: swipeRefusal))
    }
    /// Another of the three words is tapped, or one of Word Suggestions'.
    func choose(_ place: Int) {
        put(swipe.choose(place, suggests: suggests))
    }
    /// What goes to the Mac before a key or in its place: a suggestion and what follows it to be checked there, by a Mac that can.
    private func put(_ out: SwipeTyping.Out) {
        if link.looks(), let edit = TapSuggestions.looked(out) { link.check(edit) } else if !out.typed.isEmpty { link.send(.text(out.typed)) }
    }
    /// The Mac put nothing there, as something else stands before its cursor: the words are gone, the letters as they were, and the
    /// hand feels that it did not take.
    func refused() { if swipe.refused() { warning.notificationOccurred(.warning) } }
    private lazy var warning = UINotificationFeedbackGenerator()
    private var suggests: Bool { TapSuggestions.allows(switchOn: link.suggests(), field: link.field()) }

    /// Anything of this device's may have moved the Mac's cursor (StreamClient.onCaretMayMove). This keyboard's own keys say so
    /// too, while they are being sent: what they do to the word is known here already.
    func caretMayMove() { if !sending { swipe.moved() } }
    private var sending = false

    /// A whole press at once: an assistive technology's. The Keyboard key's is `up` alone, a tap.
    func press(_ key: LaptopKeyboard.Key) {
        let now = ProcessInfo.processInfo.systemUptime
        down(-1, on: key, at: now)
        up(-1, at: now)
    }

    /// The keyboard goes from the screen: nothing of it stays down on the Mac.
    func gone() {
        timer?.cancel()
        timer = nil
        swipe.gone()
        keys.releaseAll().forEach(link.send)
    }

    /// The generator warmed, so the first key's tick is not late.
    func prepare() { haptic.prepare() }

    private func apply(_ step: (inout LaptopKeys, LaptopKeys.Rules) -> LaptopKeys.Out) {
        let rules = link.rules(), latch = link.latch()
        var next = keys
        next.latched = latch.latched
        next.locked = latch.locked
        let out = step(&next, rules)
        out.events.forEach(link.send)
        switch out.tick {
        case .key?: haptic.impactOccurred(intensity: 0.5); haptic.prepare()
        case .hold?: haptic.impactOccurred(intensity: 1.0)
        case nil: break
        }
        keys = next
        if next.latched != latch.latched || next.locked != latch.locked { link.setLatch(next.latched, next.locked) }
        wait(for: next.next(rules))
        if let step = out.step { link.step(step) }
    }

    /// Asks LaptopKeys again when the next hold's time comes.
    private func wait(for due: Double?) {
        timer?.cancel()
        timer = nil
        guard let due else { return }
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, due - ProcessInfo.processInfo.systemUptime)))
            guard !Task.isCancelled, let self else { return }
            let now = max(due, ProcessInfo.processInfo.systemUptime)
            self.apply { $0.due(at: now, $1) }
        }
    }

    #if DEBUG
    /// DEBUG `-SillLaptopKeys '<what>[,<what>…]'` (ContentView's contract), for photos: `fn` latched, `caps` on, and any key by
    /// what stands on it (`g`, `esc`, `space`) under a finger that stays, sending nothing.
    func pose(_ spec: String) {
        let send = link.send
        link.send = { _ in }
        defer { link.send = send }
        let now = ProcessInfo.processInfo.systemUptime
        for (n, word) in spec.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }).enumerated() {
            guard let key = LaptopKeyboard.keys.first(where: {
                switch LaptopKeyboard.face($0, LaptopKeyboard.Look()) {
                case .name(let s), .letter(let s): return s == word
                case .two(_, let s, _): return s == word
                case .blank: return word == "space"
                default: return false
                }
            }) else { print("harness: -SillLaptopKeys: no key says \(word)"); continue }
            if word == "fn" || word == "caps" { press(key) } else { down(100 + n, on: key, at: now) }
        }
    }
    #endif
}

/// The keyboard, `width` wide, at LaptopKeyboard's places. `latched` and `locked`: the stream screen's, for the lit caps.
/// `live` false: the swipe in's picture of it (StreamScreen's `revealPreview`), which hears nothing.
struct LaptopKeyboardView: View {
    @ObservedObject var typing: LaptopTyping
    let width: CGFloat
    /// A key's height (LaptopKeyboard.keyHeight(width:room:)): the Duo's, or a larger screen's.
    var keyHeight = LaptopKeyboard.keyHeight
    let latched: KeyModifiers
    let locked: KeyModifiers
    let legends: LaptopKeyboard.Legends
    /// What a tap on a function cap presses (FunctionKey.presses).
    let functionTap: FunctionKey.Press
    let link: LaptopTyping.Link
    /// How far over the board a finger is still for its nearest key: to the fold, or half way to the strip in the crease.
    var above = LaptopKeyboard.top
    var live = true
    /// No cap says that a finger is on it: over a password of Sill's own (OwnField), as on a recording of the screen it could be read.
    var hidesTouches = false

    var body: some View {
        let board = LaptopKeyboard.Board(width: width, keyHeight: keyHeight), keys = typing.keys, reach = EdgeInsets(top: above, leading: 14, bottom: 5, trailing: 14)
        let active = latched.union(keys.held), pressed = hidesTouches ? [] : keys.pressed
        let look = LaptopKeyboard.Look(shift: active.contains(.shift), capitals: keys.capitals, fn: keys.functionShown, legends: legends)
        ZStack(alignment: .topLeading) {
            ForEach(LaptopKeyboard.keys) { key in
                let frame = board.frames[key.id]
                LaptopCap(key: key, face: LaptopKeyboard.face(key, look), lit: lit(key, active: active, keys: keys),
                          scale: keyHeight / LaptopKeyboard.keyHeight,
                          locked: isLocked(key, keys: keys), pressed: pressed.contains(key.id),
                          dimmed: look.fn && !LaptopKeyboard.fnChanges(key), functionTap: functionTap)
                    .equatable()
                    .frame(width: frame.width, height: frame.height)
                    .accessibilityElement()
                    .accessibilityLabel(label(key, look, active: active))
                    .accessibilityAddTraits(.isKeyboardKey)
                    .accessibilityAction { typing.press(key) }
                    .accessibilityActions {
                        if key.code == .keyboard { Button(DuoLayout.phoneArrangement ? LaptopKeyboard.Copy.systemKeyboard : LaptopKeyboard.Copy.systemKeyboardIPad) { link.step(.systemKeyboard) } }
                    }
                    .offset(x: frame.minX, y: frame.minY)
            }
            if live {
                // Past the board's edges to the fold, the screen's sides and half way to the trackpad: a finger there is for the
                // nearest key (LaptopKeyboard.Board.key).
                LaptopKeySurface(typing: typing, board: board, inset: reach)
                    .frame(width: width + reach.leading + reach.trailing, height: board.height + reach.top + reach.bottom)
                    .offset(x: -reach.leading, y: -reach.top)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: width, height: board.height, alignment: .topLeading)
        .onAppear {
            guard live else { return }
            typing.link = typing.marking(link)
            typing.swipe.tell = link.note
            typing.prepare()
            #if DEBUG
            if let spec = UserDefaults.standard.string(forKey: "SillLaptopKeys") { typing.pose(spec) }
            if let spec = UserDefaults.standard.string(forKey: "SillSwipe") { typing.swipe.pose(spec, board: board, legends: legends) }
            if let spec = UserDefaults.standard.string(forKey: "SillTapped") { typing.swipe.poseTapped(spec) }
            #endif
        }
        .onDisappear { if live { typing.gone() } }
    }

    private func lit(_ key: LaptopKeyboard.Key, active: KeyModifiers, keys: LaptopKeys) -> Bool {
        switch key.code {
        case .modifier(let usage): return active.isSuperset(of: LaptopKeyboard.flag(usage))
        case .capsLock: return keys.capitals
        case .fn: return keys.functionOn
        case .keyboard: return true
        case .key: return keys.functionDown(key.id)
        }
    }

    private func isLocked(_ key: LaptopKeyboard.Key, keys: LaptopKeys) -> Bool {
        switch key.code {
        case .modifier(let usage): return locked.isSuperset(of: LaptopKeyboard.flag(usage))
        case .fn: return keys.function == .locked
        default: return false
        }
    }

    private func label(_ key: LaptopKeyboard.Key, _ look: LaptopKeyboard.Look, active: KeyModifiers) -> String {
        let name = LaptopKeyboard.Copy.label(key, look, tap: functionTap)
        switch key.code {
        case .modifier(let usage):
            let flag = LaptopKeyboard.flag(usage)
            return ModifierLock.Copy.capLabel(name, latched: active.isSuperset(of: flag), locked: locked.isSuperset(of: flag))
        case .fn: return ModifierLock.Copy.capLabel(name, latched: typing.keys.functionOn, locked: typing.keys.function == .locked)
        case .capsLock: return look.capitals ? String(localized: "\(name), on") : name
        default: return name
        }
    }
}

/// One cap: the key row's colours and shapes, with what stands on it. A finger's key lightens under it.
private struct LaptopCap: View, Equatable {
    let key: LaptopKeyboard.Key
    let face: LaptopKeyboard.Face
    let lit: Bool
    /// How much larger than the Duo's the keys are, and what stands on them with them.
    let scale: CGFloat
    let locked: Bool
    let pressed: Bool
    let dimmed: Bool
    let functionTap: FunctionKey.Press

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LaptopKeyboard.radius * scale, style: .continuous)
        ZStack {
            shape.fill(lit ? Palette.controlOpen : Palette.control)
            if pressed { shape.fill(Color.white.opacity(0.16)) }
            legend
                .foregroundStyle(lit ? Palette.accent : Palette.text)
                .opacity(dimmed ? 0.35 : 1)
        }
    }

    @ViewBuilder private var legend: some View {
        switch face {
        case .letter(let s):
            Text(s).font(.system(size: (s.first?.isLetter == true ? 19 : 17) * scale)).lineLimit(1).minimumScaleFactor(0.6)
        case .two(let upper, let lower, let shifted):
            ZStack {
                Text(upper).font(.system(size: 11 * scale)).foregroundStyle(shifted ? Palette.text : Palette.muted).offset(y: -8 * scale)
                Text(lower).font(.system(size: 15 * scale)).foregroundStyle(shifted ? Palette.muted : Palette.text).offset(y: 7 * scale)
            }
        case .name(let s):
            Text(s).font(.system(size: (s.count > 4 && key.units <= 1 ? 11 : 13) * scale, weight: .medium)).lineLimit(1)
                .overlay(alignment: .topTrailing) {
                    if locked {
                        Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold)).offset(x: 9, y: -6)
                    }
                }
        case .symbol(let s):
            Image(systemName: s)
                .font(.system(size: (s.hasPrefix("chevron") ? 15 : s == "keyboard" ? 20 : 18) * scale, weight: s.hasPrefix("chevron") ? .semibold : .regular))
        case .function(let function):
            FunctionCapFace(key: function, tap: functionTap, lit: lit)
        case .blank:
            Color.clear
        }
    }
}

/// The fingers on the keyboard: every touch of its own, each the key it lands nearest to, from its landing to its lift, or
/// until it slides off. No gesture recognizer takes part, so nothing waits and quick typing rolls from key to key.
private struct LaptopKeySurface: UIViewRepresentable {
    let typing: LaptopTyping
    let board: LaptopKeyboard.Board
    /// How far past the board the surface reaches.
    let inset: EdgeInsets

    func makeUIView(context: Context) -> Surface { Surface() }

    func updateUIView(_ view: Surface, context: Context) {
        view.typing = typing
        view.board = board
        view.origin = CGPoint(x: inset.leading, y: inset.top)
    }

    final class Surface: UIView {
        weak var typing: LaptopTyping?
        var board = LaptopKeyboard.Board(width: 0)
        /// The board's top leading corner in this view.
        var origin = CGPoint.zero
        /// `slid`: it left its key, and may be swiping a word.
        private var fingers: [ObjectIdentifier: (id: Int, key: LaptopKeyboard.Key, slid: Bool)] = [:]
        private var nextID = 0
        private let trace = SwipeTrace()

        init() {
            super.init(frame: .zero)
            isMultipleTouchEnabled = true
            backgroundColor = .clear
            isAccessibilityElement = false
            accessibilityElementsHidden = true
            layer.addSublayer(trace)
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        /// A moment after they came up, once their motion is over.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.tellUp() }
        }
        private func tellUp() {
            guard let window, let typing else { return }
            typing.up { missed(in: window) }
        }
        /// What a finger on the middle of a few keys would touch, where that is not this view: something lies over the keys.
        private func missed(in window: UIWindow) -> [String] {
            ["q", "p", "g", "z", "m"].compactMap { letter in
                guard let key = LaptopKeyboard.keys.first(where: { SwipeToType.letter($0, LaptopKeyboard.Legends()) == letter }) else { return nil }
                let cap = board.frames[key.id]
                let hit = window.hitTest(convert(CGPoint(x: cap.midX + origin.x, y: cap.midY + origin.y), to: window), with: nil)
                return hit === self ? nil : "\(letter) \(hit.map { String(describing: type(of: $0)) } ?? "nothing")"
            }
        }

        private func place(_ touch: UITouch) -> CGPoint {
            let p = touch.location(in: self)
            return CGPoint(x: p.x - origin.x, y: p.y - origin.y)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            tellUp()            // the switch may have come on since
            // Two that land in one event go in the order they landed, else from left to right.
            for touch in touches.sorted(by: { ($0.timestamp, $0.location(in: self).x) < ($1.timestamp, $1.location(in: self).x) }) {
                nextID += 1
                let place = place(touch), key = board.key(at: place)
                fingers[ObjectIdentifier(touch)] = (nextID, key, false)
                typing?.down(nextID, on: key, at: touch.timestamp, place: place, board: board)
            }
            draw()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                guard let finger = fingers[ObjectIdentifier(touch)] else { continue }
                if typing?.swipe.follows(finger.id) == true {
                    for step in event?.coalescedTouches(for: touch) ?? [touch] { typing?.swipe.moved(finger.id, to: place(step), at: step.timestamp) }
                }
                let follows = typing?.swipe.follows(finger.id) == true
                if !finger.slid, !board.holds(finger.key, at: place(touch)) {
                    typing?.slid(finger.id)
                    fingers[ObjectIdentifier(touch)]?.slid = true
                }
                if fingers[ObjectIdentifier(touch)]?.slid == true, !follows { fingers[ObjectIdentifier(touch)] = nil }
            }
            draw()
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                guard let finger = fingers.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
                if finger.slid { typing?.swiped(finger.id, to: place(touch), at: touch.timestamp) } else { typing?.up(finger.id, at: touch.timestamp) }
                typing?.swipe.left(finger.id)
            }
            draw()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                guard let finger = fingers.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
                typing?.swipe.taken(finger.id)
                if !finger.slid { typing?.slid(finger.id) }
            }
            draw()
        }

        /// The finger's way while it swipes a word: drawn as it moves and gone as it lifts, nothing at rest.
        private func draw() { trace.show(typing?.swipe.trace ?? [], from: origin) }
    }
}

/// Tells the stream screen's keyboards when Laptop Keyboard is the keyboard here (LaptopKeyboard.Situation.takesPlace), and
/// has a keyboard of iOS's that is up then go. On the whole stream screen, not its upright half, which a turn makes anew.
struct LaptopKeyboardPlace: ViewModifier {
    let overlay: InputOverlayProxy
    let folded: Bool
    let controlsHidden: Bool
    let controller: Bool
    /// Whether the Mac is to say where its cursor stands for Swipe to Type (StreamClient.swipeAsksTextFocus).
    let swipeAsks: (Bool) -> Void
    /// A line for the Mac's log (StreamClient.noteForMac).
    let note: (String) -> Void
    @AppStorage(LaptopKeyboard.switchKey) private var switchOn = LaptopKeyboard.defaultOn
    @AppStorage(SwipeToType.switchKey) private var swipeSwitch = SwipeToType.defaultOn
    /// Watched, so that its change is seen; what it says is TapSuggestions.on's.
    @AppStorage(TapSuggestions.switchKey) private var tapsSwitch: Bool?
    @ObservedObject private var hardware = HardwareKeyboardMonitor.shared

    func body(content: Content) -> some View {
        let now = LaptopKeyboard.Situation(switchOn: switchOn, folded: folded, controlsHidden: controlsHidden,
                                           hardwareKeyboard: hardware.attached, controller: controller)
        // Either of the two wants the Mac's word of its text fields, and the words.
        let _ = tapsSwitch
        let swipeOn = swipeSwitch || TapSuggestions.on(stored: UserDefaults.standard.object(forKey: TapSuggestions.switchKey), swipe: swipeSwitch)
        content
            .onAppear { SwipeWordBook.shared.tell = note }
            .onChange(of: now.takesPlace, initial: true) { _, takes in overlay.textFields.ownKeyboard = takes }
            .onChange(of: now.clears, initial: true) { _, clears in if clears { overlay.makeWay() } }
            .onChange(of: SwipeToType.asks(switchOn: swipeOn, laptopKeyboard: now.takesPlace), initial: true) { _, asks in
                swipeAsks(asks)
                if asks { SwipeWordBook.shared.want(true) }
            }
    }
}
