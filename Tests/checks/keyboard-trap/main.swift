// iOSClient/KeyboardTrapRules.swift on its own: the keyboard trap's rules (docs/steps/2026-12-26-keyboard-flash-trap.md).
//   swiftc -O -D DEBUG iOSClient/KeyboardTrapRules.swift Tests/checks/keyboard-trap/main.swift -o .build/checks/keyboard-trap/check
//   .build/checks/keyboard-trap/check iOSClient [a folder to write a sample record into]
import Foundation

typealias R = KeyboardTrapRules
var fails = 0, passes = 0
func check(_ ok: Bool, _ name: String) { if ok { passes += 1; print("ok  ", name) } else { fails += 1; print("FAIL", name) } }

/// A generator of its own, so a failure can be had again.
struct Dice {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
}

// MARK: - The switches

check(R.switchKey == "debugMode", "the trap's switch is Debug Mode's own key, so it follows that switch and has none of its own")
check(R.framesKey == "SillKeyboardTrapFrames" && R.clipKey == "SillKeyboardTrapClip", "the two launch arguments' names")
check(R.on(stored: nil, fallback: false) == false && R.on(stored: nil, fallback: true) == true, "nothing stored: the fallback")
check(R.on(stored: true, fallback: false) && !R.on(stored: false, fallback: true), "the pane's Bool")
check(R.on(stored: "1", fallback: false) && R.on(stored: "YES", fallback: false) && !R.on(stored: "0", fallback: true) && !R.on(stored: "NO", fallback: true),
      "a launch argument's string")
check(R.on(stored: NSNumber(value: 1), fallback: false) && !R.on(stored: NSNumber(value: 0), fallback: true), "a number")
check(R.on(stored: ["x"], fallback: true) && !R.on(stored: ["x"], fallback: false), "anything else: the fallback")

// MARK: - When the display link runs

do {
    var r = R.Running()
    check(!r.runs(at: 0) && !r.records, "at first nothing runs and nothing is recorded")
    r.reported(height: 241, hiding: false, at: 1)
    r.sign(at: 1)
    r.marked(at: 1)
    check(!r.runs(at: 1) && !r.runs(at: 1.2) && !r.records, "with Debug Mode off a keyboard, a sign and a mark run nothing")
}
do {
    var r = R.Running()
    r.switches(on: true, frames: true)
    check(r.records && !r.runs(at: 0) && !r.runs(at: 1000), "Debug Mode on and no keyboard: recorded, and no link at all")
    r.reported(height: 241, hiding: false, at: 10)
    check(r.up && r.runs(at: 10) && r.runs(at: 100) && r.runs(at: 100_000), "a keyboard with a height: the link runs for as long as it is up")
    r.reported(height: 241, hiding: true, at: 200)
    check(!r.up && r.runs(at: 200) && r.runs(at: 201.4) && !r.runs(at: 201.5) && !r.runs(at: 300), "it went: the link runs 1.5 s on, then stops")
    r.sign(at: 400)
    check(r.runs(at: 400) && r.runs(at: 401.49) && !r.runs(at: 401.5), "a sign (Sill asked, or said something about the keyboard): 1.5 s")
    r.reported(height: 0, hiding: false, at: 500)
    check(!r.up && r.runs(at: 501) && !r.runs(at: 501.6), "a report with no height (the hold that draws nothing) is no keyboard up, only a sign")
    r.reported(height: 1, hiding: false, at: 600)
    check(!r.up, "nor is one a point tall")
    r.marked(at: 700)
    check(r.runs(at: 701.9) && !r.runs(at: 702), "a mark: the link runs the 2 s a trim keeps after it")
    r.marked(at: 800)
    r.sign(at: 800.1)
    check(r.runs(at: 801.9), "a sign after a mark does not cut the mark's time short")
}
do {
    var r = R.Running()
    r.switches(on: true, frames: false)
    r.reported(height: 300, hiding: false, at: 5)
    r.marked(at: 6)
    check(r.records && !r.runs(at: 5) && !r.runs(at: 6), "-SillKeyboardTrapFrames 0: recorded, and never a link")
    r.switches(on: true, frames: true)
    check(r.runs(at: 7) && r.up, "the link wanted again: the keyboard that is up is still known")
}
do {
    var r = R.Running()
    r.switches(on: true, frames: true)
    r.reported(height: 300, hiding: false, at: 5)
    r.switches(on: false, frames: true)
    check(!r.runs(at: 5) && !r.up && !r.records, "Debug Mode turned off while a keyboard is up: the link stops at once")
    r.switches(on: true, frames: true)
    check(!r.runs(at: 6) && !r.up, "turned on again: nothing runs until iOS or the trap says a keyboard is up")
    r.reported(height: 300, hiding: false, at: 7)
    r.switches(on: false, frames: true)
    r.reported(height: 300, hiding: false, at: 8)
    check(!r.runs(at: 8.1), "a report that comes while it is off runs nothing")
}
check(R.Running.tail == 1.5, "the tail is 1.5 s")

