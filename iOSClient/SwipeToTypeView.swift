import StreamProtocol
import SwiftUI
import UIKit

// Swipe to Type on Laptop Keyboard, the glue (SwipeToType has the rules): the finger's way, matched as it lifts; the words, asked
// of iOS's spelling checker once; the three choices over the keys and the line under the finger. And Word Suggestions' glue
// (TapSuggestions has the rules): the same words for the letters tapped, in the same place.

/// One per Laptop Keyboard (LaptopTyping): SwipeSession at work, with the words. The three choices' row alone watches it.
@MainActor
final class SwipeDesk: ObservableObject {
    /// The three words as they show; `session` has the finger's way, which redraws no view.
    @Published private(set) var shelf = SwipeShelf()
    private var session = SwipeSession()
    private var timer: Task<Void, Never>?
    /// Word Suggestions: the letters tapped so far, and the three words for them as they show.
    @Published private(set) var taps = TapShelf()
    private var tapped = TapSession()
    private var tapsTimer: Task<Void, Never>?
    /// The keys a finger hits beside each letter, on the board it was last on.
    private var beside: (board: LaptopKeyboard.Board, legends: LaptopKeyboard.Legends, keys: [UInt32])?
    /// For the Mac's log: how the keys fare while they are up, said through `tell` (LaptopTyping's link).
    private var diary = SwipeDiary()
    var tell: (String) -> Void = { _ in }

    private func step<T>(_ change: (inout SwipeSession) -> T) -> T {
        let out = change(&session)
        let news = session.takeNews()
        for one in news { if let line = diary.took(one) { say(line) } }
        var next = shelf
        next.follow(session.typing, swiping: session.way != nil, news: news, complete: SwipeWordBook.shared.state == .ready,
                    at: ProcessInfo.processInfo.systemUptime)
        show(next)
        return out
    }

