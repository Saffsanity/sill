import StreamProtocol
import SwiftUI
import UIKit

// Swipe to Type on Laptop Keyboard, the glue (SwipeToType has the rules): the finger's way, matched as it lifts; the words, asked
// of iOS's spelling checker once; the three choices over the keys and the line under the finger.

/// One per Laptop Keyboard (LaptopTyping): SwipeSession at work, with the words. The three choices' row alone watches it.
@MainActor
final class SwipeDesk: ObservableObject {
    /// The word swiped last; `session` has it too, and the finger's way, which redraws no view.
    @Published private(set) var typing = SwipeTyping()
    private var session = SwipeSession()

    private func step<T>(_ change: (inout SwipeSession) -> T) -> T {
        let out = change(&session)
        if session.typing != typing { typing = session.typing }
        return out
    }

    /// A key goes down under a finger: what goes to the Mac before it (SwipeSession.landed).
    func landed(_ touch: Int, on key: LaptopKeyboard.Key, at time: Double, place: CGPoint?, board: LaptopKeyboard.Board?,
                keys: LaptopKeys, latched: KeyModifiers, legends: LaptopKeyboard.Legends, allowed: Bool) -> SwipeTyping.Out {
        let book = SwipeWordBook.shared
        book.rest(until: time + 1)
        let out = step {
            $0.landed(touch, on: key, at: time, place: place, board: board, keys: keys, latched: latched, legends: legends,
                      allowed: allowed && book.words != nil)
        }
        #if DEBUG
        if key.code == .key(0x2A), out.back > 0 { SwipeRecorder.shared.undone() }
        #endif
        return out
    }

    func follows(_ touch: Int) -> Bool { session.follows(touch) }
    func moved(_ touch: Int, to place: CGPoint, at time: Double) { session.moved(touch, to: place, at: time) }
    func left(_ touch: Int) { session.left(touch) }

    /// The finger lifted off the keys: its word, if it swiped one and the cursor still stands in a text field (`allowed`).
    func lifted(_ touch: Int, at place: CGPoint, time: Double, allowed: Bool) -> SwipeTyping.Out {
        guard let words = SwipeWordBook.shared.words else { return SwipeTyping.Out() }
        #if DEBUG
        var record = session
        record.moved(touch, to: place, at: time)
        if allowed, let way = record.swiping(touch) { SwipeRecorder.shared.swiped(way.points, way.times, centers: way.centers) }
        #endif
        return step { $0.lifted(touch, at: place, time: time, words: words, allowed: allowed) }
    }

    func choose(_ place: Int) -> SwipeTyping.Out {
        let out = step { $0.typing.choose(place) }
        #if DEBUG
        if let word = typing.last { SwipeRecorder.shared.meant(word) }
        #endif
        return out
    }

    /// The cursor may be anywhere on the Mac, or the keyboard goes.
    func settled() {
        step { $0.settled() }
        #if DEBUG
        SwipeRecorder.shared.over()
        #endif
    }

    /// What is drawn under the finger.
    var trace: [CGPoint] { posed ?? session.trace }
    private var posed: [CGPoint]?

    #if DEBUG
    /// DEBUG `-SillSwipe '<word>[,<word>…]'` (ContentView's contract), for photos: the first swiped straight from key to key, its
    /// line still there, and all of them the choices. Nothing is sent.
    func pose(_ spec: String, board: LaptopKeyboard.Board, legends: LaptopKeyboard.Legends) {
        let words = spec.split(separator: ",").map(String.init)
        guard let first = words.first, let key = SwipeWords.swiped(first), let centers = SwipeToType.centers(board, legends) else { return }
        posed = key.map { centers[Int($0)] }
        _ = step { $0.typing.swiped(words, typed: "", capitals: false) }
    }
    #endif
}

// MARK: - The words

/// The words of the device's own English, asked of iOS's spelling checker (SwipeWordHunt): once, with the switch on, a question at a
/// time with a rest after each and none while someone types, as the checker belongs to the main thread; then kept in the app's
/// caches. Usable after two letters' worth (about 700 questions), complete after three.
@MainActor
final class SwipeWordBook: ObservableObject {
    static let shared = SwipeWordBook()
    enum State: Equatable { case off, gettingReady, ready, noEnglish }
    @Published private(set) var state = State.off
    private(set) var words: SwipeWords?
    private var work: Task<Void, Never>?
    private var resting = 0.0

