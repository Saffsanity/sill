#if DEBUG
import Foundation

/// The keyboard trap's rules (docs/steps/2026-12-26-keyboard-flash-trap.md; `KeyboardTrap` is the glue). The trap finds nothing by
/// itself: it makes the Debug record (`KeyboardRecorder`, Documents/keyboard-flash.log) say what it could not say until now, so that
/// the next flash of the keyboard that Noah sees can be read afterwards, frame by frame.
///
/// - **Only in Debug Mode** (`switchKey`: the word of Settings' Debug Mode switch, which Debug builds alone have; off unless turned
///   on). Off, nothing of the trap runs, listens or writes.
/// - **A display link only while a keyboard is up or on its way** (`Running`): each refresh it looks at the keyboard's own windows,
///   Sill's rows, the first responder and the input views, and writes only what changed since the refresh before (`changes`,
///   `frameLine`). A keyboard that stands still writes nothing, and no keyboard means no link.
/// - **A mark** (a screenshot: the side button and volume up, or Back Tap set to Screenshot): `MARK` in the record, and the seconds
///   round it are what a trim keeps (`Trim`).
/// - **The console's own lines about the keyboard, the picture and the fold** go into the record too (`Console`), never one that
///   says what was typed or copied.
///
/// Wholly inside `#if DEBUG`, as the trap is: no other build has a word of it. Pure: Foundation only, checked in
/// Tests/checks/keyboard-trap (which compiles this file with `-D DEBUG`).
enum KeyboardTrapRules {
    // MARK: The switches

    /// Debug Mode's key in UserDefaults: the same word as the key of Settings' Debug Mode switch (MoveCount.swift's `DebugMode.key`,
    /// where a tree has that switch), on purpose: the trap follows that switch and has none of its own. In a tree without the switch,
    /// `-debugMode 1` turns the trap on for one run.
    static let switchKey = "debugMode"
    /// `-SillKeyboardTrapFrames 0`: the trap without its display link (the marks, the events and the console's lines alone), for
    /// the case that looking at every refresh is itself what keeps the flash away.
    static let framesKey = "SillKeyboardTrapFrames"
    /// `-SillKeyboardTrapClip 1`: a video of the whole screen kept at each mark (`KeyboardTrapClip`, iOS 27 on a device alone).
    static let clipKey = "SillKeyboardTrapClip"

    /// A switch as UserDefaults holds it: the pane's Bool (a number, to UserDefaults), or a launch argument's string ("1",
    /// "YES", "0"); nothing there, or anything else, `fallback`.
    static func on(stored: Any?, fallback: Bool) -> Bool {
        switch stored {
        case let text as String: return NSString(string: text).boolValue
        case let number as NSNumber: return number.boolValue
        default: return fallback
        }
    }

    // MARK: When the display link runs

    /// Whether the trap's display link runs: only with Debug Mode on, and only while iOS says a keyboard with a height is on the
    /// screen, or for `tail` after the last sign of one (a report of iOS's, a line of Sill's about the keyboard), or for
    /// `Trim.after` after a mark. At every other time there is no link at all, so the trap costs nothing at rest.
    struct Running: Equatable {
        /// How long the link goes on after the last keyboard went, and after the last sign of one coming: a keyboard's own motion
        /// takes 0.38 s, and a re-show follows a hide within a second where one does.
        static let tail = 1.5

        /// Debug Mode is on.
        private(set) var on = false
        /// The display link is wanted (`framesKey`).
        private(set) var frames = true
        /// A keyboard with a height is on the screen, as iOS last reported.
        private(set) var up = false
        /// The link runs at least until then.
        private(set) var until = -Double.infinity

        /// Debug Mode turned on or off, and whether its display link is wanted. A change of Debug Mode forgets everything: a
        /// keyboard that is up as it is turned on is told anew (`reported`).
        mutating func switches(on now: Bool, frames wanted: Bool) {
            if now != on { up = false; until = -Double.infinity }
            on = now
            frames = wanted
        }

        /// One keyboard report of iOS's: the height of its end frame, and whether it is a hide's. Every report is a sign.
        mutating func reported(height: Double, hiding: Bool, at time: Double) {
            up = !hiding && height > 1
            until = max(until, time + Self.tail)
        }