    private func show(_ next: SwipeShelf) {
        guard next != shelf else { return }
        let was = shelf.until
        shelf = next
        guard next.until != was else { return }
        timer?.cancel()
        timer = nil
        guard let until = next.until else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, until - ProcessInfo.processInfo.systemUptime)))
            guard !Task.isCancelled, let self else { return }
            var later = self.shelf
            later.due(at: max(until, ProcessInfo.processInfo.systemUptime))
            self.show(later)
            #if DEBUG
            SwipeRecorder.shared.over()     // nothing more is told of that swipe, so its line is written
            #endif
        }
    }

    private func say(_ line: String) {
        #if DEBUG
        print("swipe: said to the Mac: " + line)
        #endif
        tell(line)
    }
    /// The keys are up with the switch on (once a showing): `missed` asks the screen what a finger on them would touch.
    func up(field: TextFocus, missed: () -> [String]) {
        guard !diary.open else { return }
        say(diary.shown(list: SwipeWordBook.shared.words?.count, field: field, missed: missed()))
    }

    /// A key goes down under a finger: what goes to the Mac before it (SwipeSession.landed, TapWord.landed). `suggests`:
    /// TapSuggestions.allows. `capsLockSwitches`: LaptopKeys.Rules has it.
    func landed(_ touch: Int, on key: LaptopKeyboard.Key, at time: Double, place: CGPoint?, board: LaptopKeyboard.Board?,
                keys: LaptopKeys, latched: KeyModifiers, legends: LaptopKeyboard.Legends, refusal: SwipeWhy?,
                suggests: Bool, capsLockSwitches: Bool) -> SwipeTyping.Out {
        SwipeWordBook.shared.typed(at: time)
        let out = step {
            $0.landed(touch, on: key, at: time, place: place, board: board, keys: keys, latched: latched, legends: legends,
                      refusal: refusal)
        }
        #if DEBUG
        if key.code == .key(0x2A), out.back > 0 { SwipeRecorder.shared.undone() }
        #endif
        if let board, suggests, beside?.board != board || beside?.legends != legends {
            beside = (board, legends, SwipeToType.centers(board, legends).map { TapSuggestions.beside($0, pitch: SwipeToType.pitch(board)) } ?? [])
        }
        let kind = TapWord.kind(key, active: latched.union(keys.held), fn: keys.functionOn, capitals: keys.capitals, switches: capsLockSwitches,
                                legends: legends)
        return tap {
            $0.landed(touch, kind, capitals: keys.capitals, allowed: suggests, swiped: out, maySwipe: session.way != nil, at: time, suggestions)
        }
    }

    // MARK: Word Suggestions

    private func suggestions(_ letters: String, _ capitals: Bool) -> [String] {
        SwipeWordBook.shared.words?.suggestions(for: letters, capitals: capitals, beside: beside?.keys ?? []) ?? []
    }

    /// One wait at a time, for the pause that brings the controls back, and none while no words show: nothing else runs between taps.
    private func tap<T>(_ change: (inout TapSession) -> T) -> T {
        let out = change(&tapped), next = tapped.shelf
        guard next != taps else { return out }
        if next.until != taps.until {
            tapsTimer?.cancel()
            tapsTimer = next.until.map { until in
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(max(0, until - ProcessInfo.processInfo.systemUptime)))
                    guard !Task.isCancelled else { return }
                    self?.tap { $0.due(at: max(until, ProcessInfo.processInfo.systemUptime)) }
                }
            }
        }
        taps = next
        return out
    }

    /// The finger left its key, lifted or slid off.
    func up(_ touch: Int, at time: Double) { tap { $0.lifted(touch, at: time) } }
    /// The finger that might have swiped has lifted, or can swipe no more.
    private func noSwipe() { if session.way == nil { tap { $0.noSwipe(at: ProcessInfo.processInfo.systemUptime, suggestions) } } }
    /// The Mac put nothing there: something else stands before its cursor (TapSession.refused).
    func refused() -> Bool { tap { $0.refused() } }
    /// The X.
    func putTapsAway() { tap { $0.putAway() } }
    /// The person put the Mac's cursor somewhere else: a click, a window, a menu, a key that is not this keyboard's.
    func moved() { tap { $0.moved() } }

    func follows(_ touch: Int) -> Bool { session.follows(touch) }
    func moved(_ touch: Int, to place: CGPoint, at time: Double) { step { $0.moved(touch, to: place, at: time) } }
    func slid(_ touch: Int) { step { $0.slid(touch) } }
    func left(_ touch: Int) {
        step { $0.left(touch) }
        noSwipe()
    }
    func taken(_ touch: Int) {
        step { $0.taken(touch) }
        noSwipe()
    }

    /// The finger lifted off the keys: its word, if it swiped one and one may be swiped still (`refusal`).
    func lifted(_ touch: Int, at place: CGPoint, time: Double, refusal: SwipeWhy?) -> SwipeTyping.Out {
        #if DEBUG
        var record = session
        record.moved(touch, to: place, at: time)
        // Before there are words too: what was tried is what is to be measured.
        if refusal == nil || refusal == .noWords, let way = record.swiping(touch) { SwipeRecorder.shared.swiped(way.points, way.times, centers: way.centers) }
        #endif
        let out = step { $0.lifted(touch, at: place, time: time, words: SwipeWordBook.shared.words, refusal: refusal) }
        if out != SwipeTyping.Out() { tap { $0.swiped() } }
        return out
    }

    func choose(_ place: Int, suggests: Bool) -> SwipeTyping.Out {
        if !shelf.shows { return tap { $0.choose(place, allowed: suggests, at: ProcessInfo.processInfo.systemUptime) } }
        guard shelf.live else { return SwipeTyping.Out() }
        let out = step { $0.typing.choose(place) }
        #if DEBUG
        if let word = session.typing.last { SwipeRecorder.shared.meant(word) }
        #endif
        return out
    }

    /// The cursor may be anywhere on the Mac.
    func settled() {
        over(.cursorMoved)
        tap { $0.settled() }
    }
    /// The keyboard goes.
    func gone() {
        over(.keysGone)
        show(SwipeShelf())
        tap { $0 = TapSession() }
        if let line = diary.gone() { say(line) }
    }
    private func over(_ why: SwipeWhy) {
        step { $0.settled(why) }
        #if DEBUG
        SwipeRecorder.shared.over()
        #endif
    }

    /// What is drawn under the finger.
    var trace: [CGPoint] { posed ?? session.trace }
    private var posed: [CGPoint]?

    #if DEBUG
    /// DEBUG `-SillSwipe '<word>[,<word>…]'` (ContentView's contract), for photos: the first swiped straight from key to key, its
    /// line still there, and all of them the choices; `waiting`: a swipe before there are words. Nothing is sent.
    func pose(_ spec: String, board: LaptopKeyboard.Board, legends: LaptopKeyboard.Legends) {
        if spec == "waiting" {
            var next = shelf
            next.follow(SwipeTyping(), swiping: false, news: [.nothing(.noWords)], at: ProcessInfo.processInfo.systemUptime)
            show(next)
            timer?.cancel()
            return
        }
        let words = spec.split(separator: ",").map(String.init)
        guard let first = words.first, let key = SwipeWords.swiped(first), let centers = SwipeToType.centers(board, legends) else { return }
        posed = key.map { centers[Int($0)] }
        _ = step { $0.typing.swiped(words, typed: "", capitals: false) }
        timer?.cancel()         // for as long as the photo takes
    }
    /// DEBUG `-SillTapped '<word>[,<word>…]'` (ContentView's contract), for photos: Word Suggestions' words, faded as between two words
    /// where the first is "-". Nothing is sent.
    func poseTapped(_ spec: String) {
        let words = spec.split(separator: ",").map(String.init), faded = words.first == "-", now = ProcessInfo.processInfo.systemUptime
        tap { session in
            _ = session.landed(0, .letter("h"), capitals: false, allowed: true, maySwipe: false, at: now) { _, _ in words.filter { $0 != "-" } }
            if faded { _ = session.landed(0, .space, capitals: false, allowed: true, maySwipe: false, at: now) { _, _ in [] } }
        }
        tapsTimer?.cancel()
    }
    #endif
}