    /// The switch went on or off: off, nothing is asked and nothing stays in memory.
    func want(_ on: Bool) {
        guard on else {
            work?.cancel()
            (work, words, state) = (nil, nil, .off)
            return
        }
        guard work == nil else { return }
        work = Task { [weak self] in await self?.getReady() }
    }
    /// No question before then (systemUptime): someone types.
    func rest(until time: Double) { resting = max(resting, time) }

    private static func file(_ language: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("swipe-words-1-\(language).txt")
    }

    private func getReady() async {
        guard let language = UITextChecker.availableLanguages.first(where: { $0 == "en" || $0.hasPrefix("en_") || $0.hasPrefix("en-") }) else {
            state = .noEnglish
            return
        }
        state = .gettingReady
        let file = Self.file(language)
        let kept = await Task.detached(priority: .utility) { () -> SwipeWords? in
            guard let file, let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
            let words = SwipeWords(SwipeWords.list(text))
            return words.count > 0 ? words : nil
        }.value
        guard !Task.isCancelled else { return }
        #if DEBUG
        // DEBUG `-SillSwipeHunt 1` (ContentView's contract): asked anew with no rests, and every word printed, to measure iOS's list.
        let hurry = UserDefaults.standard.bool(forKey: "SillSwipeHunt")
        #else
        let hurry = false
        #endif
        if let kept, !hurry {
            (words, state) = (kept, .ready)
            Self.note("\(kept.count) words, kept from before")
            return
        }
        let checker = UITextChecker()
        var hunt = SwipeWordHunt(), spent = 0.0, worst = 0.0
        while let prefix = hunt.prefix {
            let now = ProcessInfo.processInfo.systemUptime
            guard hurry || resting <= now && UIApplication.shared.applicationState == .active else {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                continue
            }
            let found = checker.completions(forPartialWordRange: NSRange(location: 0, length: prefix.utf16.count), in: prefix, language: language) ?? []
            let round = hunt.took(found), took = ProcessInfo.processInfo.systemUptime - now
            spent += took
            worst = max(worst, took)
            if round, hunt.depth > 2 {
                let list = hunt.list, last = hunt.prefix == nil
                let made = await Task.detached(priority: .utility) { () -> SwipeWords in
                    if last, let file { try? SwipeWords.text(list).write(to: file, atomically: true, encoding: .utf8) }
                    return SwipeWords(list)
                }.value
                if Task.isCancelled { return }
                if made.count > 0 { words = made }
                Self.note(String(format: "%d beginnings asked, %d words, %.1f s of asking, %.1f ms at worst, %d KB", hunt.asked, made.count, spent, worst * 1000, made.bytes / 1024))
            }
            if hurry { await Task.yield(); continue }
            // At most a seventh of the main thread's time.
            try? await Task.sleep(for: .seconds(min(0.5, max(0.02, took * 6))))
            if Task.isCancelled { return }
        }
        state = words == nil ? .noEnglish : .ready
        #if DEBUG
        if hurry { print("swipe: the list\n" + SwipeWords.text(hunt.list) + "swipe: the end of the list") }
        #endif
    }

    private static func note(_ line: @autoclosure () -> String) {
        #if DEBUG
        print("swipe: " + line())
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

/// The three likeliest words over the keys, the one that was typed lit; empty until a word is swiped and again after the next key.
struct SwipeChoicesRow: View {
    @ObservedObject var desk: SwipeDesk
    let choose: (Int) -> Void

    var body: some View {
        HStack(spacing: LaptopKeyboard.gap) {
            ForEach(Array(desk.typing.choices.enumerated()), id: \.offset) { place, word in
                let chosen = place == desk.typing.chosen
                Button { choose(place) } label: {
                    Text(word)
                        .font(.system(size: 15, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(chosen ? Palette.accent : Palette.text)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(chosen ? Palette.controlOpen : Palette.control,
                                    in: RoundedRectangle(cornerRadius: LaptopKeyboard.radius, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SwipeToType.Copy.choice(word, chosen: chosen))
            }
        }
        .frame(height: SwipeToType.rowHeight)
        .frame(maxWidth: .infinity)
    }
}
