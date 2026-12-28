import StreamProtocol
import SwiftUI
import UIKit

// Sill's own text fields typed on Laptop Keyboard: the glue of OwnField (OwnFieldKeys.swift has the rules). A field that gets the
// cursor where Laptop Keyboard is the keyboard has an empty input view, so iOS draws none, as while a hardware keyboard is held
// (InputOverlayView.inputView); and the keys stand in a small window over everything of Sill's, a sheet and an alert too, and type
// into the field through UIKit's own text calls, so what a field does with its text (a search, a code in groups of four) is as ever.

/// The keyboard over a field of Sill's own. One for the app, as one field at a time has the cursor. Main thread.
@MainActor
final class OwnFieldBoard: ObservableObject {
    static let shared = OwnFieldBoard()

    /// Whose field has the cursor and which keyboard types into it; changes only as a field gets the cursor, leaves it, or the
    /// keyboard here changes, so nothing is drawn again for a key.
    @Published private(set) var situation = OwnField.Situation()
    /// Where the keys stand while they do.
    @Published private(set) var place: OwnField.Place?
    @Published private(set) var latched: KeyModifiers = []
    @Published private(set) var locked: KeyModifiers = []

    /// What a screen of Sill's says of Laptop Keyboard there (OwnFieldPlace): nil place, it is not the keyboard.
    struct Screen: Equatable {
        var place: OwnField.Place?
        var legends = LaptopKeyboard.Legends()
        /// What a tap on a function cap says it presses: the caps look as they do over the stream, and do nothing here.
        var functionTap = FunctionKey.Press.key
        var macTakesSpecialKeys = false
    }
    /// One for each of Sill's windows, by its scene.
    private var screens: [String: (by: UUID, screen: Screen)] = [:]
    /// The fields met so far: their input view follows the keyboard here before they get the cursor, so iOS never starts its own.
    private let known = NSHashTable<UIView>.weakObjects()
    private weak var field: (UIView & UITextInput)?
    private var typing = OwnField.Typing()
    private var route = OwnField.Route()
    private var caret: OwnField.Caret?
    private var timer: Task<Void, Never>?
    private var window: Window?
    private weak var lifted: UIView?
    let keys = LaptopTyping()