// MARK: - The words

/// The words of the device's own English, asked of iOS's spelling checker (SwipeWordHunt) with the switch on: a question at a time, as
/// the checker belongs to the main thread (SwipeHuntPace), each part taken into use as it comes; then kept in the app's caches. What
/// is found is kept on the way too, and gone on with after the switch went off, or Sill away.
@MainActor
final class SwipeWordBook: ObservableObject {
    static let shared = SwipeWordBook()
    /// `usable`: there are words, and more come; how far it is.
    enum State: Equatable { case off, gettingReady, usable(percent: Int), ready, noEnglish }
    @Published private(set) var state = State.off
    private(set) var words: SwipeWords?
    private var work: Task<Void, Never>?
    private var pace = SwipeHuntPace()
    private var hunt: (now: SwipeWordHunt, file: URL?)?

    /// The switch went on or off: off, nothing is asked and nothing stays in memory.
    func want(_ on: Bool) {
        guard on else {
            work?.cancel()
            if let hunt, hunt.now.prefix != nil { Task.detached(priority: .utility) { Self.keep(hunt.now, in: hunt.file) } }
            (work, words, hunt, state) = (nil, nil, nil, .off)
            return
        }
        guard work == nil else { return }
        work = Task { [weak self] in await self?.getReady() }
    }
    /// Someone types.
    func typed(at time: Double) { pace.key(at: time) }