// 20,000 random sessions' steps against the promises, kept apart from the rule.
do {
    var dice = Dice(state: 20261226)
    var r = R.Running()
    var on = false, frames = true, up = false
    var lastSign = -Double.infinity, lastMark = -Double.infinity
    var time = 0.0
    var broken: [String] = []
    for step in 0..<20_000 {
        time += Double(dice.below(4000)) / 1000
        switch dice.below(8) {
        case 0:
            let now = dice.chance(70), wanted = dice.chance(80)
            if now != on { up = false; lastSign = -Double.infinity; lastMark = -Double.infinity }
            on = now; frames = wanted
            r.switches(on: now, frames: wanted)
        case 1, 2:
            let height = [0.0, 1, 45, 241, 327][dice.below(5)], hiding = dice.chance(30)
            up = !hiding && height > 1
            lastSign = time
            r.reported(height: height, hiding: hiding, at: time)
        case 3, 4: lastSign = time; r.sign(at: time)
        case 5: lastMark = time; r.marked(at: time)
        default: break
        }
        let look = time + Double(dice.below(3000)) / 1000
        let runs = r.runs(at: look)
        let owed = look < lastSign + 1.5 || look < lastMark + 2
        if !on, runs { broken.append("step \(step): runs with Debug Mode off") }
        if !frames, runs { broken.append("step \(step): runs with the link not wanted") }
        if on, frames, up, !runs { broken.append("step \(step): a keyboard is up and the link does not run") }
        if on, frames, !up, runs != owed { broken.append("step \(step): no keyboard: runs \(runs), owed \(owed)") }
        if r.records != on { broken.append("step \(step): records \(r.records) with Debug Mode \(on)") }
    }
    check(broken.isEmpty, "20,000 random steps: never a link with Debug Mode off or the link not wanted; always one while a keyboard is up; at rest only for 1.5 s after a sign and 2 s after a mark" + (broken.first.map { " (\($0))" } ?? ""))
}

// MARK: - What a refresh says

func same(_ a: [(key: String, value: String?)], _ b: [(key: String, value: String?)]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.value == $1.value }
}

do {
    let a = ["row": "0,380 951×44 a1.00", "window": "0,0 951×669 shown", "first responder": "the picture's input view"]
    check(R.changes(from: a, to: a).isEmpty, "the same look twice: nothing changed")
    check(R.frameLine(uptime: 5, number: 3, changes: R.changes(from: a, to: a)) == nil, "so a keyboard that stands still writes no line")
    var b = a
    b["row"] = "0,376 951×44 a1.00"
    check(same(R.changes(from: a, to: b), [("row", "0,376 951×44 a1.00")]), "one value another: that key alone, with its value now")
    b["count typed"] = "1"
    b["window"] = nil
    check(same(R.changes(from: a, to: b), [("count typed", "1"), ("row", "0,376 951×44 a1.00"), ("window", nil)]),
          "a new key, a changed one and one that is gone, in the keys' order")
    check(same(R.changes(from: [:], to: a), a.keys.sorted().map { ($0, a[$0]) }), "from nothing: the whole look (the link's first refresh, and a mark's)")
    let line = R.frameLine(uptime: 12345.67891, number: 42, changes: R.changes(from: a, to: b))
    check(line == "f 12345.6789 #42 | count typed=1 | row=0,376 951×44 a1.00 | window gone", "the line: f, the uptime to a tenth of a millisecond, the refresh's number, what changed")
    let back = line.flatMap(R.parse(frameLine:))
    check(back.map { $0.number == 42 && abs($0.uptime - 12345.6789) < 0.00001 && same($0.changes, R.changes(from: a, to: b)) } == true, "and read back as it was written")
}
do {
    var many: [String: String] = [:]
    for index in 0..<40 { many["key \(index * 7919 % 101)"] = "\(index)" }
    let keys = R.changes(from: [:], to: many).map(\.key)
    check(keys == keys.sorted() && keys.count == 40, "forty keys come in their order, whatever order the look was made in")
}
check(R.clean("a|b\nc\rd=e", key: false) == "a/b c d=e" && R.clean("a|b=c", key: true) == "a/b:c", "a value never parts a line, nor a key its value")
check(R.clean("x gone", key: true) != "x gone", "a key is never read as gone")
check(R.parse(frameLine: "report WillShow: begin 0,0 0×0") == nil && R.parse(frameLine: "f x #1 | a=b") == nil && R.parse(frameLine: "f 1.0 #1 | nonsense") == nil
      && R.parse(frameLine: "f 1.0 #1") == nil, "what is no refresh's line is not read as one")
check(R.place(x: 0, y: 428, width: 951, height: 241) == "0,428 951×241" && R.place(x: 0.2, y: 427.6, width: 951, height: 241.3) == "0,427.5 951×241.5"
      && R.place(x: -3.75, y: 0.24, width: 10, height: 0) == "-4,0 10×0", "a place, to half a point: at rest the same at every refresh")

// Random looks: what was written, read back and put on the look before, is the look now.
do {
    var dice = Dice(state: 7)
    let pool = ["window UIRemoteKeyboardWindow#1f2", "row the key row #a1", "input view", "first responder", "count typed", "picture", "app", "odd|key=x", "k gone"]
    let values = ["0,428 951×241 a1.00", "hidden", "a|b", "x=y", "", "nobody", "line\nbreak"]
    var old: [String: String] = [:]
    var bad = 0
    for round in 0..<3000 {
        var new = old
        for _ in 0..<dice.below(4) {
            let key = pool[dice.below(pool.count)]
            if dice.chance(25) { new[key] = nil } else { new[key] = values[dice.below(values.count)] }
        }
        let changes = R.changes(from: old, to: new)
        let line = R.frameLine(uptime: Double(round) / 120, number: round, changes: changes)
        if changes.isEmpty != (line == nil) { bad += 1 }
        if let line {
            guard !line.contains("\n"), let back = R.parse(frameLine: line), back.number == round else { bad += 1; continue }
            // On cleaned keys and values, as the reader has them.
            var applied: [String: String] = [:]
            for (key, value) in old { applied[R.clean(key, key: true)] = R.clean(value, key: false) }
            for change in back.changes { applied[change.key] = change.value }
            var wanted: [String: String] = [:]
            for (key, value) in new { wanted[R.clean(key, key: true)] = R.clean(value, key: false) }
            if applied != wanted { bad += 1 }
        }
        old = new
    }
    check(bad == 0, "3,000 random looks: a line exactly when something changed, on one line, and the reader's look is the trap's" + (bad > 0 ? " (\(bad) wrong)" : ""))
}