    private init() {
        let center = NotificationCenter.default
        for name in [UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                let view = note.object as? (UIView & UITextInput)
                MainActor.assumeIsolated { if let view { OwnFieldBoard.shared.began(view) } }
            }
        }
        for name in [UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                let view = note.object as? UIView
                MainActor.assumeIsolated { if let view { OwnFieldBoard.shared.ended(view) } }
            }
        }
    }

    /// The keys' top edge in the window, while they stand over a field: what is open ends there.
    var top: CGFloat? { situation.shows ? place?.ground.minY : nil }

    // MARK: What the screens say

    func says(_ screen: Screen?, by: UUID, in window: UIWindow?) {
        guard let scene = window?.windowScene?.session.persistentIdentifier else { return }
        if let screen { screens[scene] = (by, screen) } else if screens[scene]?.by == by { screens[scene] = nil }
        for field in known.allObjects { dress(field) }
        refresh()
    }

    private func screen(of view: UIView?) -> Screen? {
        view?.window?.windowScene.flatMap { screens[$0.session.persistentIdentifier]?.screen }
    }

    // MARK: The fields

    /// A field of Sill's own on the screen (OwnFieldProbe).
    func met(_ view: UIView & UITextInput) {
        #if DEBUG
        // `-SillOwnFieldFocus <s>` (ContentView's contract): the first field met gets the cursor s seconds later, as a tap gives it.
        let after = UserDefaults.standard.double(forKey: "SillOwnFieldFocus")
        if after > 0, known.count == 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak view] in print("own field: given the cursor: \(view?.becomeFirstResponder() == true)") }
        }
        #endif
        known.add(view)
        dress(view)
    }

    private func began(_ view: UIView & UITextInput) {
        if field !== view { situation.systemAsked = false }
        field = view
        caret = nil
        met(view)
        refresh()
    }

    /// The cursor left it, or it left the screen with the cursor in it.
    func ended(_ view: UIView) {
        guard field === view || field == nil else { return }
        field = nil
        typing.rest()
        // A turn later: from one field to the next the keys stay.
        DispatchQueue.main.async { [self] in
            guard field == nil else { return }
            situation.systemAsked = false
            dress(view)
            refresh()
        }
    }

    /// No keyboard of iOS's for this field, or iOS's again, as things stand.
    private func dress(_ view: UIView) {
        var now = OwnField.Situation(takesPlace: screen(of: view)?.place != nil)
        now.systemAsked = view === field && situation.systemAsked
        let none = !now.bringsSystem
        guard let input = view as? (UIView & UITextInput), none != (view.inputView is NoKeyboard) else { return }
        let nothing = none ? NoKeyboard(frame: .zero) : nil
        switch input {
        case let field as UITextField: field.inputView = nothing
        case let field as UITextView: field.inputView = nothing
        default: return
        }
        let bar = input.inputAssistantItem
        if none {
            NoKeyboard.bars.setObject(Bar(bar), forKey: view)
            bar.leadingBarButtonGroups = []
            bar.trailingBarButtonGroups = []
        } else if let was = NoKeyboard.bars.object(forKey: view) {
            bar.leadingBarButtonGroups = was.leading
            bar.trailingBarButtonGroups = was.trailing
            NoKeyboard.bars.removeObject(forKey: view)
        }
        if view.isFirstResponder { UIView.performWithoutAnimation { view.reloadInputViews() } }
    }

    private static func kind(_ view: UIView & UITextInput) -> OwnField.Kind {
        if view.isSecureTextEntry == true { return .secret }
        switch view.keyboardType {
        case .numberPad, .asciiCapableNumberPad, .numbersAndPunctuation: return .digits
        default: return .text
        }
    }

    // MARK: The keys come and go

    private func refresh() {
        let screen = screen(of: field)
        var now = situation
        now.takesPlace = screen?.place != nil
        now.field = now.takesPlace ? field.map(Self.kind) : nil         // elsewhere nothing changes, and nothing is drawn again
        if now.shows, let at = screen?.place, at != place { place = at }
        if now != situation {
            #if DEBUG
            print("own field: " + (now.field.map { "a field (\($0)) has the cursor; " + (now.shows ? "Laptop Keyboard types into it" : "iOS's keyboard, asked for") }
                                   ?? "none has the cursor where Laptop Keyboard is the keyboard"))
            #endif
            situation = now
        }
        if now.shows, let field, let screen, let scene = field.window?.windowScene { show(screen, in: scene) } else { hide() }
    }

    private func show(_ screen: Screen, in scene: UIWindowScene) {
        guard let place else { return }
        if window == nil || window?.windowScene !== scene {
            hide()
            latched = []
            locked = []
            keys.link = link
            let new = Window(windowScene: scene)
            new.windowLevel = .alert + 1
            new.backgroundColor = .clear
            let host = UIHostingController(rootView: OwnFieldKeysView(board: self, typing: keys).runsAtFullRate())
            host.safeAreaRegions = []
            host.view.backgroundColor = .clear
            new.rootViewController = host
            new.alpha = 0
            window = new
            new.frame = place.ground
            new.isHidden = false
            move(0.15) { new.alpha = 1 }
            #if DEBUG
            runLaunchArgument()
            #endif
        }
        window?.frame = place.ground
        makeRoom()
    }

    private func hide() {
        timer?.cancel()
        timer = nil
        typing.rest()
        if let lifted {
            move(0.2) { lifted.transform = .identity }
            self.lifted = nil
        }
        guard let going = window else { return }
        window = nil
        keys.gone()
        going.isUserInteractionEnabled = false
        move(0.15) { going.alpha = 0 } ended: {
            going.isHidden = true
            going.rootViewController = nil
        }
    }

    /// UIKit's own hand, for what is UIKit's: the keys' window, an alert's box. The screen is asked for its full rate as it begins,
    /// which lasts past its end (FullRatePolicy.linger).
    private func move(_ seconds: Double, _ change: @escaping () -> Void, ended: @escaping () -> Void = {}) {
        Moves.moved()
        UIView.animate(withDuration: seconds, animations: change) { _ in ended() }
    }

    /// What the keys would cover of the field makes way: at once, and once the screen it is on has settled (a sheet rising, rows
    /// that end above the keys now).
    private func makeRoom() {
        for wait in [0.05, 0.4] {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.clear() }
        }
    }

    private func clear() {
        guard situation.shows, let place, let field, let window = field.window else { return }
        let keysTop = place.ground.minY, least = window.safeAreaInsets.top + 8
        // An alert (a name, a password) stands in the middle of the screen: the whole box goes up. iOS moves it for its own keyboard alone.
        var next: UIResponder? = field
        while let r = next, !(r is UIAlertController) { next = r.next }
        if let box = (next as? UIAlertController)?.view {
            let drawn = box.convert(box.bounds, to: window), was = box.transform.ty
            let up = OwnField.lift(top: drawn.minY - was, foot: drawn.maxY - was, keys: keysTop, least: least)
            guard up != -was else { return }
            lifted = box
            move(0.25) { box.transform = CGAffineTransform(translationX: 0, y: -up) }
            return
        }
        // Rows: scrolled until the field shows. The nearest that can scroll: a field of several lines may have one of its own around it.
        var above = field.superview
        while let v = above, !((v as? UIScrollView).map { !($0 is UITextView) && $0.contentSize.height > $0.bounds.height } ?? false) { above = v.superview }
        #if DEBUG
        let all = sequence(first: field as UIView, next: \.superview).compactMap { $0 as? UIScrollView }
        print("own field: scroll views around it: " + all.map { "\(type(of: $0)) \(Int($0.contentSize.height)) in \(Int($0.bounds.height)) at \(Int($0.contentOffset.y))" }.joined(separator: ", "))
        #endif
        guard let rows = above as? UIScrollView else { return }
        let drawn = field.convert(field.bounds, to: window)
        let up = OwnField.lift(top: drawn.minY, foot: drawn.maxY, keys: keysTop, least: rows.convert(rows.bounds, to: window).minY + 8)
        let most = max(rows.contentOffset.y, rows.contentSize.height + rows.adjustedContentInset.bottom - rows.bounds.height)
        #if DEBUG
        print("own field: at \(Int(drawn.minY)) to \(Int(drawn.maxY)), the keys at \(Int(keysTop)): \(up > 0 ? "up \(Int(up)) of \(Int(most - rows.contentOffset.y))" : "clear")")
        #endif
        guard up > 0 else { return }
        Moves.moved()
        rows.setContentOffset(CGPoint(x: rows.contentOffset.x, y: min(most, rows.contentOffset.y + up)), animated: true)
    }

    // MARK: The keys

    private var link: LaptopTyping.Link {
        LaptopTyping.Link(
            send: { [weak self] in self?.took($0) },
            latch: { [weak self] in (self?.latched ?? [], self?.locked ?? []) },
            setLatch: { [weak self] in
                self?.latched = $0
                self?.locked = $1
            },
            rules: { [weak self] in
                let screen = self?.screen(of: self?.field) ?? Screen(), defaults = UserDefaults.standard
                return LaptopKeys.Rules(holdToLock: defaults.bool(forKey: ModifierLock.switchKey), macTakesSpecialKeys: screen.macTakesSpecialKeys,
                                        standardFunctionKeys: defaults.bool(forKey: FunctionKey.standardKey), legends: screen.legends)
            },
            step: { [weak self] in
                guard let self else { return }
                switch $0 {
                case .putAway: carry(.leave)
                case .systemKeyboard:
                    situation.systemAsked = true
                    if let field { dress(field) }
                    refresh()
                }
            })
    }

    /// The stream screen's own keys, which lie under these while a field of Sill's has the cursor: `mac` sends one on to the Mac.
    func fromStream(_ event: InputEvent, mac: (InputEvent) -> Void) {
        switch route.to(event, typing: situation.shows) {
        case .mac: mac(event)
        case .field: took(event)
        case .nobody: break
        }
    }

    private func took(_ event: InputEvent) {
        guard let field, situation.shows else { return }
        let legends = screen(of: field)?.legends ?? LaptopKeyboard.Legends()
        if let edit = typing.took(event, kind: Self.kind(field), legends: legends, at: ProcessInfo.processInfo.systemUptime) { carry(edit) }
        wait()
    }

    /// A held arrow or delete goes on.
    private func wait() {
        timer?.cancel()
        timer = nil
        guard let next = typing.next else { return }
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, next - ProcessInfo.processInfo.systemUptime)))
            guard !Task.isCancelled, let self else { return }
            if let edit = self.typing.due(at: max(next, ProcessInfo.processInfo.systemUptime)) { self.carry(edit) }
            self.wait()
        }
    }

    // MARK: Into the field

    private func carry(_ edit: OwnField.Edit) {
        guard let field else { return }
        switch edit {
        case .insert(let text): field.insertText(text)
        case .delete(let way, let unit):
            let (text, now) = read(field)
            select(now.deletes(way, unit, in: text), in: field)
            if let selected = field.selectedTextRange, !selected.isEmpty { field.deleteBackward() }
        case .move(let way, let unit, let selects):
            let (text, now) = read(field), next = now.moved(way, unit, select: selects, in: text)
            select(next.range, in: field)
            caret = next
        case .selectAll: act(#selector(UIResponderStandardEditActions.selectAll(_:)), field)
        case .copy: act(#selector(UIResponderStandardEditActions.copy(_:)), field)
        case .cut: act(#selector(UIResponderStandardEditActions.cut(_:)), field)
        case .paste: act(#selector(UIResponderStandardEditActions.paste(_:)), field)
        case .undo: field.undoManager?.undo()
        case .redo: field.undoManager?.redo()
        case .submit: submit(field)
        case .leave: _ = field.resignFirstResponder()
        }
    }

    /// What the field allows: nothing is copied out of a password.
    private func act(_ action: Selector, _ field: UIView) {
        guard field.canPerformAction(action, withSender: nil) else { return }
        UIApplication.shared.sendAction(action, to: field, from: nil, for: nil)
    }

    /// Return, in UIKit's own order: the field's delegate says whether, then its actions, and a field that ends with it lets go.
    private func submit(_ view: UIView & UITextInput) {
        guard let field = view as? UITextField else { return view.insertText("\n") }
        guard field.delegate?.textFieldShouldReturn?(field) ?? true else { return }
        let ends = field.allControlEvents.contains(.editingDidEndOnExit)
        field.sendActions(for: .editingDidEndOnExit)
        field.sendActions(for: .primaryActionTriggered)
        if ends, field.isFirstResponder { field.resignFirstResponder() }
    }

    private func read(_ field: UIView & UITextInput) -> (text: String, caret: OwnField.Caret) {
        let start = field.beginningOfDocument
        let text = field.textRange(from: start, to: field.endOfDocument).flatMap { field.text(in: $0) } ?? ""
        guard let selected = field.selectedTextRange else { return (text, .init(from: text.utf16.count, at: text.utf16.count)) }
        let from = field.offset(from: start, to: selected.start), to = field.offset(from: start, to: selected.end)
        return (text, OwnField.Caret(selected: min(from, to)..<max(from, to), last: caret))
    }

    private func select(_ range: Range<Int>, in field: UIView & UITextInput) {
        let start = field.beginningOfDocument
        guard let from = field.position(from: start, offset: range.lowerBound), let to = field.position(from: start, offset: range.upperBound) else { return }
        field.selectedTextRange = field.textRange(from: from, to: to)
    }

    #if DEBUG
    /// `-SillOwnFieldType '<s> <what>[; …]'` (ContentView's contract): the keys over a field pressed s seconds after they first came,
    /// through the keyboard itself, with no hand: letters by what stands on them (`saf`), and `<return>`, `<delete>`, `<left>`,
    /// `<all>` (⌘A), `<iphone>` (the hold on the Keyboard key) or `<keyboard>` (the tap on it). The console says what the field has then.
    private static var ran = false
    private func runLaunchArgument() {
        guard !Self.ran, let spec = UserDefaults.standard.string(forKey: "SillOwnFieldType") else { return }
        Self.ran = true
        let named: [String: LaptopKeyboard.Code] = ["<return>": .key(0x28), "<delete>": .key(0x2A), "<left>": .key(0x50), "<keyboard>": .keyboard]
        for part in spec.split(separator: ";") {
            let words = part.split(separator: " ", maxSplits: 1).map(String.init)
            guard words.count == 2, let at = Double(words[0]) else { continue }
            let what = words[1].trimmingCharacters(in: .whitespaces)
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [self] in
                let before = field
                @MainActor func press(_ code: LaptopKeyboard.Code) { if let key = LaptopKeyboard.keys.first(where: { $0.code == code }) { keys.press(key) } }
                switch what {
                case "<iphone>": keys.link.step(.systemKeyboard)
                case "<all>": press(.modifier(0xE3)); press(.key(0x04))
                default:
                    if let code = named[what] { press(code) } else {
                        for letter in what { if let usage = KeyLegends.us.first(where: { $0.value.bare == String(letter) })?.key { press(.key(usage)) } }
                    }
                }
                let text = before.map { Self.kind($0) == .secret ? "\(read($0).text.count) hidden" : read($0).text.debugDescription } ?? "no field"
                print("own field: \(what) pressed; the field has \(text)")
            }
        }
    }
    #endif

    /// A window that never takes the cursor from the field in the one under it.
    private final class Window: UIWindow {
        override var canBecomeKey: Bool { false }
    }
}

/// The empty input view, by which a field dressed so is known, and what its shortcuts bar had.
private final class NoKeyboard: UIView {
    static let bars = NSMapTable<UIView, Bar>.weakToStrongObjects()
}
private final class Bar {
    let leading: [UIBarButtonItemGroup], trailing: [UIBarButtonItemGroup]
    @MainActor init(_ item: UITextInputAssistantItem) { (leading, trailing) = (item.leadingBarButtonGroups, item.trailingBarButtonGroups) }
}

/// The keys as they stand over a field: Laptop Keyboard's own view, on the lower half's black.
private struct OwnFieldKeysView: View {
    @ObservedObject var board: OwnFieldBoard
    let typing: LaptopTyping

    var body: some View {
        if let place = board.place {
            ZStack(alignment: .topLeading) {
                Color.black
                LaptopKeyboardView(typing: typing, width: place.keys.width, keyHeight: place.keyHeight, latched: board.latched, locked: board.locked, legends: board.look.legends,
                                   functionTap: board.look.functionTap, link: typing.link, above: place.keys.minY - place.ground.minY,
                                   hidesTouches: board.situation.field == .secret)
                    .offset(x: place.keys.minX - place.ground.minX, y: place.keys.minY - place.ground.minY)
            }
            .ignoresSafeArea()
        }
    }
}

extension OwnFieldBoard {
    /// The caps as they are over the stream.
    fileprivate var look: Screen { screen(of: field) ?? Screen() }
}

// MARK: - For the screens

/// Says of a screen of Sill's whether Laptop Keyboard is the keyboard there and where its keys go over a field.
struct OwnFieldPlace: ViewModifier {
    let screen: OwnFieldBoard.Screen

    func body(content: Content) -> some View { content.background { Says(screen: screen).allowsHitTesting(false).accessibilityHidden(true) } }

    private struct Says: UIViewRepresentable {
        let screen: OwnFieldBoard.Screen
        func makeUIView(context: Context) -> Sayer { Sayer() }
        func updateUIView(_ view: Sayer, context: Context) {
            guard view.screen != screen else { return }
            view.screen = screen
            // A turn later: SwiftUI is in the middle of an update, and what is said is published.
            DispatchQueue.main.async { view.say() }
        }
        static func dismantleUIView(_ view: Sayer, coordinator: ()) { OwnFieldBoard.shared.says(nil, by: view.id, in: view.last) }
    }

    private final class Sayer: UIView {
        let id = UUID()
        var screen: OwnFieldBoard.Screen?
        weak var last: UIWindow?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.say() }
        }
        func say() {
            guard let window else { return }
            last = window
            OwnFieldBoard.shared.says(screen, by: id, in: window)
        }
    }
}