    /// Its lines for the Mac's log, those from before there was a Mac to tell too (LaptopKeyboardPlace).
    var tell: ((String) -> Void)? {
        didSet {
            guard let tell else { return }
            untold.forEach(tell)
            untold = []
        }
    }
    private var untold: [String] = []
    private func say(_ what: String) {
        #if DEBUG
        print("swipe: " + what)
        #endif
        let line = SwipeDiary.line(what)
        if let tell { tell(line) } else { untold = untold.suffix(2) + [line] }
    }

    private static func file(_ name: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent(name)
    }
    private nonisolated static func keep(_ hunt: SwipeWordHunt, in file: URL?) {
        guard let file else { return }
        try? JSONEncoder().encode(hunt).write(to: file, options: .atomic)
    }

    private func getReady() async {
        guard let language = UITextChecker.availableLanguages.first(where: { $0 == "en" || $0.hasPrefix("en_") || $0.hasPrefix("en-") }) else {
            state = .noEnglish
            say("iOS has no English dictionary here")
            return
        }
        state = .gettingReady
        // The whole list, and what was found of it so far.
        let whole = Self.file("swipe-words-1-\(language).txt"), part = Self.file("swipe-words-2-\(language).json")
        #if DEBUG
        // DEBUG `-SillSwipeHunt 1` (ContentView's contract): asked anew with no rests, and every word printed, to measure iOS's list.
        let hurry = UserDefaults.standard.bool(forKey: "SillSwipeHunt")
        #else
        let hurry = false
        #endif
        let kept = await Task.detached(priority: .userInitiated) { () -> (all: SwipeWords?, part: SwipeWordHunt?, words: SwipeWords?) in
            if hurry { return (nil, nil, nil) }
            if let whole, let text = try? String(contentsOf: whole, encoding: .utf8) {
                let words = SwipeWords(SwipeWords.list(text))
                if words.count > 0 { return (words, nil, nil) }
            }
            guard let part, let data = try? Data(contentsOf: part), let hunt = try? JSONDecoder().decode(SwipeWordHunt.self, from: data),
                  hunt.count > 0 else { return (nil, nil, nil) }
            return (nil, hunt, SwipeWords(hunt.list))
        }.value
        guard !Task.isCancelled else { return }
        if let all = kept.all {
            (words, state) = (all, .ready)
            say("\(all.count) words, kept from before")
            return
        }
        await ask(UITextChecker(), language, from: kept.part ?? SwipeWordHunt(), with: kept.words, whole: whole, part: part, hurry: hurry)
    }

