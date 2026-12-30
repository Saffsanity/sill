import Foundation

/// The words a swipe is matched against (Swipe to Type, SwipeMatcher): their letters in one run of bytes, sorted by first and last
/// letter, each with how common it is in one byte. A word costs its letters and five bytes, 30,000 words about half a megabyte;
/// what is written otherwise than it is swiped ("don't", "Friday") is kept beside them.
///
/// **Where they come from.** No list is shipped with Sill. iOS's own spelling checker is asked on the device (`SwipeWordHunt`,
/// UITextChecker.completions, Apple's documented use of it), once, and what it said is kept in the app's caches.
///
/// Pure: Foundation only, checked in Tests/checks/swipe-typing.
struct SwipeWords: Sendable {
    /// Letters as 0 to 25, word after word.
    private(set) var letters: [UInt8] = []
    /// Where each word starts in `letters`, and one more for the end.
    private(set) var starts: [UInt32] = [0]
    /// How common: -log2 of its share of what is written, in quarters; 255 is the rarest there is.
    private(set) var rarity: [UInt8] = []
    /// The words that begin with letter a and end with b: `buckets[a * 26 + b]`, common before rare.
    private(set) var buckets: [Range<Int>] = Array(repeating: 0..<0, count: 26 * 26)
    private var written: [Int: String] = [:]

    var count: Int { rarity.count }
    var bytes: Int { letters.count + starts.count * 4 + rarity.count + written.count * 48 + buckets.count * 16 }

    /// What is swiped for a word as it is written: its letters without accents, apostrophes and hyphens; nil when anything
    /// else is in it, or it is one letter alone.
    static func swiped(_ word: String) -> [UInt8]? {
        var out: [UInt8] = []
        for u in word.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).unicodeScalars {
            switch u.value {
            case 0x61...0x7A: out.append(UInt8(u.value - 0x61))
            case 0x27, 0x2019, 0x2D: continue
            default: return nil
            }
        }
        return out.count >= 2 ? out : nil
    }

    /// `list`: words with how often each is written, on any scale.
    init(_ list: [(word: String, count: Double)]) {
        var known: [(key: [UInt8], word: String, count: Double)] = []
        let total = max(1, list.reduce(0) { $0 + $1.count })
        for item in list { if let key = Self.swiped(item.word) { known.append((key, item.word, item.count)) } }
        func bucket(_ k: [UInt8]) -> Int { Int(k[0]) * 26 + Int(k[k.count - 1]) }
        known.sort { bucket($0.key) != bucket($1.key) ? bucket($0.key) < bucket($1.key) : $0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }
        letters.reserveCapacity(known.count * 9)
        var i = 0
        while i < known.count {
            let b = bucket(known[i].key), from = i
            while i < known.count, bucket(known[i].key) == b {
                let k = known[i]
                letters += k.key
                starts.append(UInt32(letters.count))
                rarity.append(UInt8(min(255, max(0, -4 * log2(max(k.count, 1e-9) / total)))))
                if k.word.utf8.count != k.key.count || k.word.utf8.contains(where: { !(0x61...0x7A).contains($0) }) { written[i] = k.word }
                i += 1
            }
            buckets[b] = from..<i
        }
    }

    func key(_ i: Int) -> ArraySlice<UInt8> { letters[Int(starts[i])..<Int(starts[i + 1])] }
    func word(_ i: Int) -> String { written[i] ?? String(decoding: key(i).map { $0 + 0x61 }, as: UTF8.self) }

    // MARK: As it is kept

    /// One word a line, a tab, how often.
    static func text(_ list: [(word: String, count: Double)]) -> String {
        list.map { "\($0.word)\t\(Int64(max(1, min($0.count, 1e15))))\n" }.joined()
    }
    static func list(_ text: String) -> [(word: String, count: Double)] {
        text.split(separator: "\n").compactMap { line in
            let part = line.split(separator: "\t")
            guard part.count == 2, let count = Double(part[1]), count > 0 else { return nil }
            return (String(part[0]), count)
        }
    }
}

/// The words of a language asked of a spelling checker that only completes beginnings and says no frequencies: the 26 letters,
/// then two letters, then three, each only under a beginning that gave a full answer. The checker names the likelier word
/// first, so how common a word is, is guessed from how short a beginning first gave it and how far up it stood.
///
/// **Usable at once** (Noah, 2026-12-27, ten minutes after he turned it on: "Yes it says getting the word list ready what is
/// that?"). The 26 first answers have the words of three everyday swipes in four, the 702 with two letters 97 of 100. So what is
/// found is taken into use as it comes (`took`), and of the longer beginnings the ones with the commonest words are asked first.
/// It can be kept and gone on with (Codable): nothing is asked twice, whatever interrupts it.
///
/// Pure: the caller asks `prefix` and hands the answer to `took`, when it has a moment (`SwipeHuntPace`).
struct SwipeWordHunt: Codable, Sendable {
    /// The most completions the checker gives at once: so many, and there are more behind them.
    static let full = 20
    /// Three letters: about 5,600 questions and 30,000 words in English (measured on the Mac's checker, 2026-12-27).
    static let depths = 3
    static let usual = 5600