/// The connect screen's word of it: Add a Mac, Add an Address, a pairing's code, and the alerts that name a Mac or a group. No Mac is
/// connected there, so the caps are a US keyboard's; and the layout is what it is, whichever keyboard types.
struct ConnectFields: ViewModifier {
    @Environment(\.duoEnvironment) private var duoEnvironment
    @AppStorage(LaptopKeyboard.switchKey) private var laptopKeyboardOn = LaptopKeyboard.defaultOn
    @AppStorage(LaptopFlat.switchKey) private var laptopFlatOn = LaptopFlat.defaultOn
    @ObservedObject private var hardware = HardwareKeyboardMonitor.shared

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geo in
                Color.clear.modifier(OwnFieldPlace(screen: .init(place: place(geo))))
            }
            .ignoresSafeArea()
        }
    }

    private func place(_ geo: GeometryProxy) -> OwnField.Place? {
        let posture = DuoPosture.read(geo, duoEnvironment).asLaptop(LaptopFlat.on(laptopKeyboard: laptopKeyboardOn, whenFlat: laptopFlatOn), in: geo.size)
        let fold = LaptopScreen.place(geo.size, fold: posture.info(in: geo.size))
        let takes = LaptopKeyboard.Situation(switchOn: laptopKeyboardOn, folded: fold != nil, hardwareKeyboard: hardware.attached).takesPlace
        guard takes, let fold else { return nil }
        let sizes = PortraitMetrics.regular
        return OwnField.Place(screen: geo.frame(in: .global), fold: fold, sides: sizes.padSide, below: sizes.rowGap + sizes.padBottom, strip: false, keysOnly: false)
    }
}