// MARK: - The console's lines

do {
    let taken = ["keyboard: the Keyboard button: automatic → own; make it the person's", "keyboard timing: show 3 (old): the ask's turn ended 21.4 ms after the ask",
                 "keyboard frame: top 428, 241 pt tall", "keyboard ghost: show 2 frame 1: CALayer 0,0 951×241 in UIRemoteKeyboardWindow",
                 "keyboard probe 12.345: UIKeyboardWillShowNotification: begin none", "text field: the keyboard comes up by itself",
                 "keys: lifted 34 pt, the key row 10 pt above the keyboard at 414", "duo: hinge flat 178.0°", "pip: playing (iOS started it)",
                 "display: the picture was interrupted", "full screen: hidden by Settings › Full Screen", "viewport: 935×567 pt, scale 3",
                 "picture: 12.000 s: the panel at 8.0,60.0", "turn: at 2 s, asking for portrait", "turning: asked: answer 2, hinge flat",
                 "background: Sill left with a session", "keyframe: the picture was interrupted; asked the Mac for a keyframe", "lock: cover none"]
    check(taken.allSatisfy(R.Console.takes), "what Sill says of the keyboard, the rows, the fold, the picture and Picture in Picture goes into the record")
    let never = ["textinput: insertText \"p\"", "textinput: sent \"password\"", "hwkey: usage 4 down via pressesBegan: to the Mac", "clipboard: copied 12 characters",
                 "input test: typing", "input script: key a", "dictation: heard", "session: Noah’s MacBook Pro not connected", "harness: a photo", "menus: File open",
                 "", "keyboards: two", "the keyboard: x", " keyboard: x", "window: Safari — Bank"]
    check(never.allSatisfy { !R.Console.takes($0) }, "never a line of what was typed or copied, nor any line that is not about these")
    check(!R.Console.takes("keyboard report WillShow: begin 0,0 0×0, end 0,428 951×241, 383 ms"), "nor the recorder's own echo of a report it has written already")
    check(R.Console.never.allSatisfy { word in !R.Console.takes(word + ": keyboard: text field: duo:") }, "a line that begins as one that never goes in stays out, whatever it says after")
    // By name here, not by the rule's own list: and with beginnings that would let each of them in, so that it is `never` that holds it back.
    let held = ["textinput: sent \"password\"", "hwkey: usage 4 down", "clipboard: copied 12 characters", "input script: key a", "dictation: heard"]
    let wide = R.Console.prefixes + ["textinput", "hwkey", "clipboard", "input", "dictation"]
    for line in held {
        check(!R.Console.takes(line, beginning: wide), "held back even by a list that would let it in: \(line.prefix(while: { $0 != ":" }))")
    }
    check(R.Console.takes("keyboard: x", beginning: wide), "and that wider list does let in what may go in")
    check(R.Console.isSign("keyboard: the Keyboard button: automatic → own") && R.Console.isSign("text field: the keyboard comes up by itself")
          && !R.Console.isSign("duo: hinge flat 178.0°") && !R.Console.isSign("display: frozen") && !R.Console.isSign("textinput: keyboard"),
          "a line about the keyboard is a sign for the link; the fold's and the picture's are not, and never a line that stays out")
    let long = "keyboard: " + String(repeating: "x", count: 1000)
    check(R.Console.written("duo: hinge flat") == "c duo: hinge flat" && R.Console.written(long).count == 402, "written with c before it, cut at 400 characters")
}

// MARK: - Marks, and what a trim keeps

typealias T = R.Trim
check(T.before == 6 && T.after == 2, "six seconds before a mark and two after it are kept")
do {
    let first: Double? = T.time(of: "01-01 00:00:00.000 x"), second: Double? = T.time(of: "01-02 03:04:05.678 report")
    let wanted: Double = 86400.0 + 3.0 * 3600.0 + 4.0 * 60.0 + 5.678
    check(first == 0 && second.map { abs($0 - wanted) < 0.0001 } == true, "a line's time, from its start")
    let december: Double? = T.time(of: "12-25 22:18:08.051 report WillShow")
    let late: Double = 358.0 * 86400.0 + 22.0 * 3600.0 + 18.0 * 60.0 + 8.051
    check(december.map { abs($0 - late) < 0.0001 } == true, "in December too")
    let none: [String] = ["==== Sill opened, build 4", "", "12-25 22:18:08", "1x-25 22:18:08.051 a", "12/25 22:18:08.051 a", "13-25 22:18:08.051 a", "00-25 22:18:08.051 a", "~~~~ 12 lines trimmed here"]
    check(none.allSatisfy { T.time(of: $0) == nil }, "a header, a gap and a broken line have none")
}
check(T.isMark("12-25 22:18:08.051 MARK 3: a screenshot") && T.isMark("12-25 22:18:08.051 MARK: a screenshot was taken here")
      && !T.isMark("12-25 22:18:08.051 report WillShow MARK") && !T.isMark("MARK 3") && !T.isMark("12-25 22:18:08.051 c keyboard: MARK"),
      "a mark's line: MARK right after its time, nowhere else")