    private func ask(_ checker: UITextChecker, _ language: String, from begun: SwipeWordHunt, with had: SwipeWords?, whole: URL?, part: URL?, hurry: Bool) async {
        func now() -> Double { ProcessInfo.processInfo.systemUptime }
        var hunt = begun, spent = 0.0, worst = 0.0, away: Double?, saidAway = false, saidTenth = hunt.percent / 10
        let start = now()
        if let had, had.count > 0 { (words, state) = (had, .usable(percent: hunt.percent)) }
        self.hunt = (hunt, part)
        say(hunt.asked == 0 ? "getting the words: begins" : "getting the words: goes on at \(hunt.percent)%, \(hunt.count) words kept")
        while let prefix = hunt.prefix {
            if !hurry {
                if UIApplication.shared.applicationState != .active {
                    if let since = away, !saidAway, now() - since > 3 {
                        saidAway = true
                        say("getting the words: held at \(hunt.percent)%, Sill is not in front")
                    }
                    away = away ?? now()
                    try? await Task.sleep(for: .seconds(1))
                    if Task.isCancelled { return }
                    continue
                }
                if let since = away {
                    if saidAway { say(String(format: "getting the words: goes on after %.0f s", now() - since)) }
                    (away, saidAway) = (nil, false)
                }
                if let wait = pace.wait(at: now(), hand: SwipeHuntPace.handAt) {
                    try? await Task.sleep(for: .seconds(max(0.02, wait)))
                    if Task.isCancelled { return }
                    continue
                }
            }
            self.hunt = nil                 // one owner while it changes: what it found is not copied at every question
            let at = now()
            let found = checker.completions(forPartialWordRange: NSRange(location: 0, length: prefix.utf16.count), in: prefix, language: language) ?? []
            let use = hunt.took(found), took = now() - at
            spent += took
            worst = max(worst, took)
            self.hunt = (hunt, part)
            if use {
                let sofar = hunt
                let made = await Task.detached(priority: .userInitiated) { () -> SwipeWords in
                    let list = sofar.list
                    if sofar.prefix != nil {
                        Self.keep(sofar, in: part)
                    } else if let whole {
                        try? SwipeWords.text(list).write(to: whole, atomically: true, encoding: .utf8)
                        if let part { try? FileManager.default.removeItem(at: part) }
                    }
                    return SwipeWords(list)
                }.value
                if Task.isCancelled { return }
                if sofar.count > 0 { words = made }
                if sofar.asked == 26 || sofar.percent / 10 > saidTenth || sofar.prefix == nil {
                    saidTenth = sofar.percent / 10
                    say(String(format: "getting the words: %d%%, %d beginnings asked, %d words, after %.1f min; %.1f ms a question, %.0f at worst, %d KB",
                               sofar.percent, sofar.asked, made.count, (now() - start) / 60, spent * 1000 / Double(max(1, sofar.asked - begun.asked)), worst * 1000,
                               made.bytes / 1024))
                }
            }
            if words != nil, hunt.prefix != nil, state != .usable(percent: hunt.percent) { state = .usable(percent: hunt.percent) }
            if hurry { await Task.yield(); continue }
            try? await Task.sleep(for: .seconds(SwipeHuntPace.pause(after: took, everyday: hunt.hasEveryday)))
            if Task.isCancelled { return }
        }
        self.hunt = nil
        state = hunt.count == 0 ? .noEnglish : .ready
        #if DEBUG
        if hurry { print("swipe: the list\n" + SwipeWords.text(hunt.list) + "swipe: the end of the list") }
        #endif
    }
}

// MARK: - What shows

/// The line under a finger that swipes: drawn as it moves, gone as it lifts.
final class SwipeTrace: CAShapeLayer {
    override init() {
        super.init()
        fillColor = nil
        lineWidth = 6
        lineCap = .round
        lineJoin = .round
        strokeColor = UIColor(Palette.accent).withAlphaComponent(0.55).cgColor
        actions = ["path": NSNull(), "position": NSNull(), "bounds": NSNull()]
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ points: [CGPoint], from origin: CGPoint) {
        guard points.count > 1 else {
            if path != nil { path = nil }
            return
        }
        let line = CGMutablePath()
        line.addLines(between: points.map { CGPoint(x: $0.x + origin.x, y: $0.y + origin.y) })
        path = line
    }
}

/// Where the three words show while there are any, over what else is there (`under`: the strip of controls in the crease, whose
/// icons are away meanwhile; nothing with no strip). Nothing else moves or gives way. It alone watches the desk.
struct SwipeWordsOver<Under: View>: View {
    @ObservedObject var desk: SwipeDesk
    let place: SwipeToType.Place
    let size: CGSize
    let choose: (Int) -> Void
    @ViewBuilder let under: Under

    var body: some View {
        let shown = desk.shelf.shows || desk.taps.shows
        ZStack(alignment: .topLeading) {
            hidden(shown)
                .opacity(shown ? 0 : 1)
                .allowsHitTesting(!shown)
            if shown {
                Group {
                    if desk.shelf.shows {
                        SwipeChoicesRow(shelf: desk.shelf, place: place, choose: choose)
                    } else {
                        TapWordsRow(shelf: desk.taps, place: place, choose: choose, putAway: { desk.putTapsAway() })
                    }
                }
                    .frame(width: place.touch.width, height: place.touch.height)
                    .offset(x: place.touch.minX, y: place.touch.minY)
                    .transition(.opacity.lettingGo)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.12), value: shown)
    }
    /// From VoiceOver only while the words show: an `accessibilityHidden(false)` would bring out what `under` hides itself. Before
    /// iOS 18 nothing: the keyboard needs iOS 27.1.
    @ViewBuilder private func hidden(_ shown: Bool) -> some View {
        if #available(iOS 18.0, *) { under.accessibilityHidden(true, isEnabled: shown) } else { under }
    }
}