extension View {
    /// On each text field of Sill's own: Laptop Keyboard types into it where it is the keyboard, and iOS's never begins to come up.
    /// A field without this (an alert's) is met only as it gets the cursor.
    func typedOnLaptopKeyboard() -> some View { background { OwnFieldProbe().allowsHitTesting(false).accessibilityHidden(true) } }
}

/// Finds the UIKit field it lies behind, by its place, and tells OwnFieldBoard; and when that field goes from the screen.
private struct OwnFieldProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) { view.look() }

    final class Probe: UIView {
        private weak var found: (UIView & UITextInput)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil, let found { OwnFieldBoard.shared.ended(found) }
            found = nil             // back on the screen, it is met again
            look()
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            look()
        }

        /// A turn later, once SwiftUI has put both in their places.
        func look() {
            guard found?.window == nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let window, found?.window == nil else { return }
                let here = convert(bounds, to: window)
                var above = superview
                for _ in 0..<8 {
                    guard let around = above else { return }
                    if let field = Self.fields(in: around).first(where: { $0.convert($0.bounds, to: window).intersects(here) }) {
                        found = field
                        return OwnFieldBoard.shared.met(field)
                    }
                    above = around.superview
                }
            }
        }

        private static func fields(in view: UIView) -> [UIView & UITextInput] {
            if let field = view as? UITextField { return [field] }
            if let field = view as? UITextView { return [field] }
            return view.subviews.flatMap(fields)
        }
    }
}