check(T.since(100, 104.5) == 4.5 && T.since(100, 97) == -3, "from a mark to a line")
do {
    let eve = T.time(of: "12-31 23:59:58.000 x")!, morning = T.time(of: "01-01 00:00:01.500 x")!
    check(abs(T.since(eve, morning) - 3.5) < 0.001 && abs(T.since(morning, eve) + 3.5) < 0.001, "across a New Year too")
}

func stamp(_ seconds: Double) -> String {
    // From 12-25 00:00:00.000.
    let whole = Int(seconds * 1000 + 0.5)
    let ms = whole % 1000, s = whole / 1000 % 60, m = whole / 60_000 % 60, h = whole / 3_600_000 % 24, d = whole / 86_400_000
    return String(format: "12-%02d %02d:%02d:%02d.%03d", 25 + d, h, m, s, ms)
}

/// What a trim promises of `lines`, held against its answer; nil when all holds.
func promises(_ lines: [String], _ out: [String]) -> String? {
    let body = out.filter { !$0.hasPrefix(T.gap) }
    // In order, and nothing new.
    var at = 0
    for line in body {
        while at < lines.count, lines[at] != line { at += 1 }
        if at == lines.count { return "a line that was not there, or out of order: \(line.prefix(60))" }
        at += 1
    }
    let kept = Set(body)
    let marks = lines.filter(T.isMark)
    // The newest mark's seconds, whole.
    if let newest = marks.last, let time = T.time(of: newest) {
        for line in lines {
            guard let own = T.time(of: line), !line.hasPrefix(T.gap) else { continue }
            let delta = T.since(time, own)
            if delta >= -6, delta <= 2, !kept.contains(line) { return "a line of the newest mark's seconds went: \(line.prefix(60))" }
        }
    }
    // Of the lines outside every kept mark's seconds, the kept ones are the newest, and fit the room.
    let keptMarks = marks.filter(kept.contains).compactMap(T.time(of:))
    func marked(_ line: String) -> Bool {
        guard let own = T.time(of: line) else { return false }
        return keptMarks.contains { let d = T.since($0, own); return d >= -6 && d <= 2 }
    }
    var seenDropped = false
    var restBytes = 0
    for line in lines.reversed() where T.time(of: line) != nil && !marked(line) {
        if kept.contains(line) {
            if seenDropped { return "of the lines no mark keeps, an older one stayed where a newer one went: \(line.prefix(60))" }
            restBytes += line.utf8.count + 1
        } else {
            seenDropped = true
        }
    }
    if restBytes > T.restRoom { return "\(restBytes) bytes of unmarked lines kept, over the room" }
    // Every line that went is counted in a gap.
    let counted = out.filter { $0.hasPrefix(T.gap) }.reduce(0) { $0 + T.gapCount($1) }
    let before = lines.filter { T.time(of: $0) != nil }.count + lines.filter { $0.hasPrefix(T.gap) }.reduce(0) { $0 + T.gapCount($1) }
    let after = body.filter { T.time(of: $0) != nil }.count
    if before - after != counted { return "\(before - after) lines went and the gaps say \(counted)" }
    // A launch's header stays with its lines, and no header stands alone.
    for (index, line) in out.enumerated() where line.hasPrefix("====") {
        if index + 1 >= out.count || out[index + 1].hasPrefix("====") { return "a header with no line under it" }
    }
    return nil
}