        /// A sign of a keyboard coming or going that is no report: Sill asked for one, or said something about it.
        mutating func sign(at time: Double) {
            until = max(until, time + Self.tail)
        }

        /// A mark: the link runs on for what a trim keeps after it.
        mutating func marked(at time: Double) {
            until = max(until, time + Trim.after)
        }

        /// Whether anything at all is recorded: the marks, the events, the console's lines.
        var records: Bool { on }

        /// Whether the display link runs at `time`.
        func runs(at time: Double) -> Bool { on && frames && (up || time < until) }
    }

    // MARK: What a refresh says: only what changed

    /// What changed between two looks: every key that is new or has another value, with its value now, and every key that is
    /// gone, with nil; in the keys' order, so a line reads the same however the look was made.
    static func changes(from old: [String: String], to new: [String: String]) -> [(key: String, value: String?)] {
        var all: [(key: String, value: String?)] = []
        for (key, value) in new where old[key] != value { all.append((key, value)) }
        for key in old.keys where new[key] == nil { all.append((key, nil)) }
        return all.sorted { $0.key < $1.key }
    }

    /// One refresh's line, `f <uptime> #<number> | key=value | key gone`, or nil when nothing changed: a keyboard that stands
    /// still writes nothing. `uptime`: the refresh's own time on the device's clock since it started (CACurrentMediaTime), to a
    /// tenth of a millisecond; `number`: the link's count of refreshes since it last started, so a refresh that was not looked at
    /// shows as a gap.
    static func frameLine(uptime: Double, number: Int, changes: [(key: String, value: String?)]) -> String? {
        guard !changes.isEmpty else { return nil }
        let parts = changes.map { change in change.value.map { clean(change.key, key: true) + "=" + clean($0, key: false) } ?? clean(change.key, key: true) + " gone" }
        return String(format: "f %.4f #%d | ", uptime, number) + parts.joined(separator: " | ")
    }

    /// A frame line read back (the reader's twin, Scripts/keyboard-record.py: the check holds both to one format).
    static func parse(frameLine line: String) -> (uptime: Double, number: Int, changes: [(key: String, value: String?)])? {
        let parts = line.components(separatedBy: " | ")
        let head = parts[0].split(separator: " ")
        guard parts.count >= 2, head.count == 3, head[0] == "f", let uptime = Double(head[1]), head[2].hasPrefix("#"),
              let number = Int(head[2].dropFirst()) else { return nil }
        var changes: [(key: String, value: String?)] = []
        for part in parts.dropFirst() {
            if let equals = part.firstIndex(of: "=") {
                changes.append((String(part[..<equals]), String(part[part.index(after: equals)...])))
            } else if part.hasSuffix(" gone") {
                changes.append((String(part.dropLast(5)), nil))
            } else {
                return nil
            }
        }
        return (uptime, number, changes)
    }

    /// A key or a value fit for a frame line: nothing that parts one (a bar, a line break), and in a key no "=".
    static func clean(_ text: String, key: Bool) -> String {
        var out = text.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
        if key { out = out.replacingOccurrences(of: "=", with: ":") }
        if key, out.hasSuffix(" gone") { out += "." }
        return out
    }