/// The three likeliest words, the one that was typed lit, each heard over its whole share of `place`.
private struct SwipeChoicesRow: View {
    let shelf: SwipeShelf
    let place: SwipeToType.Place
    let choose: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            if shelf.waiting {
                Text(SwipeToType.Copy.waiting)
                    .font(.system(size: 15, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(Palette.muted)
                    .offset(y: place.low)
                    .frame(maxWidth: .infinity)
                    .frame(height: place.row.height)
                    .background(Palette.control, in: RoundedRectangle(cornerRadius: LaptopKeyboard.radius, style: .continuous))
                    .padding(.horizontal, LaptopKeyboard.gap / 2)
                    .padding(.top, place.row.minY - place.touch.minY)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            ForEach(Array(shelf.words.enumerated()), id: \.offset) { n, word in
                let chosen = n == shelf.chosen
                Button { choose(n) } label: { WordCap(place: place, lit: chosen) { Text(word).minimumScaleFactor(0.6).foregroundStyle(chosen ? Palette.accent : Palette.text) } }
                .buttonStyle(.plain)
                .accessibilityLabel(SwipeToType.Copy.choice(word, chosen: chosen))
            }
        }
        .padding(.horizontal, place.row.minX - place.touch.minX - LaptopKeyboard.gap / 2)
        // A finger that misses them all ends here, never on the Mac.
        .background { Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0)) }
    }
}

/// A word's cap over the keys, heard over its whole share of `place`.
private struct WordCap<Face: View>: View {
    let place: SwipeToType.Place
    var lit = false
    /// Its width; nil: a share of the row.
    var width: CGFloat?
    @ViewBuilder let face: Face

    var body: some View {
        face
            .font(.system(size: 15, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, width == nil ? 8 : 0)
            .offset(y: place.low)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: place.row.height)
            .background(lit ? Palette.controlOpen : Palette.control, in: RoundedRectangle(cornerRadius: LaptopKeyboard.radius, style: .continuous))
            .padding(.horizontal, LaptopKeyboard.gap / 2)
            .padding(.top, place.row.minY - place.touch.minY)
            .frame(maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
    }
}

/// Word Suggestions' three, faded and deaf between two words, and the X that brings back what is under them.
private struct TapWordsRow: View {
    let shelf: TapShelf
    let place: SwipeToType.Place
    let choose: (Int) -> Void
    let putAway: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(shelf.words.enumerated()), id: \.offset) { n, word in
                Button { choose(n) } label: {
                    WordCap(place: place) { Text(word).minimumScaleFactor(0.6).foregroundStyle(shelf.live ? Palette.text : Palette.muted) }
                }
                .buttonStyle(.plain)
                .allowsHitTesting(shelf.live)
                .accessibilityHidden(!shelf.live)
                .accessibilityLabel(TapSuggestions.Copy.suggestion(word))
            }
            Button(action: putAway) {
                // An arrow that turns back, not an X: it brings the controls back, it does not close anything (Noah, 2026-12-28: "almost like an
                // undo button … that signals that you'll go back").
                WordCap(place: place, width: 44) { Image(systemName: "arrow.uturn.backward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(TapSuggestions.Copy.hide)
        }
        .padding(.horizontal, place.row.minX - place.touch.minX - LaptopKeyboard.gap / 2)
        // A finger that misses them all ends here, never on the Mac.
        .background { Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0)) }
    }
}