do {
    // One launch, a line every 0.1 s for 800 s (about 600 KB), marks at 100 s and 500 s.
    var lines = ["==== Sill opened, build 4, standing hold on, holder 0 pt"]
    for step in 0..<8000 {
        let t = Double(step) / 10
        if step == 1000 { lines.append(stamp(t) + " MARK 1: a screenshot; the 6 s before it and the 2 s after it are kept  (uptime 100.0000)") }
        if step == 5000 { lines.append(stamp(t) + " MARK 2: a screenshot; the 6 s before it and the 2 s after it are kept  (uptime 500.0000)") }
        lines.append(stamp(t) + " f \(String(format: "%.4f", t)) #\(step) | row the key row #a1=0,\(380 - step % 7) 951×44 a1.00")
    }
    let out = T.kept(lines)
    check(promises(lines, out) == nil, "a record of 600 KB with two marks: what a trim promises holds" + (promises(lines, out).map { " (\($0))" } ?? ""))
    func has(_ t: Double) -> Bool { out.contains { $0.hasPrefix(stamp(t) + " f ") } }
    check(has(94.0) && has(100.0) && has(102.0) && !has(93.9) && !has(102.1), "the first mark's seconds stay to the tenth: from 6 s before it to 2 s after")
    check(has(494.0) && has(502.0) && !has(493.9) && !has(502.1) && has(799.9) && has(720.0), "the second mark's too, and the newest lines")
    check(!has(50.0) && !has(400.0) && !has(650.0), "and the rest went")
    check(out.first == lines.first && out.filter { $0.hasPrefix("====") }.count == 1, "the launch's header is kept once, first")
    check(out.filter { $0.hasPrefix(T.gap) }.count == 3 && out[1].hasPrefix("~~~~ 940 lines trimmed here"), "a line says how many went, wherever lines went")
    let bytes = out.reduce(0) { $0 + $1.utf8.count + 1 }
    check(bytes < T.restRoom + 30_000 && bytes > T.restRoom / 2, "what is left is small: \(bytes) bytes")
    check(T.kept(out) == out, "a trim of what a trim left changes nothing")
}
do {
    // Marks whose seconds are too many for the room: the newest first, the newest whole in any case.
    var lines = ["==== Sill opened, build 4"]
    var t = 0.0
    for mark in 1...12 {
        var placed = false
        for _ in 0..<600 {      // 8 s of refreshes, about 50 KB, the mark 6 s into them
            t += 8.0 / 600
            lines.append(stamp(t) + " f \(String(format: "%.4f", t)) #1 | view 1f2/0.0 UIInputSetHostView=0,428 951×241 a1.00")
            if !placed, t >= Double(mark) * 30 - 24 { placed = true; lines.append(stamp(t) + " MARK \(mark): a screenshot") }
        }
        t = Double(mark) * 30
    }
    let out = T.kept(lines)
    let marks = out.filter(T.isMark)
    check(promises(lines, out) == nil, "twelve marks of 50 KB each: the promises hold" + (promises(lines, out).map { " (\($0))" } ?? ""))
    check(marks.count >= 4 && marks.count < 12 && marks.last?.contains("MARK 12:") == true && !marks.contains { $0.contains("MARK 1:") },
          "the newest marks stay while they fit the room, the oldest go (\(marks.count) of 12 stayed)")
    let one = ["==== Sill opened"] + (0..<9000).map { stamp(Double($0) / 1500) + " f 1.0 #1 | view 1f2/0.0 UIInputSetHostView=0,\($0) 951×241 a1.00" } + [stamp(6.0) + " MARK 1: a screenshot"]
    let kept = T.kept(one)
    check(kept.count == one.count && one.reduce(0) { $0 + $1.utf8.count } > T.marksRoom, "the newest mark's seconds stay whole, though they alone are over the room")
}
do {
    // A mark soon after Sill opened again: its seconds reach back into the launch before, whose header stays too.
    var lines = ["==== Sill opened, build 4"]
    for step in 0..<6000 { lines.append(stamp(Double(step) / 10) + " report WillShow: begin 0,0 0×0, end 0,428 951×241, 383 ms  FROM THE TOP (\(step) this run)") }
    lines.append("==== Sill opened, build 5")
    lines.append(stamp(602) + " an input view in a window: none → none; take (hardware keyboard)")
    lines.append(stamp(603) + " MARK 1: a screenshot")
    lines.append(stamp(604) + " took the keyboard: none → automatic")
    for step in 0..<3000 { lines.append(stamp(700 + Double(step) / 10) + " report DidShow: begin 0,0 0×0, end 0,428 951×241, 383 ms, the newest \(step)") }
    let out = T.kept(lines)
    check(promises(lines, out) == nil, "a mark across two launches: the promises hold" + (promises(lines, out).map { " (\($0))" } ?? ""))
    check(out.contains("==== Sill opened, build 4") && out.contains("==== Sill opened, build 5") && out.contains { $0.hasPrefix(stamp(597.0)) } && out.contains { $0.hasPrefix(stamp(599.9)) },
          "both launches' headers, and the seconds before the mark from the launch before")
}
do {
    // No mark at all: the newest lines, as much as the room holds; and a small file is left as it is.
    var lines = ["==== Sill opened, build 4"]
    for step in 0..<9000 { lines.append(stamp(Double(step)) + " report WillHide: begin 0,428 951×241, end 0,669 951×241, 383 ms, \(step)") }
    let out = T.kept(lines)
    check(promises(lines, out) == nil && out.count > 500 && out.count < 2000 && out.last == lines.last, "no mark: the newest lines alone, as many as the room holds")
    let small = Array(lines.prefix(200))
    check(T.kept(small) == small, "a record that fits is left as it is")
    check(T.kept([]) == [] && T.kept(["==== Sill opened"]) == [] && T.kept([""]) == [], "nothing gives nothing, and a header with no line under it goes")
}
do {
    // Random records.
    var dice = Dice(state: 99)
    var wrong: String?
    for round in 0..<60 where wrong == nil {
        var lines: [String] = []
        var t = Double(dice.below(1000))
        let count = 500 + dice.below(9000)
        for index in 0..<count {
            t += Double(dice.below(400)) / 1000
            if index == 0 || dice.chance(1) && dice.chance(20) { lines.append("==== Sill opened, build \(round).\(index)") }
            if dice.chance(1) && dice.chance(30) { lines.append(stamp(t) + " MARK \(index): a screenshot") }
            lines.append(stamp(t) + " f \(String(format: "%.4f", t)) #\(index) | " + String(repeating: "k=v | ", count: 1 + dice.below(30)) + "n=\(index)")
        }
        let out = T.kept(lines)
        wrong = promises(lines, out).map { "round \(round): \($0)" }
        if wrong == nil, T.kept(out) != out { wrong = "round \(round): a second trim changed it" }
    }
    check(wrong == nil, "60 random records: the promises hold, and a second trim changes nothing" + (wrong.map { " (\($0))" } ?? ""))
}

// MARK: - The video kept at a mark