    /// A place on the screen, to half a point: `0,428 951×241`. Half points, so a view at rest reads the same at every refresh
    /// and one that moves reads another.
    static func place(x: Double, y: Double, width: Double, height: Double) -> String {
        func half(_ value: Double) -> String {
            let rounded = (value * 2).rounded() / 2
            return rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)
        }
        return "\(half(x)),\(half(y)) \(half(width))×\(half(height))"
    }

    // MARK: The console's lines

    /// Which of the lines Sill prints (a Debug build's console) go into the record while the trap is on: what Sill already says
    /// about the keyboard, the rows over it, the fold, the picture and Picture in Picture, each with the time it was read. Never a
    /// line that says what was typed or copied: the record holds when a keyboard came and from where, and nothing typed.
    enum Console {
        /// How a line that goes in begins. "keyboard": `keyboard:`, `keyboard timing:`, `keyboard frame:`, `keyboard ghost:` and
        /// `keyboard probe`, none of which names a key or a character.
        static let prefixes = ["keyboard:", "keyboard ", "text field:", "keys:", "duo:", "pip:", "display:", "full screen:", "viewport:",
                               "picture:", "turn:", "turning:", "background:", "keyframe:", "lock:"]
        /// How a line begins that never goes in, whatever else is so: the text system's calls and what went to the Mac
        /// (`textinput:`), every key (`hwkey:`), the clipboard, the input script and test.
        static let never = ["textinput", "hwkey", "clipboard", "input", "dictation"]
        /// The recorder's own echo of a report it has written already.
        static let echo = "keyboard report "
        /// The longest line taken, in characters; a longer one is cut there.
        static let longest = 400

        /// Whether `line` goes into the record.
        static func takes(_ line: String) -> Bool { takes(line, beginning: prefixes) }

        /// `takes` with other beginnings than `prefixes`: none of `prefixes` begins as `never` does today, so what `never` holds
        /// back shows only with one that would let it in (the check tries that; the app asks with `prefixes` alone).
        static func takes(_ line: String, beginning prefixes: [String]) -> Bool {
            guard !never.contains(where: line.hasPrefix), !line.hasPrefix(echo) else { return false }
            return prefixes.contains(where: line.hasPrefix)
        }

        /// Whether `line` is a sign of a keyboard coming or going, for which the display link runs on (`Running.sign`).
        static func isSign(_ line: String) -> Bool {
            takes(line) && (line.hasPrefix("keyboard") || line.hasPrefix("text field:"))
        }

        /// The line as it is written: `c ` before it, cut at `longest`.
        static func written(_ line: String) -> String { "c " + String(line.prefix(longest)) }
    }

    // MARK: Marks, and what a trim keeps

    /// The record is trimmed when Sill opens with a file over `KeyboardRecorder`'s limit. Until the trap the whole file went. Now
    /// the seconds round every mark stay (`before` and `after` it), the newest marks first while they fit in `marksRoom`, and of
    /// everything else the newest `restRoom`; where lines went, one line says how many.
    enum Trim {
        /// Kept before a mark: a person needs a second or two to see a flash and press two buttons, and what led to the flash
        /// came before it.
        static let before = 6.0
        /// Kept after a mark, and how long the display link runs on after one.
        static let after = 2.0
        /// Bytes of marked seconds kept, the newest first. The newest mark's are kept whole whatever their size.
        static let marksRoom = 300_000
        /// Bytes of everything else kept, the newest first.
        static let restRoom = 80_000
        /// How a mark's line begins, after its time.
        static let mark = "MARK"
        /// How the line begins that stands where lines went.
        static let gap = "~~~~"

        /// A line's time in seconds since the year began, from `MM-dd HH:mm:ss.SSS` at its start; nil for a line without one
        /// (a launch's header, a gap).
        static func time(of line: String) -> Double? {
            let text = Array(line.utf8)
            guard text.count >= 18, text[2] == 45, text[5] == 32, text[8] == 58, text[11] == 58, text[14] == 46 else { return nil }
            func number(_ from: Int, _ count: Int) -> Double? {
                var value = 0.0
                for index in from..<(from + count) {
                    guard text[index] >= 48, text[index] <= 57 else { return nil }
                    value = value * 10 + Double(text[index] - 48)
                }
                return value
            }
            guard let month = number(0, 2), let day = number(3, 2), let hour = number(6, 2), let minute = number(9, 2),
                  let second = number(12, 2), let milli = number(15, 3), month >= 1, month <= 12 else { return nil }
            let before: [Double] = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
            return ((before[Int(month) - 1] + day - 1) * 24 + hour) * 3600 + minute * 60 + second + milli / 1000
        }

        /// Whether a line is a mark's.
        static func isMark(_ line: String) -> Bool {
            guard time(of: line) != nil else { return false }
            return line.dropFirst(19).hasPrefix(mark)
        }

        /// From `mark` to `time`, in seconds, across a New Year too (a record has no year: a jump of more than half a year is
        /// the year turning).
        static func since(_ mark: Double, _ time: Double) -> Double {
            let year = 365.0 * 86400
            var delta = time - mark
            if delta > year / 2 { delta -= year }
            if delta < -year / 2 { delta += year }
            return delta
        }

        /// The lines a trim keeps, in their order: every line within `before` and `after` of a mark (the newest marks while
        /// they fit in `marksRoom`, the newest whole in any case), the newest `restRoom` of the others, the header of every
        /// launch that keeps a line, and a `gap` line wherever lines went.
        static func kept(_ lines: [String]) -> [String] {
            // Each line's time: its own, or the line's before it (a header: the line's after it).
            var times = [Double?](repeating: nil, count: lines.count)
            var last: Double?
            for index in lines.indices {
                if let own = time(of: lines[index]) { last = own }
                times[index] = lines[index].hasPrefix("====") ? nil : last
            }
            var keep = [Bool](repeating: false, count: lines.count)
            // The marks, the newest first.
            var room = marksRoom
            var first = true
            for index in lines.indices.reversed() where isMark(lines[index]) {
                guard let at = times[index] else { continue }
                var window: [Int] = []
                var bytes = 0
                for other in lines.indices {
                    guard let time = times[other], !lines[other].hasPrefix(gap) else { continue }
                    let delta = since(at, time)
                    if delta >= -before, delta <= after {
                        window.append(other)
                        if !keep[other] { bytes += lines[other].utf8.count + 1 }
                    }
                }
                guard first || bytes <= room else { continue }
                first = false
                room -= bytes
                for other in window { keep[other] = true }
            }
            // Of the rest, the newest.
            var rest = restRoom
            for index in lines.indices.reversed() where !keep[index] {
                let line = lines[index]
                guard !line.hasPrefix("===="), !line.hasPrefix(gap), !line.isEmpty else { continue }
                let bytes = line.utf8.count + 1
                guard bytes <= rest else { break }
                rest -= bytes
                keep[index] = true
            }
            // In order, with each launch's header and a line where lines went.
            var out: [String] = []
            var header: String?
            var dropped = 0
            for index in lines.indices {
                let line = lines[index]
                if line.hasPrefix("====") { header = line; continue }
                if line.hasPrefix(gap) { dropped += gapCount(line); continue }
                guard keep[index] else { if !line.isEmpty { dropped += 1 }; continue }
                if let own = header { out.append(own); header = nil }
                if dropped > 0 { out.append("\(gap) \(dropped) lines trimmed here"); dropped = 0 }
                out.append(line)
            }
            if dropped > 0, !out.isEmpty { out.append("\(gap) \(dropped) lines trimmed here") }
            return out
        }

        /// How many lines an earlier trim's gap line stands for.
        static func gapCount(_ line: String) -> Int {
            line.split(separator: " ").dropFirst().first.flatMap { Int($0) } ?? 0
        }
    }

    // MARK: The video kept at a mark

    /// `-SillKeyboardTrapClip 1` (`clipKey`): iOS 27's own rolling video of the whole screen, the system keyboard in it, of which
    /// the trap keeps the last `seconds` at each mark and nothing otherwise (ScreenCaptureKit's clip buffer: at most 15 s, in
    /// memory, nothing on disk until a mark).
    enum Clip {
        /// The seconds kept at a mark: `Trim.before`, the two a mark's own video trails it by at most, and the time the person
        /// needs. Under ScreenCaptureKit's 15.
        static let seconds = 12.0
        /// The clips kept in Documents; an older one goes as a new one comes.
        static let kept = 12

        /// The file's name for mark `number` of the launch that began at `launch` (seconds since 1970): sorts by time.
        static func name(launch: Int, number: Int) -> String { "keyboard-flash-\(launch)-\(String(format: "%03d", number)).mp4" }

        /// Which of the clips in the folder go, by name (they sort by time), so that `kept` stay with the new one counted.
        static func stale(_ names: [String]) -> [String] {
            let clips = names.filter { $0.hasPrefix("keyboard-flash-") && $0.hasSuffix(".mp4") }.sorted()
            return Array(clips.dropLast(max(0, kept - 1)))
        }
    }
}
#endif