    private(set) var depth = 1
    private(set) var asked = 0
    private var ring = SwipeWordHunt.az
    private var at = 0
    private var next: [String] = []
    private var found: [String: Double] = [:]
    private static let az = "abcdefghijklmnopqrstuvwxyz".map(String.init)

    /// The beginning to ask next; nil once all were.
    var prefix: String? { at < ring.count ? ring[at] : nil }
    var count: Int { found.count }
    /// Both beginnings of one and of two letters are asked: the everyday words are there.
    var hasEveryday: Bool { depth >= Self.depths }
    /// How many questions there will be: known once the last round begins.
    var total: Int { depth >= Self.depths ? asked + ring.count - at : max(Self.usual, asked + ring.count - at + next.count) }
    var percent: Int { prefix == nil ? 100 : min(99, asked * 100 / max(1, total)) }

    /// The checker's answer for `prefix`. True when what is found by then should be taken into use and kept: after the 26 letters,
    /// a few times while the everyday words come, then with every tenth of the way, and at the end.
    mutating func took(_ words: [String]) -> Bool {
        guard let prefix else { return false }
        let tenth = percent / 10
        asked += 1
        for (place, word) in words.enumerated() where SwipeWords.swiped(word) != nil {
            found[word] = max(found[word] ?? 0, 1e9 / pow(6, Double(depth)) / Double(place + 1))
        }
        if depth < Self.depths, depth == 1 || words.count >= Self.full { next += Self.az.map { prefix + $0 } }
        at += 1
        guard at == ring.count else { return asked == 100 || asked == 250 || percent / 10 > tenth }
        (ring, next, at) = (commonest(next), [], 0)
        depth += 1
        return true
    }

    /// `beginnings`, those of the commonest words first, by what is found so far (in whole numbers: a sum the same in any order).
    private func commonest(_ beginnings: [String]) -> [String] {
        let length = beginnings.first?.count ?? 0
        var weight: [String: Int] = [:]
        for (word, count) in found where word.count >= length { weight[word.prefix(length).lowercased(), default: 0] += Int(count) }
        return beginnings.map { ($0, weight[$0] ?? 0) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.map(\.0)
    }

    /// The checker leaves most of these out, having them only with a capital (measured 2026-12-27).
    private static let calendar = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "January", "February", "March",
                                   "April", "June", "July", "August", "September", "October", "November", "December"]

    /// What was found so far, the commonest first. A word found both ways ("or" and, first of all, "Or") is written small: shift
    /// makes the capital. The days and the months are in it whatever the checker says.
    var list: [(word: String, count: Double)] {
        var words = found
        for (word, count) in found {
            let small = word.lowercased()
            guard small != word, let twin = words[small] else { continue }
            words[small] = max(twin, count)
            words[word] = nil
        }
        for word in Self.calendar where words[word] == nil && words[word.lowercased()] == nil { words[word] = 1e9 / pow(6, 3) / 2 }
        return words.map { (word: $0.key, count: $0.value) }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }
    }
}

/// When the checker may be asked again: it belongs to the main thread, which has the fingers and the picture. Until the everyday
/// words are there it may have a third of that thread, a minute at most; the rare ones after them come with a seventh.
struct SwipeHuntPace {
    static func pause(after took: Double, everyday: Bool) -> Double { everyday ? min(0.5, max(0.02, took * 6)) : min(0.5, max(0.008, took * 2)) }
    /// After a finger lands, so that its key is not late; a swipe's own way holds nothing back.
    static let afterKey = 0.15
    /// When the person's hand last sent the Mac anything (StreamClient, systemUptime): a pointer that moves waits for no question
    /// either. Main thread.
    static var handAt = -Double.infinity
    /// Nobody types so long and so fast that no question goes in between.
    static let longest = 1.0
    private var until = 0.0
    private var since: Double?

    mutating func key(at time: Double) { until = max(until, time + Self.afterKey) }
    /// How long to wait yet; nil: ask. `hand`: `handAt`.
    mutating func wait(at now: Double, hand: Double) -> Double? {
        key(at: hand)
        let from = since ?? now
        guard now < until, now - from < Self.longest else {
            (until, since) = (now, nil)
            return nil
        }
        since = from
        return until - now
    }
}