check(R.Clip.seconds <= 15 && R.Clip.seconds >= T.before + T.after, "a mark's video is no longer than iOS keeps (15 s) and no shorter than what the record keeps round it")
check(R.Clip.name(launch: 1798261234, number: 3) == "keyboard-flash-1798261234-003.mp4", "its name")
do {
    let names = (1...12).map { R.Clip.name(launch: 1798261234, number: $0) }
    check(R.Clip.name(launch: 1798261234, number: 9) < R.Clip.name(launch: 1798261234, number: 10) && R.Clip.name(launch: 1798261234, number: 999) < R.Clip.name(launch: 1798261300, number: 1),
          "the names sort by time")
    check(R.Clip.stale(Array(names.prefix(11))) == [] && R.Clip.stale(names.shuffled()) == [names[0]] && R.Clip.stale(names + [R.Clip.name(launch: 1798261300, number: 1)]) == Array(names.prefix(2)),
          "twelve at most are kept with the new one counted: the oldest go")
    check(R.Clip.stale(["a-holiday.mp4", "zebra.mp4"] + names) == [names[0]], "a video that is not the trap's never goes, and is not counted")
    let others = ["keyboard-flash.log", "Sill Recordings", "Inbox", "holiday.mp4", "keyboard-flash-notes.txt"]
    check(R.Clip.stale(others + names + names.map { $0 + ".part" }).allSatisfy { names.contains($0) } && !R.Clip.stale(others + names).contains("keyboard-flash.log"),
          "never the record itself, nor anything else in the folder")
}

// MARK: - The wiring, as text

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "iOSClient"
func text(_ file: String) -> String { (try? String(contentsOfFile: folder + "/" + file, encoding: .utf8)) ?? "" }

/// What a build without DEBUG compiles of `text`: every `#if DEBUG` block left out.
func released(_ text: String) -> String {
    var kept: [String] = []
    var stack: [(on: Bool, debug: Bool)] = []
    for line in text.components(separatedBy: "\n") {
        let word = line.trimmingCharacters(in: .whitespaces)
        if word.hasPrefix("#if") {
            stack.append((word != "#if DEBUG", word == "#if DEBUG" || word == "#if !DEBUG"))
        } else if word.hasPrefix("#else"), let last = stack.last, last.debug {
            stack[stack.count - 1].on = !last.on
        } else if word.hasPrefix("#endif"), !stack.isEmpty {
            stack.removeLast()
        } else if stack.allSatisfy(\.on) {
            kept.append(line)
        }
    }
    return kept.joined(separator: "\n")
}
check(released("a\n#if DEBUG\nb\n#else\nc\n#endif\nd\n#if os(iOS)\ne\n#endif") == "a\nc\nd\ne", "the rule for what a released build compiles is right on a sample")

let trap = text("KeyboardTrap.swift"), rules = text("KeyboardTrapRules.swift"), overlay = text("InputOverlay.swift")
let files = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".swift") }.sorted()
check(!trap.isEmpty && !rules.isEmpty && files.count > 100, "the app's sources are read (\(files.count) files)")
check(released(trap).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && released(rules).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      "the trap and its rules are wholly inside #if DEBUG: no other build has a line of them")
do {
    let named = files.filter { let out = released(text($0)); return out.contains("KeyboardTrap") || out.contains("keyboardTrapProbe") }
    check(named.isEmpty, "and no other build names the trap anywhere" + (named.isEmpty ? "" : " (\(named.joined(separator: ", ")))"))
    let modes = files.filter { released(text($0)).range(of: "debug ?mode", options: [.regularExpression, .caseInsensitive]) != nil }
    check(modes.isEmpty, "nor Debug Mode" + (modes.isEmpty ? "" : " (\(modes.joined(separator: ", ")))"))
}
check(trap.contains("KeyboardTrapRules.on(stored: defaults.object(forKey: KeyboardTrapRules.switchKey), fallback: false)"), "the trap is on with Debug Mode alone, off unless turned on")
check(trap.contains("if on, !was { install() } else if !on, was { uninstall() }") && trap.contains("observers.forEach(NotificationCenter.default.removeObserver)")
      && trap.contains("console.stop()\n        stopLink()\n        stopClip()\n        endTurns("), "off, it listens to nothing, reads no console, runs no link, keeps no video and watches no turn")
check(trap.contains("        evaluate()\n        watchTurns()\n    }") && trap.contains("endTurns(\"iOS's report (\"") && trap.contains("DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: over)")
      && trap.components(separatedBy: "CFRunLoopAddObserver(").count == 2 && trap.components(separatedBy: "CFRunLoopRemoveObserver(").count == 2,
      "the main thread's turns are watched from an ask to iOS's next report alone, a second at most")
check(trap.components(separatedBy: "guard rule.records else { return }").count == 4 && trap.contains("guard let self, self.rule.records else { return }"), "an ask, a count and a mark do nothing with Debug Mode off")
check(trap.contains("if rule.runs(at: Self.now()) { startLink() } else { stopLink() }") && trap.contains("guard rule.runs(at: at) else { stopLink(); return }")
      && trap.components(separatedBy: "CADisplayLink(").count == 2, "the one display link runs by the rule alone, and stops itself")
check(trap.contains("KeyboardTrapRules.frameLine(uptime: at, number: number, changes: KeyboardTrapRules.changes(from: last, to: seen))") && trap.contains("last = seen"),
      "a refresh writes only what changed since the refresh before")
check(trap.contains("guard KeyboardTrapRules.Console.takes(line) else { return }") && trap.contains("KeyboardTrapRules.Console.written(line)"),
      "a line of the console goes in only by the rule")
check(trap.contains("forName: UIApplication.userDidTakeScreenshotNotification") && trap.contains("self?.mark(\"a screenshot\")"), "a screenshot is the mark")
check(trap.contains("KeyboardTrapRules.changes(from: [:], to: look())") && trap.contains("rule.marked(at: at)") && trap.contains("exportClip(mark: marks)"),
      "a mark writes the whole look, runs the link on, and asks for its video")
for word in ["textInputMode", "activeInputModes", "inputAssistantItem", "reloadInputViews", "becomeFirstResponder()", "resignFirstResponder()", "makeKey", "endEditing"] {
    check(!trap.contains(word), "the trap never moves the keyboard nor asks iOS about it: no \(word)")
}
for word in ["StreamClient", "URLSession", "NWConnection", "sendInput", ".send("] {
    check(!trap.contains(word), "nothing leaves the device: no \(word) in the trap")
}
check(trap.contains("SillDocuments.keyboardClips") && !trap.contains("documentDirectory") && !trap.contains("documentsDirectory"),
      "a mark's video goes beside the record, through the one owner of Documents")
check(trap.contains("KeyboardTrapRules.on(stored: UserDefaults.standard.object(forKey: KeyboardTrapRules.clipKey), fallback: false)")
      && trap.components(separatedBy: "#if canImport(ScreenCaptureKit) && !targetEnvironment(simulator)").count == 7,
      "the video only when asked for, and only where iOS has it")
check(overlay.contains("DispatchQueue.main.async { KeyboardTrap.shared.start() }"), "the trap starts with the first stream screen's keyboard monitor, a turn after it")
check(overlay.contains("""
        KeyboardTrap.shared.asked("first responder, " + (automatic ? "with nothing drawn" : "for the person's keyboard"))
        #endif
        let became = super.becomeFirstResponder()
""") && overlay.contains("""
        KeyboardTrap.shared.asked("first responder given up")
        #endif
        let resigned = super.resignFirstResponder()
""") && overlay.contains("""
        if isFirstResponder { KeyboardTrap.shared.asked("the input views reloaded, for " + (automatic ? "nothing drawn" : "the person's keyboard")) }
        #endif
        if isFirstResponder { reloadInputViews() }
""") && overlay.contains("""
        KeyboardTrap.shared.asked("the input views reloaded, to read where the keyboard is")
        #endif
        holder.reloadInputViews()
""") && overlay.contains("""
        KeyboardTrap.shared.asked("the input views reloaded, for the kind of place")
        #endif
        view.reloadInputViews()
"""), "each ask of UIKit's is written before it is made: first responder taken and given up, the input views reloaded for a swap, for the kind of place and for a reading")
check(overlay.components(separatedBy: "reloadInputViews()").count == 4 && overlay.components(separatedBy: "super.becomeFirstResponder()").count == 2
      && overlay.components(separatedBy: "super.resignFirstResponder()").count == 2, "and there is no other such ask in the input view's file")
check(overlay.contains("KeyboardTrap.shared.count(dictated ? \"dictated\" : \"typed\")") && overlay.contains("KeyboardTrap.shared.count(\"typed\")")
      && overlay.components(separatedBy: "KeyboardTrap.shared.count(\"the text system told that the document changed\")").count == 3
      && overlay.contains("KeyboardTrap.shared.count(\"an input view made\")"), "a key typed, the text system told and an input view made are counted, never what")
check(overlay.contains("KeyboardTrap.trim(url)") && !overlay.contains("try? FileManager.default.removeItem(at: url)"), "the record over its limit is trimmed round its marks, not thrown away")
check(overlay.contains("static func raw(_ text: String) {\n        guard let url else { return }\n        queue.async { append(text, to: url) }"), "the trap's lines go into the one record, in the recorder's own order")
do {
    // No console line that goes into the record is one Sill prints with what was typed.
    var leaks: [String] = []
    for file in files {
        for line in text(file).components(separatedBy: "\n") {
            guard let at = line.range(of: "print(\"") else { continue }
            let said = String(line[at.upperBound...])
            guard R.Console.prefixes.contains(where: said.hasPrefix) else { continue }
            if said.contains("debugDescription") || said.contains("\\(text") || said.contains("\\(typed") || said.contains("\\(marked") || said.contains("\\(string") {
                leaks.append("\(file): \(said.prefix(70))")
            }
        }
    }
    check(leaks.isEmpty, "no line Sill prints under a name the record takes says what was typed" + (leaks.first.map { " (\($0))" } ?? ""))
    check(overlay.contains("print(\"textinput: \" + line())") && overlay.contains("var line = \"hwkey: usage "), "what was typed is printed under textinput and hwkey, which never go in")
}
do {
    let screen = text("StreamScreen.swift"), upright = text("PortraitStreamScreen.swift")
    check(screen.contains(".keyboardTrapProbe(\"the bar\")") && upright.contains(".keyboardTrapProbe(\"the key row alone over the keyboard\")")
          && upright.contains(".keyboardTrapProbe(\"the Keyboard toggle\")") && upright.contains(".keyboardTrapProbe(\"the key row\")") && upright.contains(".keyboardTrapProbe(\"row 1\")"),
          "Sill's rows over the keyboard are read by name: the bar, row 1, the key row, the key row alone, the Keyboard toggle")
    check(trap.contains("background { KeyboardTrapProbe(name: name).allowsHitTesting(false).accessibilityHidden(true) }") && trap.contains("view.isUserInteractionEnabled = false"),
          "a row's probe is behind it, takes no touch and is nothing to VoiceOver")
}
do {
    let plain = text("Info.plist"), debug = text("Info-Debug.plist")
    check(!plain.isEmpty && !plain.contains("NSScreenCaptureUsageDescription") && debug.contains("<key>NSScreenCaptureUsageDescription</key>"),
          "only the Debug build's Info.plist asks to record the screen")
    let project = text("Sill.xcodeproj/project.pbxproj")
    check(project.components(separatedBy: "KeyboardTrap.swift").count == 7 && project.components(separatedBy: "KeyboardTrapRules.swift").count == 7,
          "both files are in the project: a build file, a file reference, the group and the sources, each")
    check(text("SillDocuments.swift").contains("static var keyboardClips: URL { documents }") && released(text("SillDocuments.swift")).contains("keyboardClips") == false,
          "the videos' place is a development build's alone")
}

// MARK: - A sample record, for the reader

if CommandLine.arguments.count > 2 {
    // What a trap writes round a mark: an ask, iOS's reports, refreshes, the console, the mark. Scripts/keyboard-record.py reads it
    // (run.sh holds its words against these lines), so the reader and the rules keep to one format.
    var lines = ["==== Sill opened, build 4, standing hold on, holder 0 pt"]
    func at(_ t: Double) -> String { stamp(79_200 + t) }      // 12-25 22:00:00 on
    lines.append(at(0.000) + " trap: on (Debug Mode); refreshes looked at while a keyboard is up; uptime 5000.0000; the screen 951×669 at up to 120 a second; iOS 27.3")
    lines.append(at(1.000) + " the Keyboard button: automatic → own; make it the person's")
    lines.append(at(1.001) + " ask: the input views reloaded, for the person's keyboard  (uptime 5001.0010)")
    var look: [String: String] = [:]
    var number = 0
    func refresh(_ t: Double, _ change: (inout [String: String]) -> Void, note: String = "") {
        var now = look
        change(&now)
        number += 1
        if let line = R.frameLine(uptime: 5000 + t, number: number, changes: R.changes(from: look, to: now)) { lines.append(at(t) + " " + line + note) }
        look = now
    }
    refresh(1.002) {
        $0["app"] = "active"
        $0["window UIWindow#1a0 (Sill's)"] = "0,0 951×669 shown a1.00 KEY level 0, its scene in front"
        $0["window UIRemoteKeyboardWindow#2b0"] = "0,0 951×669 shown a1.00 level 1, its scene in the background"
        $0["input view"] = "#3c0 8,60 935×567 a1.00, first responder, holds with nothing drawn"
        $0["first responder"] = "the picture's input view"
        $0["row the bar #4d0"] = "0,0 951×52 a1.00"
        $0["count typed"] = "12"
    }
    lines.append(at(1.070) + " report WillShow: begin 0,0 0×0, end 0,428 951×241, 383 ms  FROM THE TOP (1 this run)")
    lines.append(at(1.071) + " c keyboard timing: show 1: iOS's report came 69.2 ms after the ask")
    refresh(1.078) {
        $0["input view"] = "#3c0 8,60 935×567 a1.00, first responder, holds the person's keyboard"
        $0["window UIRemoteKeyboardWindow#2b0"] = "0,0 951×669 shown a1.00 level 1, its scene in front"
        $0["view 2b0/0.0 UIInputSetHostView"] = "0,0 951×241 a1.00"
    }
    refresh(1.086) { $0["view 2b0/0.0 UIInputSetHostView"] = "0,640 951×241 a1.00" }
    refresh(1.095) { $0["view 2b0/0.0 UIInputSetHostView"] = "0,590 951×241 a1.00" }
    refresh(1.450) { $0["view 2b0/0.0 UIInputSetHostView"] = "0,428 951×241 a1.00" }
    lines.append(at(1.455) + " report DidShow: begin 0,0 0×0, end 0,428 951×241, 383 ms")
    refresh(2.500) { $0["count typed"] = "13" }
    lines.append(at(3.200) + " c duo: hinge flat 177.9°")
    lines.append(at(4.000) + " MARK 1: a screenshot; the 6 s before it and the 2 s after it are kept  (uptime 5004.0000)")
    number += 1
    lines.append(at(4.000) + " " + R.frameLine(uptime: 5004, number: number, changes: R.changes(from: [:], to: look))! + "  (the whole look, at the mark)")
    lines.append(at(4.300) + " clip: mark 1: its video is keyboard-flash-1798261234-001.mp4: at most the 12 s that end at uptime 5004.0020  (uptime 5004.3000)")
    refresh(5.000, { $0["count typed"] = "14" })
    let sample = CommandLine.arguments[2] + "/sample.log"
    try? (lines.joined(separator: "\n") + "\n").write(toFile: sample, atomically: true, encoding: .utf8)
    check(FileManager.default.fileExists(atPath: sample), "a sample record is written for the reader")
    check(lines.filter { $0.contains(" f ") }.allSatisfy { line in R.parse(frameLine: String(line.dropFirst(19)).components(separatedBy: "  (the whole look")[0]) != nil },
          "every refresh's line of the sample reads back")
    check(T.kept(lines) == lines, "and a trim leaves the small sample as it is")
}

print("\(passes) checks passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
