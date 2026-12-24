import Foundation

// Sill Camera's rules (CameraFeedPolicy, docs/camera-plan.md §6.4), compiled alone as one module (module.txt): the
// formats and rates; what Sill for Mac says (the state, in a buffer through its feed) and reads (the demand), their
// encodings and caps; which client may feed Sill Camera; the placeholder's words; frames, ticks, formats and apps step by
// step; then 20,000 random lives (feeders starting, stopping and leaving, Sill and others, states said by anyone, frames of every
// kind, formats, rates, apps starting and stopping the stream, ticks) against the invariants: one feeder at most,
// always Sill; nothing said and no frame kept while nobody feeds; a picture goes out only while an app runs the
// stream, from the feeder, while it says that device's camera is live, of the size apps take, under a second old,
// and never after anything retired it; every placeholder's words are the state's, and only a device state names a
// device; the stream never starves while an app runs it; the demand is what runs. Since 2026-12-22 also what the apps see
// (`shows`), why the device's pictures are not shown though they come (`trouble`, `why`), and the words for both.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias P = CameraFeedPolicy

/// SplitMix64: the same lives on every run.
struct Rand: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.upperBound - r.lowerBound + 1)) }
    mutating func chance(_ p: Double) -> Bool { Double(next() % 1_000_000) / 1_000_000 < p }
}

func fourCC(_ v: UInt32) -> String {
    String(bytes: [UInt8(v >> 24 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)], encoding: .ascii) ?? "?"
}

let sill = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
let sill2 = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
let other = UUID(uuidString: "00000000-0000-0000-0000-00000000000C")!
let nv12 = P.pixelFormat
func state(_ s: P.Show) -> String { P.encode(s) }
/// What Sill Camera sees of Sill for Mac on macOS 27: CoreMediaIO's "unknown", and the code its process runs, asked by its
/// connection's audit token with Sill's read pass, Sill's. Without the pass that look is refused (`unreadSill`: EPERM, as
/// the Security framework returns it: 100001).
let team = "9B2KKVM937"
let sillPath = "/Applications/Sill.app/Contents/MacOS/Sill"
func sillSeen(_ pid: Int32 = 94956) -> P.Seen { P.Seen(signingID: "unknown", pid: pid, team: team, token: .connection, process: 0, path: sillPath, pass: .taken) }
func unreadSill(file: Int32? = 100001, _ pass: P.Pass? = P.Pass.none) -> P.Seen {
    P.Seen(signingID: "unknown", pid: 94956, team: team, token: .connection, process: 100001, path: sillPath, file: file, pass: pass)
}
func pid(_ client: UUID) -> Int32 { client == sill ? 94956 : client == sill2 ? 95000 : 666 }
let liveIPad = state(.device(name: "iPad", paused: false))

/// A policy driven step by step on a clock of its own.
struct Run {
    var p = P()
    var t: Double = 1000
    mutating func feed(_ client: UUID = sill) { _ = p.sinkStart(client: client, seen: sillSeen(pid(client))) }
    @discardableResult mutating func write(_ text: String, by client: UUID = sill) -> Bool { p.said(text, by: client) }
    @discardableResult mutating func frame(_ client: UUID = sill, w: Int = 1280, h: Int = 720, format: UInt32 = P.pixelFormat,
                                           more: Bool = false, after dt: Double = 0.001) -> P.FrameVerdict {
        t += dt
        return p.frame(from: client, width: w, height: h, pixelFormat: format, more: more, at: t)
    }
    mutating func tick(after dt: Double = P.tickInterval) -> P.Send? {
        t += dt
        return p.tick(at: t)
    }
    /// An app runs the stream, Sill feeds it and says the iPad's camera is live.
    static func live() -> Run {
        var r = Run()
        r.p.sourceStarted()
        r.feed()
        r.write(liveIPad)
        return r
    }
}
func line(_ s: P.Send?) -> String? { if case .placeholder(let p)? = s { return p.line }; return nil }

// MARK: - The constants and the formats

check(P.formats == [P.Format(width: 1280, height: 720), P.Format(width: 1920, height: 1080)],
      "the formats: 1280×720 first, then 1920×1080 (\(P.formats))")
check(fourCC(P.pixelFormat) == "420v", "NV12 in video range, as the Mac's decoder makes it (\(fourCC(P.pixelFormat)))")
check(P.fpsRange == 15...30 && P.defaultFps == 30, "15 to 30 frames a second, 30 by default")
check(P.frameLifetime == 1 && abs(P.tickInterval - 1.0 / 60) < 1e-12, "a frame stands a second; the timer runs at 60 Hz")
check(P.sinkQueueSize == 2, "the sink holds two frames")
check(P.stateCap == 4096 && P.nameCap == 40 && P.appsCap == 16 && P.appIDCap == 128, "the caps")
check(P.sillIdentifier == "me.saffer.sill.mac", "Sill for Mac's signing identifier")
let durations: [(Double, Int)] = [
    (1.0 / 30, 30), (1.0 / 15, 15), (1.0 / 24, 24), (1.0 / 25, 25), (1.0 / 29.97, 30), (1.0 / 29.6, 30),
    (1.0 / 60, 30), (1.0 / 120, 30), (1.0 / 10, 15), (1.0, 15), (0.0, 30), (-1.0, 30), (-1.0 / 30, 30),
    (Double.nan, 30), (Double.infinity, 30), (1e-300, 30), (Double.leastNonzeroMagnitude, 30),
]
for (d, want) in durations {
    check(P.fps(frameDuration: d) == want, "a frame duration of \(d) s: \(want) fps (\(P.fps(frameDuration: d)))")
}

// MARK: - What Sill for Mac says: the state

for s in [P.Show.off, .unavailable, .waiting, .device(name: "iPad", paused: false), .device(name: "Noah’s iPhone", paused: true)] {
    check(P.decode(P.encode(s)) == s, "the state round trips: \(s)")
}
check(P.encode(.device(name: "iPad", paused: true)) == #"{"name":"iPad","paused":true,"show":"device"}"#,
      "the state's JSON: \(P.encode(.device(name: "iPad", paused: true)))")
check(P.encode(.waiting) == #"{"show":"waiting"}"#, "a state without a device names nobody: \(P.encode(.waiting))")
check(P.decode(#"{"show":"device","name":"iPad"}"#) == .device(name: "iPad", paused: false), "paused left out: live")
// A pause's reason goes with it, and only with it; read as a plain word of at most 32 characters.
for why in ["background", "multitasking", "busy", "scanner", "thermal", "denied", "unavailable", "waiting"] {
    check(P.decode(P.encode(.device(name: "iPad", paused: true, why: why))) == .device(name: "iPad", paused: true, why: why), "a pause's reason round trips: \(why)")
}
check(P.encode(.device(name: "iPad", paused: true, why: "background")) == #"{"name":"iPad","paused":true,"show":"device","why":"background"}"#,
      "the state's JSON with its reason: \(P.encode(.device(name: "iPad", paused: true, why: "background")))")
check(P.encode(.device(name: "iPad", paused: false, why: "background")) == #"{"name":"iPad","paused":false,"show":"device"}"#, "a live camera has no reason to say")
check(P.decode(#"{"show":"device","name":"iPad","paused":false,"why":"busy"}"#) == .device(name: "iPad", paused: false), "nor one to hear")
check(P.decode(#"{"show":"device","name":"iPad","paused":true,"why":"a\nb\u00e9"}"#) == .device(name: "iPad", paused: true, why: "ab"), "a reason is plain ASCII")
check(P.word(String(repeating: "x", count: 99)).count == 32 && P.word("~ !") == "~ !" && P.word("\u{7F}\u{1F}a") == "a", "a word: at most 32 printable characters")
for bad in ["", "not json", "{}", #"{"show":"later"}"#, #"{"show":"device"}"#, #"{"show":"device","name":"  \n\t "}"#,
            #"{"show":3}"#, #"["off"]"#, #"{"show":"device","name":7}"#] {
    check(P.decode(bad) == nil, "not a state: \(bad.debugDescription)")
}
let pad = String(repeating: "a", count: 4096 - #"{"show":"waiting","x":""}"#.utf8.count)
let atCap = #"{"show":"waiting","x":"\#(pad)"}"#
check(atCap.utf8.count == 4096 && P.decode(atCap) == .waiting, "a state of 4,096 bytes reads (unknown fields skipped)")
check(P.decode(#"{"show":"waiting","x":"\#(pad)a"}"#) == nil, "a state of 4,097 bytes does not")
check(P.cleanName("iPad\nFake line") == "iPad Fake line", "a line break in a name is a space")
check(P.cleanName("  iPad \t  mini  ") == "iPad mini", "runs of spaces are one, the ends trimmed")
check(P.cleanName("\u{202E}evil\u{200B}") == "evil", "format characters (a right-to-left override, a zero width space) go: \(P.cleanName("\u{202E}evil\u{200B}").debugDescription)")
check(P.cleanName("a\u{0007}b\u{0000}c") == "a b c", "control characters are spaces")
let forty = String(repeating: "x", count: 40)
check(P.cleanName(forty) == forty && P.cleanName(forty + "y") == forty, "at most 40 characters")
check(P.cleanName(String(repeating: "x", count: 39) + " yy") == String(repeating: "x", count: 39), "cut at 40, trimmed again")
check(P.cleanName("Noah’s iPad 🎥") == "Noah’s iPad 🎥", "a name's own letters, apostrophes and emoji stay")
check(P.decode(P.encode(.device(name: "iPad\nSoftware Update", paused: false))) == .device(name: "iPad Software Update", paused: false),
      "a name is cleaned when written and when read")

// The state's buffer, through the feed: a size no picture has, the mark, the length, the text; read back only as written.
do {
    let size = P.wordsSize.width * P.wordsSize.height
    check(P.wordsSize == P.Format(width: 256, height: 32) && !P.formats.contains(P.wordsSize), "a words buffer is of no picture's size")
    check(size >= P.stateCap + 10, "it holds the longest state")
    for f in P.formats { check(!P.isWords(width: f.width, height: f.height, pixelFormat: nv12), "a picture of \(f.width)×\(f.height) is never read as words") }
    check(P.isWords(width: 256, height: 32, pixelFormat: nv12) && !P.isWords(width: 256, height: 32, pixelFormat: 0x3432_3066)
          && !P.isWords(width: 32, height: 256, pixelFormat: nv12) && !P.isWords(width: 256, height: 34, pixelFormat: nv12), "words: that size, in that format")
    let longest = String(repeating: "x", count: P.stateCap)
    for text in [state(.waiting), liveIPad, state(.device(name: "Noah’s iPhone 🎥", paused: true)), "x", longest] {
        let luma = P.wordsLuma(text) ?? []
        check(luma.count == size && P.text(luma: luma) == text, "words round trip: \(text.prefix(40))… (\(luma.count) bytes)")
    }
    check(P.wordsLuma("") == nil && P.wordsLuma(longest + "x") == nil, "nothing, and a text past the cap: no buffer")
    let good = P.wordsLuma(liveIPad)!
    var bad = good; bad[0] ^= 1
    check(P.text(luma: bad) == nil, "without the mark: not words")
    bad = good; bad[7] ^= 1
    check(P.text(luma: bad) == nil, "with half the mark: not words")
    bad = good; bad[8] = 0; bad[9] = 0
    check(P.text(luma: bad) == nil, "no length: not words")
    bad = good; bad[8] = 0x10; bad[9] = 0x01
    check(P.text(luma: bad) == nil, "a length of 4,097: not words")
    bad = good; bad[8] = 0xFF; bad[9] = 0xFF
    check(P.text(luma: bad) == nil, "a length past the buffer: not words")
    bad = good; bad[10] = 0xFF
    check(P.text(luma: bad) == nil, "bytes that are no text: not words")
    check(P.text(luma: Array(good.dropLast())) == nil && P.text(luma: good + [0]) == nil && P.text(luma: []) == nil, "a buffer cut short, too long or empty: not words")
    check(P.text(luma: [UInt8](repeating: 16, count: size)) == nil, "a black picture of that size says nothing")
}

// MARK: - What Sill for Mac reads: the demand

let demand = P.Demand(running: true, width: 1920, height: 1080, fps: 24, apps: [P.App(id: "com.apple.FaceTime", pid: 412)])
check(P.decodeDemand(P.encode(demand)) == demand, "the demand round trips")
check(P.encode(P.Demand(running: false, width: 1280, height: 720, fps: 30, apps: [])) == #"{"apps":[],"fps":30,"height":720,"running":false,"width":1280}"#,
      "the demand's JSON")
for (what, d) in [("640×480", P.Demand(running: true, width: 640, height: 480, fps: 30, apps: [])),
                  ("60 fps", P.Demand(running: true, width: 1280, height: 720, fps: 60, apps: [])),
                  ("14 fps", P.Demand(running: true, width: 1280, height: 720, fps: 14, apps: [])),
                  ("17 apps", P.Demand(running: true, width: 1280, height: 720, fps: 30, apps: Array(repeating: P.App(id: "a", pid: 1), count: 17)))] {
    check(P.decodeDemand(P.encode(d)) == nil, "not a demand Sill Camera writes: \(what)")
}
check(P.decodeDemand(P.encode(P.Demand(running: true, width: 1280, height: 720, fps: 15, apps: Array(repeating: P.App(id: "a", pid: 1), count: 16)))) != nil,
      "16 apps and 15 fps are a demand")
// What the apps see and why (2026-12-22): read as one of two words, and a plain word; anything else is nothing.
do {
    var d = P.Demand(running: true, width: 1280, height: 720, fps: 30, apps: [], v: 3, told: true, shows: "words", why: "status -12743")
    check(P.decodeDemand(P.encode(d)) == d, "what the app sees and why round trip: \(P.encode(d))")
    d.shows = "later"; d.why = "a\nb" + String(repeating: "x", count: 99)
    check(P.decodeDemand(P.encode(d))?.shows == nil && P.decodeDemand(P.encode(d))?.why?.count == 32 && P.decodeDemand(P.encode(d))?.why?.hasPrefix("abx") == true,
          "an unknown sight reads as none, a reason as a plain word")
    check([P.Trouble.size, .format, .notLive, .status(-12743)].map(\.word) == ["size", "format", "notLive", "status -12743"], "the reasons' words")
}
check(P.decodeDemand("nope") == nil && P.decodeDemand(String(repeating: " ", count: 4097)) == nil, "garbage, and past 4,096 bytes")
check(P.App(id: "com.apple.FaceTime\n x\u{00E9}", pid: 1).id == "com.apple.FaceTimex", "an app's identifier: printable ASCII only (\(P.App(id: "com.apple.FaceTime\n x\u{00E9}", pid: 1).id ?? "nil"))")
check(P.App(id: String(repeating: "a", count: 200), pid: 1).id?.count == 128 && P.App(id: nil, pid: 3).id == nil, "at most 128 characters; none stays none")

// MARK: - Who feeds Sill Camera

// Sill is known by the code that runs alone (2026-12-21: until then its program's file stood in for it, which another file
// can take the place of). CoreMediaIO's identifier is never proof: on macOS 27 it said "unknown" for Sill itself, and its
// fallback is the last part of the program's path, which any program can name.
check(P.readableFolder == "/Applications/" && P.demandVersion == 3, "the folder Sill Camera may read, and the demand's version")
check(P.requirement(team: team) == #"identifier "me.saffer.sill.mac" and anchor apple generic and certificate leaf[subject.OU] = "9B2KKVM937""#,
      "Sill's requirement: its identifier, Apple's anchor, this team (\(P.requirement(team: team) ?? "nil"))")
for bad in ["", "9B2KKVM93", "9B2KKVM9377", "9b2kkvm937", "9B2KKVM93\"", "9B2KKVM9 7", "ABCDEFGHI\u{0130}"] {
    check(P.requirement(team: bad) == nil, "not a team, so no requirement: \(bad.debugDescription)")
}
check(P.notSillStatuses == [-67062, -67061, -67057, -67056, -67055, -67054, -67050, -67045, -67030, -67010, -66998, -66997, -66996]
      && !P.notSillStatuses.contains(0) && !P.notSillStatuses.contains(100001) && !P.notSillStatuses.contains(-67065) && !P.notSillStatuses.contains(-67068),
      "the statuses that say the code is another's (unsigned, changed, another requirement, untrusted), not the ones that say it could not be looked at")
check(P.replacedStatuses == [-67049, -67034] && P.replacedStatuses.isDisjoint(with: P.notSillStatuses), "the statuses that say the code that runs is not the file at its path")
check(P.bundlePath(of: sillPath) == "/Applications/Sill.app" && P.bundlePath(of: "/Applications/Tools/Sill 2.app/Contents/MacOS/Sill") == "/Applications/Tools/Sill 2.app",
      "a program's app")
for (path, want) in [("/Applications/Sill.app/Contents/MacOS/Sill/x", nil), ("/Applications/Sill.app/Contents/MacOS/", nil), ("/usr/bin/sill", nil),
                     ("/Applications/Sill.app/Contents/Library/Helper.app/Contents/MacOS/Helper", "/Applications/Sill.app/Contents/Library/Helper.app")] as [(String, String?)] {
    check(P.bundlePath(of: path) == want, "the app of \(path): \(String(describing: P.bundlePath(of: path)))")
}
check(P.fileLookable(sillPath) && P.fileLookable("/Applications/Sill 2.app/Contents/MacOS/Sill"), "Sill in /Applications: its file may be read")
check(P.fileLookable("/tmp/x/Sill.app/Contents/MacOS/Sill", in: "/tmp/x/") && !P.fileLookable(sillPath, in: "/tmp/x/"), "the folder a check gives in its place")
for path in ["/Users/x/Downloads/Sill.app/Contents/MacOS/Sill", "/Applications/../tmp/x.app/Contents/MacOS/x", "/Applications/sill", "/tmp/x/me.saffer.sill.mac",
             "/applications/Sill.app/Contents/MacOS/Sill", "/Applications"] {
    check(!P.fileLookable(path), "not readable here: \(path)")
}
// What each look proves.
func seen(id: String? = "unknown", team t: String? = team, process: Int32? = 100001, path: String? = sillPath, file: Int32? = 0) -> P.Seen {
    P.Seen(signingID: id, pid: 77, team: t, process: process, path: path, file: file)
}
let looks: [(P.Seen, P.Look, String)] = [
    (seen(process: 0, path: sillPath, file: nil), .sill, "the code that runs meets Sill's requirement"),
    (seen(process: 0, path: nil, file: nil), .sill, "whatever its path"),
    (seen(), .unknown(.status(100001)), "the running code's look refused: its file Sill's all the same, and never taken for it"),
    (seen(process: nil), .unknown(.status(0)), "the running code not looked at (no audit token): never its file instead"),
    (seen(process: -67065), .unknown(.status(-67065)), "the process gone, or another program since it connected: not its file instead"),
    (seen(process: -67063), .unknown(.status(-67063)), "running code the system no longer vouches for"),
    (seen(process: -67050, file: -67050), .notSill, "the code that runs is another's, and so is its file"),
    (seen(process: -67050, file: nil), .notSill, "another's, its file not looked at"),
    (seen(process: -67062, file: -67062), .notSill, "unsigned"),
    (seen(process: -67049, file: -67050), .notSill, "it runs one program and another stands at its path, neither Sill's"),
    (seen(process: -67049, path: "/tmp/x", file: nil), .notSill, "the same outside /Applications"),
    (seen(process: -67049, file: 0), .changed, "it runs another program than the one at its path, which is Sill's: a stand-in, or Sill replaced while open"),
    (seen(process: -67034, file: 0), .changed, "the same, where only the code differs"),
    (seen(process: -67050, file: 0), .changed, "the same, by the requirement"),
    (seen(file: -67050), .notSill, "the running code's look refused, its program another's"),
    (seen(file: -67061), .notSill, "its program changed"),
    (seen(file: -66996), .notSill, "its program signed by an untrusted signer"),
    (seen(file: -67060), .unknown(.status(100001)), "its program could not be read either: the running code's status"),
    (seen(file: nil), .unknown(.status(100001)), "its program not checked: the running code's status"),
    (seen(process: nil, file: -67060), .unknown(.status(-67060)), "only its file's status to go by"),
    (seen(process: nil, file: nil), .unknown(.status(0)), "nothing checked"),
    (seen(path: nil), .unknown(.noPath), "its program could not be named (it quit)"),
    (seen(path: ""), .unknown(.noPath), "an empty path"),
    (seen(path: "/Users/x/Downloads/Sill.app/Contents/MacOS/Sill", file: nil), .unknown(.elsewhere), "Sill outside /Applications"),
    (seen(id: "me.saffer.sill.mac", path: "/tmp/x/me.saffer.sill.mac", file: nil), .unknown(.elsewhere),
     "a stranger whose program is named Sill's identifier (CoreMediaIO's fallback): never taken"),
    (seen(team: nil), .unknown(.noTeam), "this Sill Camera signed by no team: nothing to check against"),
    (seen(team: "bad team"), .unknown(.noTeam), "a team that is no team"),
    (seen(team: nil, process: 0), .unknown(.noTeam), "no team: even a running code's answer is not taken"),
]
for (s, want, what) in looks {
    check(P.look(s) == want, "\(what): \(P.look(s)), not \(want)")
}
// CoreMediaIO's identifier never decides.
for s in looks.map({ $0.0 }) {
    let answers = Set([nil, "", "unknown", "me.saffer.sill.mac", "com.example.camera", "Sill", "me.saffer.sill.mac.camera"].map { id -> String in
        var c = s; c.signingID = id; return "\(P.look(c))"
    })
    check(answers.count == 1, "the look whatever CoreMediaIO named it (\(answers))")
}
check(P.sinkVerdict(.sill, feeder: nil, client: sill) == .accept, "Sill, by the code that runs: fed")
check(P.sinkVerdict(.notSill, feeder: nil, client: other) == .refuse(.notSill), "another's code: refused")
check(P.sinkVerdict(.changed, feeder: nil, client: other) == .refuse(.changed), "another program than the Sill at its path: refused, saying so")
check(P.sinkVerdict(.unknown(.elsewhere), feeder: nil, client: other) == .refuse(.elsewhere), "outside /Applications: refused, saying so")
for u in [P.Unknown.noTeam, .noPath, .status(100001), .status(0)] {
    check(P.sinkVerdict(.unknown(u), feeder: nil, client: sill) == .refuse(.unchecked), "could not be told (\(u)): refused, never anyone")
}
check(P.sinkVerdict(.sill, feeder: sill, client: sill2) == .refuse(.busy), "a second Sill while one feeds: refused")
check(P.sinkVerdict(.notSill, feeder: sill, client: other) == .refuse(.notSill), "a stranger while Sill feeds: refused as a stranger")
check(P.sinkVerdict(.sill, feeder: sill, client: sill) == .accept, "the feeder again: fed")
check(P.Refusal.allCases.map(\.rawValue) == ["notSill", "changed", "elsewhere", "unchecked", "busy"], "the reasons as the demand says them")
do {
    var r = Run()
    let stranger = P.Seen(signingID: "me.saffer.sill.mac", pid: 666, team: team, token: .connection, process: -67050, path: "/Applications/Evil.app/Contents/MacOS/Evil", file: -67050)
    check(r.p.sinkStart(client: other, seen: stranger) == .refuse(.notSill) && r.p.feeder == nil && r.p.feederPid == nil,
          "a stranger named Sill's identifier: refused, feeds nothing")
    check(r.p.refused == P.Refused(pid: 666, reason: "notSill") && r.p.demand.refused == P.Refused(pid: 666, reason: "notSill") && r.p.demand.feeder == nil,
          "the refusal in the demand: its pid, its reason")
    r.feed()
    check(r.p.feeder == sill && r.p.feederPid == 94956 && r.p.refused == nil && r.p.demand.feeder == 94956 && r.p.demand.refused == nil,
          "Sill feeds it: its pid in the demand, the refusal gone")
    check(r.p.sinkStart(client: sill2, seen: sillSeen(95000)) == .refuse(.busy) && r.p.feeder == sill && r.p.feederPid == 94956
          && r.p.demand.refused == P.Refused(pid: 95000, reason: "busy"), "the first Sill keeps it; the second hears busy")
    r.p.sinkStop(client: sill2)
    check(r.p.feeder == sill, "another client's stop changes nothing")
    r.p.sinkStop(client: sill)
    check(r.p.feeder == nil && r.p.feederPid == nil && r.p.demand.feeder == nil, "its own stop ends the feed, and the demand says so")
    check(r.p.sinkStart(client: sill2, seen: sillSeen(95000)) == .accept && r.p.feeder == sill2 && r.p.demand.feeder == 95000, "then the second Sill feeds it")
    // The demand Sill for Mac reads: version 3, its fields, as JSON; an older reader skips them.
    var fresh = P()
    check(P.encode(fresh.demand) == #"{"apps":[],"fps":30,"height":720,"running":false,"v":3,"width":1280}"#, "the demand's JSON now: \(P.encode(fresh.demand))")
    _ = fresh.sinkStart(client: other, seen: stranger)
    check(P.encode(fresh.demand) == #"{"apps":[],"fps":30,"height":720,"refused":{"pid":666,"reason":"notSill"},"running":false,"v":3,"width":1280}"#,
          "with a refusal: \(P.encode(fresh.demand))")
    check(P.decodeDemand(P.encode(fresh.demand)) == fresh.demand, "it round trips")
    // Whether Sill's words have come through its feed (`told`), so Sill for Mac can say when none do.
    _ = fresh.sinkStart(client: sill, seen: sillSeen())
    check(fresh.demand.told == nil, "fed, nothing said yet")
    check(!fresh.said(liveIPad, by: other) && fresh.demand.told == nil, "another client's words: not taken, and not said to be")
    check(fresh.said(liveIPad, by: sill) && fresh.demand.told == true && P.decodeDemand(P.encode(fresh.demand)) == fresh.demand, "said: in the demand (\(P.encode(fresh.demand)))")
    fresh.sinkStop(client: sill)
    check(fresh.demand.told == nil, "the feed over: nothing said")
    struct Older: Codable { var running: Bool; var width: Int; var height: Int; var fps: Int; var apps: [P.App] }
    check((try? JSONDecoder().decode(Older.self, from: Data(P.encode(fresh.demand).utf8))) != nil, "an older Sill for Mac's reader skips the new fields")
    let long = P.Demand(running: false, width: 1280, height: 720, fps: 30, apps: [], feeder: nil, refused: P.Refused(pid: 1, reason: String(repeating: "x", count: 99)), v: 2)
    check(P.decodeDemand(P.encode(long))?.refused?.reason.count == 32, "a refusal's reason read at most 32 characters")
    // The log's line: what proved it, what CoreMediaIO named it; no program outside /Applications named.
    let fedLine = P.line(sillSeen(), verdict: .accept)
    check(fedLine == "Sill Camera: fed by Sill (pid 94956): the code that runs is Sill's, signed by team 9B2KKVM937, asked by its connection's audit token. CoreMediaIO named it \"unknown\".",
          "the fed line: \(fedLine)")
    var byPid = sillSeen(); byPid.token = .connected
    check(P.line(byPid, verdict: .accept).contains("asked by its pid since it connected"), "without the connection's token, said")
    // Whose the token is, and what is asked by it (2026-12-23): Noah's Mac, where CoreMediaIO passes Sill on with an empty one.
    for (pid, empty, want): (Int32?, Bool, P.Named) in [(94956, false, .client), (0, true, .empty), (nil, false, P.Named.none), (nil, true, P.Named.none),
                                                       (331, false, .another(331)), (0, false, .another(0)), (-1, false, .another(-1))] {
        check(P.named(pid: pid, empty: empty, client: 94956) == want, "a token of \(pid.map { "pid \($0)" } ?? "none")\(empty ? ", empty" : ""): \(P.named(pid: pid, empty: empty, client: 94956)), not \(want)")
    }
    check(P.named(pid: 0, empty: false, client: 0) == .another(0) && P.named(pid: -1, empty: false, client: -1) == .another(-1), "a client that can be no process has no token of its own")
    for (named, known, want): (P.Named, Bool, P.Token?) in [(.client, true, .connection), (.client, false, .connection), (.empty, true, .connected), (.empty, false, nil),
                                                             (P.Named.none, true, .connected), (P.Named.none, false, nil), (.another(331), true, nil), (.another(331), false, nil)] {
        check(P.token(named, lifeKnown: known) == want, "\(named), its life \(known ? "known" : "not known"): asked by \(String(describing: P.token(named, lifeKnown: known)))")
    }
    var ownToken = sillSeen(); ownToken.named = .client; ownToken.passedOn = false
    check(P.line(ownToken, verdict: .accept) == fedLine, "its own token: nothing more said")
    var passed = byPid; passed.named = .empty; passed.passedOn = true
    let passedLine = P.line(passed, verdict: .accept)
    check(passedLine == "Sill Camera: fed by Sill (pid 94956): the code that runs is Sill's, signed by team 9B2KKVM937, asked by its pid since it connected. CoreMediaIO named it \"unknown\". Its connection's audit token is empty, as CoreMediaIO passed it on; its life since it connected was asked.",
          "passed on, with an empty token: \(passedLine)")
    func unasked(_ named: P.Named, _ passedOn: Bool?) -> String {
        let s = P.Seen(signingID: "unknown", pid: 94956, team: team, named: named, passedOn: passedOn, path: sillPath)
        check(P.sinkVerdict(P.look(s), feeder: nil, client: other) == .refuse(.unchecked), "nobody asked: refused, unchecked")
        return P.line(s, verdict: .refuse(.unchecked))
    }
    check(unasked(.empty, false).hasSuffix("CoreMediaIO named it \"unknown\". Its connection's audit token is empty, though CoreMediaIO didn't pass it on; its life since it connected isn't known, so nobody was asked."),
          "an empty token and no life: \(unasked(.empty, false))")
    check(unasked(.empty, nil).contains("audit token is empty; its life since it connected isn't known"), "a macOS that does not say whether it passed it on: \(unasked(.empty, nil))")
    check(unasked(P.Named.none, nil).hasSuffix(" This macOS gives no audit token of its connection; its life since it connected isn't known, so nobody was asked."), "no token: \(unasked(P.Named.none, nil))")
    check(unasked(.another(331), true).hasSuffix(" Its connection's audit token names pid 331, not pid 94956, so nobody was asked."), "another's: \(unasked(.another(331), true))")
    check(P.line(P.Seen(signingID: nil, pid: 9, team: nil, named: .empty), verdict: .refuse(.unchecked)).hasSuffix("CoreMediaIO named it nothing."), "signed by no team it asks nobody: no word of tokens")
    var standIn = sillSeen(); standIn.process = -67049; standIn.file = 0
    let standInLine = P.line(standIn, verdict: P.sinkVerdict(P.look(standIn), feeder: nil, client: other))
    check(standInLine == "Sill Camera: refused a feed from pid 94956 (changed): its program, /Applications/Sill.app/Contents/MacOS/Sill, is Sill's, but the code that runs isn't that program (status -67049): Sill was replaced while it was open, or this isn't Sill. CoreMediaIO named it \"unknown\".",
          "a program with Sill in its place: \(standInLine)")
    let outside = P.Seen(signingID: "me.saffer.sill.mac\"\n", pid: 5, team: team, process: 100001, path: "/Users/ann/Downloads/x.app/Contents/MacOS/x")
    let outLine = P.line(outside, verdict: P.sinkVerdict(P.look(outside), feeder: nil, client: other))
    check(outLine.hasPrefix("Sill Camera: refused a feed from pid 5 (elsewhere): ") && !outLine.contains("ann") && outLine.contains("a program outside /Applications/")
          && outLine.hasSuffix("CoreMediaIO named it \"me.saffer.sill.mac\".") && !outLine.contains("\n"), "a program outside /Applications is not named; the identifier cleaned: \(outLine)")
    // The read pass (2026-12-21): what may be one, that it is never proof, and what the line says of it after a look
    // that could not tell.
    check(P.readableFolder == "/Applications/" && P.passClass == "com.apple.app-sandbox.read", "the pass: a read pass for /Applications/")
    check(P.passAcceptable("c2e1;00;00000000;0000;0000;000000000000001a;com.apple.app-sandbox.read;01;01000011;/applications"), "a token may be a pass")
    check(!P.passAcceptable(""), "nothing is no pass")
    check(P.passAcceptable(String(repeating: "a", count: P.passCap)) && !P.passAcceptable(String(repeating: "a", count: P.passCap + 1)), "a pass of at most \(P.passCap) bytes")
    check(!P.passAcceptable(String(repeating: "é", count: P.passCap / 2 + 1)), "the cap counts bytes")
    check(!P.passAcceptable("a\nb") && !P.passAcceptable("a\0b") && !P.passAcceptable("a\u{7F}b"), "no control character in a pass")
    for pass in [P.Pass.taken, P.Pass.none, .refused(1), .refused(0)] {
        var withPass = sillSeen(); withPass.pass = pass
        check(P.look(withPass) == P.look(sillSeen()), "a pass changes no look (\(pass)): it is never proof")
        for file in [nil, 0, 100001] as [Int32?] {
            let refused = unreadSill(file: file, pass)
            check(P.look(refused) == .unknown(.status(100001)) && P.sinkVerdict(P.look(refused), feeder: nil, client: other) == .refuse(.unchecked),
                  "running code that could not be read stays unchecked whatever the pass (\(pass)) and the file (\(String(describing: file)))")
        }
    }
    func unreadLine(_ pass: P.Pass?) -> String {
        let s = unreadSill(pass)
        return P.line(s, verdict: P.sinkVerdict(P.look(s), feeder: nil, client: other))
    }
    let unread = "Sill Camera: refused a feed from pid 94956 (unchecked): it couldn't be told whether this is Sill: its running code status 100001, its program /Applications/Sill.app/Contents/MacOS/Sill status 100001"
    check(unreadLine(nil) == unread + ". CoreMediaIO named it \"unknown\".", "the unread line with no word of a pass: \(unreadLine(nil))")
    check(unreadLine(P.Pass.none) == unread + " (no read pass had come from Sill). CoreMediaIO named it \"unknown\".", "the line says no pass came: \(unreadLine(P.Pass.none))")
    check(unreadLine(.taken) == unread + " (read with Sill's pass). CoreMediaIO named it \"unknown\".", "the line says the pass was taken")
    check(unreadLine(.refused(1)) == unread + " (macOS refused the read pass (errno 1)). CoreMediaIO named it \"unknown\".", "the line says macOS refused the pass")
    check(unreadLine(.refused(0)) == unread + " (this macOS takes no read pass). CoreMediaIO named it \"unknown\".", "the line says this macOS takes none")
    var fedWithout = sillSeen(); fedWithout.pass = nil
    check(P.line(fedWithout, verdict: .accept) == fedLine, "the fed line says nothing of the pass")
    let busyLine = P.line(sillSeen(95000), verdict: .refuse(.busy), feederPid: 94956)
    check(busyLine.contains("(busy)") && busyLine.contains("another Sill (pid 94956) feeds it"), "the busy line names the feeder's pid: \(busyLine)")
    check(P.line(P.Seen(signingID: nil, pid: 9, team: nil), verdict: .refuse(.unchecked)).contains("signed by no team") , "no team, said")
}

// MARK: - The words

do {
    var r = Run()
    // Nothing feeds it: Sill is not running, or its switch is off (Sill for Mac then never feeds it), one line for both.
    check(P.Copy.noSill == "Open Sill on this Mac and turn on Use iPhone and iPad cameras in its Settings.", "the no-feeder words: \(P.Copy.noSill)")
    check(r.p.placeholder == P.Placeholder(title: "Sill Camera", line: P.Copy.noSill, format: P.Format(width: 1280, height: 720)),
          "nothing feeds it: Open Sill on this Mac and turn on… (\(r.p.placeholder))")
    r.feed()
    check(r.p.placeholder.line == "Sill Camera isn’t available right now.", "fed, nothing said yet: not available, nobody named")
    let words: [(P.Show, String)] = [
        (.off, "Turn on Use iPhone and iPad cameras in Sill’s Settings on this Mac."),
        (.unavailable, "Sill Camera isn’t available right now."),
        (.waiting, "Turn on Share Camera in Sill on your iPhone or iPad."),
        (.device(name: "iPad", paused: false), "Waiting for iPad’s camera…"),
        (.device(name: "iPad", paused: true), "iPad’s camera is paused."),
        (.device(name: "iPad", paused: true, why: "waiting"), "Waiting for iPad’s camera…"),
        (.device(name: "iPad", paused: true, why: "background"), "iPad’s camera is paused.\nOpen Sill there and keep it in front."),
        (.device(name: "iPad", paused: true, why: "multitasking"), "iPad’s camera is paused.\nGive Sill the whole screen there."),
        (.device(name: "iPad", paused: true, why: "busy"), "iPad’s camera is paused.\nAnother app there is using it."),
        (.device(name: "iPad", paused: true, why: "thermal"), "iPad’s camera is paused while it cools down."),
        (.device(name: "iPad", paused: true, why: "denied"), "Sill isn’t allowed to use the camera on iPad.\nAllow it in Settings there."),
        (.device(name: "iPad", paused: true, why: "unavailable"), "iPad has no camera Sill can use."),
        (.device(name: "iPad", paused: true, why: "scanner"), "iPad’s camera is paused."),
        (.device(name: "iPad", paused: true, why: "later"), "iPad’s camera is paused."),
    ]
    for (s, want) in words {
        check(r.write(state(s)), "Sill's state taken: \(s)")
        check(r.p.placeholder.line == want && r.p.placeholder.title == "Sill Camera", "\(s): \(want) (\(r.p.placeholder.line))")
    }
    r.p.formatChosen(1)
    check(r.p.placeholder.format == P.Format(width: 1920, height: 1080), "the placeholder at the size apps take")
    r.p.sinkStop(client: sill)
    check(r.p.placeholder.line == P.Copy.noSill && r.p.show == nil, "Sill gone: what it said goes too")
    check(!r.write(liveIPad) && r.p.show == nil, "and nothing it says after that is taken")
    r.feed(sill2)
    check(r.p.placeholder.line == "Sill Camera isn’t available right now.", "the next Sill starts from nothing, naming nobody (\(r.p.placeholder.line))")
}

// MARK: - The state

do {
    var r = Run()
    check(!r.write(liveIPad) && r.p.show == nil, "a state said while nothing feeds is not taken")
    r.feed()
    check(!r.write(liveIPad, by: other) && !r.write(liveIPad, by: sill2) && r.p.show == nil, "a state from anyone but the feeder is not taken")
    check(!r.write("garbage") && r.p.show == nil, "a state that does not read is not taken")
    check(r.write(liveIPad) && r.p.show == .device(name: "iPad", paused: false), "Sill's state taken")
    check(!r.write("{}") && r.p.show == .device(name: "iPad", paused: false), "a bad one changes nothing")
    r.p.sourceStarted()
    check(r.frame() == .send && !r.write(state(.device(name: "Call me", paused: true)), by: other), "a live picture, and another program's words")
    check(r.p.show == .device(name: "iPad", paused: false) && r.p.frameAt != nil && r.tick(after: 0.05) == .frame, "the picture goes on, and nobody else's words show")
}
for (s, keeps) in [(P.Show.unavailable, false), (.off, false), (.waiting, false), (.device(name: "iPad", paused: true), false),
                   (.device(name: "iPhone", paused: false), false), (.device(name: "iPad", paused: false), true)] {
    var r = Run.live()
    check(r.frame() == .send, "a live frame goes")
    r.write(state(s))
    check((r.p.frameAt != nil) == keeps, "the newest frame \(keeps ? "kept" : "retired") at \(s)")
    let out = r.tick(after: 0.05)
    if keeps {
        check(out == .frame, "the same device's live camera: its frame again (\(String(describing: out)))")
    } else {
        check(line(out) != nil, "\(s): the placeholder at once, never the last picture (\(String(describing: out)))")
    }
}

// MARK: - Frames

do {
    var r = Run()
    r.p.sourceStarted()
    check(r.frame() == .notFeeder, "nothing feeds: refused")
    r.feed()
    check(r.frame() == .notLive, "nothing said yet: refused")
    for s in [P.Show.off, .unavailable, .waiting, .device(name: "iPad", paused: true)] {
        r.write(state(s))
        check(r.frame() == .notLive, "\(s): refused")
    }
    r.write(liveIPad)
    check(r.frame(other) == .notFeeder, "another client's frame: refused")
    check(r.frame(format: 0x3432_3066) == .wrongFormat, "full range NV12 ('420f'): refused")
    check(r.frame(format: 0x4247_5241) == .wrongFormat, "BGRA: refused")
    check(r.frame(w: 1920, h: 1080) == .wrongSize && r.frame(w: 1280, h: 960) == .wrongSize && r.frame(w: 720, h: 1280) == .wrongSize, "another size: refused")
    check(r.p.frameAt == nil, "nothing refused is kept")
    check(r.frame(more: true) == .kept && !r.p.frameSent, "more behind it: kept, not sent")
    check(r.frame() == .send && r.p.frameSent, "the last of them: sent at once")
    r.p.formatChosen(1)
    check(r.frame(w: 1920, h: 1080) == .send, "after the app chose 1920×1080, its frames")
    check(r.frame() == .wrongSize, "and 1280×720 no longer")
}
do {
    var r = Run()
    r.feed()
    r.write(liveIPad)
    check(r.frame() == .kept && r.tick() == nil, "no app runs the stream: kept, nothing goes out")
    r.p.sourceStarted()
    check(r.tick() == .frame, "an app starts it: the kept frame at once")
    check(r.tick() == nil, "then nothing until a frame duration passed")
}

// MARK: - The timer

do {
    var r = Run()
    check(r.tick() == nil, "no app runs it: nothing")
    r.p.sourceStarted()
    let first = r.tick()
    check(line(first) == P.Copy.noSill, "an app runs it, nothing feeds: the placeholder at once (\(String(describing: first)))")
    check(r.tick(after: 0.01) == nil, "the same placeholder within a frame duration: nothing")
    check(line(r.tick(after: 0.03)) == P.Copy.noSill, "a frame duration on: again")
    r.feed()
    check(line(r.tick(after: 0.001)) == "Sill Camera isn’t available right now.", "new words: at once")
    r.write(liveIPad)
    check(line(r.tick(after: 0.001)) == "Waiting for iPad’s camera…", "the device said: at once")
    check(r.frame(after: 0.002) == .send, "its first frame goes as it comes")
    check(r.tick(after: 0.0166) == nil, "within a frame duration of it: nothing")
    check(r.tick(after: 0.0167) == .frame, "a frame duration after it: the same frame again")
    var repeats = 0
    var gaps: [Double] = []
    var last = r.t
    for _ in 0..<57 {
        if r.tick() == .frame { repeats += 1; gaps.append(r.t - last); last = r.t }
    }
    check(repeats == 28 && gaps.allSatisfy { abs($0 - 2 * P.tickInterval) < 1e-9 }, "a stalled device's frame at 30 fps for under a second: \(repeats) repeats, every two ticks")
    let after = r.tick(after: 0.06)
    check(line(after) == "Waiting for iPad’s camera…", "past a second without a frame: the placeholder (\(String(describing: after)))")
    r.p.formatChosen(1)
    if case .placeholder(let p)? = r.tick(after: 0.001) {
        check(p.format == P.Format(width: 1920, height: 1080), "a new size: the placeholder at once at it")
    } else {
        check(false, "a new size: the placeholder at once")
    }
}
do {
    var r = Run.live()
    r.p.frameDurationChosen(seconds: 1.0 / 15)
    check(r.p.fps == 15, "15 fps chosen")
    _ = r.frame()
    check(r.tick(after: 1.0 / 30) == nil && r.tick(after: 1.0 / 30) == .frame, "at 15 fps the frame again only after 1/15 s")
    var s = Run.live()
    _ = s.frame()
    check(s.tick(after: 1.0 / 30 - P.tickInterval / 2 + 1e-9) == .frame, "half a tick of slack: due at 1/30 − 1/120 s")
    var u = Run.live()
    _ = u.frame()
    check(u.tick(after: 1.0 / 30 - P.tickInterval / 2 - 0.001) == nil, "but not before")
    var v = Run.live()
    _ = v.frame()
    check(v.tick(after: 0.5) == .frame && v.tick(after: 0.49) == .frame, "under a second old: the frame")
    check(line(v.tick(after: 0.02)) != nil, "a second old: the placeholder")
    var w = Run.live()
    _ = w.frame()
    check(line(w.tick(after: 1.5)) != nil, "a second and a half old: the placeholder")
}

// MARK: - Apps and the demand

do {
    var r = Run()
    let faceTime = P.App(id: "com.apple.FaceTime", pid: 412), booth = P.App(id: "com.apple.PhotoBooth", pid: 518)
    check(r.p.demand == P.Demand(running: false, width: 1280, height: 720, fps: 30, apps: [], v: 3), "nothing runs: the demand says so")
    check(r.p.appsNow([faceTime]) && r.p.demand.apps.isEmpty, "apps while nothing runs are not in the demand")
    r.p.sourceStarted()
    check(r.p.demand.running && r.p.demand.apps == [faceTime], "an app runs it: in the demand")
    check(!r.p.appsNow([faceTime]) && r.p.appsNow([faceTime, booth]), "appsNow says when they changed")
    r.p.formatChosen(1)
    r.p.frameDurationChosen(seconds: 1.0 / 24)
    check(r.p.demand == P.Demand(running: true, width: 1920, height: 1080, fps: 24, apps: [faceTime, booth], v: 3), "its size and rate")
    r.p.clientLeft(other, pid: 412)
    check(r.p.demand.apps == [booth], "an app that left is not")
    r.p.sourceStopped()
    r.p.sourceStarted()
    check(r.p.demand.apps.isEmpty, "a stopped stream forgets its apps")
    check(r.p.appsNow(Array(repeating: faceTime, count: 20)) && r.p.apps.count == 16, "at most 16 apps")
    check(!r.p.formatChosen(2) && !r.p.formatChosen(-1) && r.p.formatIndex == 1, "a format Sill Camera does not offer: refused")
    var s = Run.live()
    _ = s.frame()
    check(s.p.formatChosen(0) && s.p.frameAt != nil, "the same format again keeps the frame")
    s.p.clientLeft(sill, pid: 99)
    check(s.p.feeder == nil && s.p.frameAt == nil && line(s.tick(after: 0.05)) == P.Copy.noSill, "the feeder left: its frame never again")
}

// MARK: - What the apps see, and why not (2026-12-22, docs/camera-plan.md §24)

do {
    // The first real try, step by step: words first, then the device's pictures, each refused by CoreMedia.
    var r = Run.live()
    check(r.p.demand.shows == nil && r.p.demand.why == nil, "nothing out yet: nothing said of it")
    check(line(r.tick()) == "Waiting for iPad’s camera…" && r.p.wordsSent() && !r.p.wordsSent() && r.p.demand.shows == "words", "the words go out first, said once")
    check(r.frame() == .send && r.p.unsendable(-12743) && r.p.demand.why == "status -12743" && r.p.frameAt == nil, "a picture CoreMedia refuses: said, and retired")
    check(line(r.tick(after: 0.001)) == "Sill Camera can’t show iPad’s picture.\nQuit Sill on this Mac and open it again.", "the words say so at once")
    check(r.frame() == .send && !r.p.unsendable(-12743) && r.p.unsendable(-12780), "the same again is no news; another status is")
    check(line(r.tick()) != nil && r.p.demand.shows == "words", "the app still sees words")
    check(r.frame() == .send && r.p.pictureSent() && r.p.demand.shows == "picture" && r.p.demand.why == nil && !r.p.pictureSent(), "a picture that goes: said once, the trouble over")
    r.p.sourceStopped()
    check(r.p.demand.shows == nil && r.p.demand.why == nil, "no app: nothing said")
}
do {
    // Pictures of the wrong size, a few and many: one that crossed a change on its way is no trouble.
    var r = Run.live()
    for _ in 0..<14 { _ = r.frame(w: 640, h: 360) }
    check(r.p.trouble == nil && line(r.tick()) == "Waiting for iPad’s camera…", "fourteen of the wrong size: nothing said")
    _ = r.frame(w: 640, h: 360)
    check(r.p.demand.why == "size" && line(r.tick(after: 0.05))?.hasPrefix("Sill Camera can’t show") == true, "the fifteenth in a row: said")
    r.write(liveIPad)
    check(r.p.trouble == .size, "the same state said again changes nothing")
    r.write(state(.device(name: "iPhone", paused: false)))
    check(r.p.trouble == nil && line(r.tick(after: 0.05)) == "Waiting for iPhone’s camera…", "another device: afresh")
    for _ in 0..<20 { _ = r.frame(format: 0x3432_3066) }
    check(r.p.demand.why == "format", "the wrong format: said")
    check(r.frame() == .send && r.p.trouble == .format && r.p.pictureSent() && r.p.trouble == nil, "over once one is shown")
    var s = Run.live()
    for _ in 0..<14 { _ = s.frame(w: 640, h: 360) }
    _ = s.frame()
    for _ in 0..<14 { _ = s.frame(w: 640, h: 360) }
    check(s.p.trouble == nil, "not in a row: no trouble")
    var u = Run()
    u.p.sourceStarted(); u.feed()
    for _ in 0..<15 { _ = u.frame() }
    check(u.p.demand.why == "notLive" && line(u.tick()) == "Sill Camera isn’t available right now.", "pictures without Sill's word: in the demand, the words the state's own")
}
do {
    // A camera said to be live that sends nothing: after five seconds the words say what to do.
    var r = Run.live()
    check(P.quietAfter == 5 && P.troubleAfter == 15 && P.askWait == 2, "five seconds, fifteen pictures, two seconds")
    _ = r.tick()
    check(line(r.tick(after: 4.9)) == "Waiting for iPad’s camera…", "under five seconds: waiting")
    check(line(r.tick(after: 0.11)) == "No picture is coming from iPad.\nTurn Share Camera off and on there.", "five: what to do")
    _ = r.frame()
    check(line(r.tick(after: 1.1)) == "Waiting for iPad’s camera…", "one came: the wait starts again")
    check(line(r.tick(after: 5)) == "No picture is coming from iPad.\nTurn Share Camera off and on there.", "and runs out again")
    r.write(state(.device(name: "iPad", paused: true, why: "background")))
    check(line(r.tick(after: 9)) == "iPad’s camera is paused.\nOpen Sill there and keep it in front.", "a pause says its own")
    r.write(liveIPad)
    check(line(r.tick(after: 0.05)) == "Waiting for iPad’s camera…", "live again: the wait from now")
    r.p.sourceStopped()
    r.t += 60
    r.p.sourceStarted()
    check(line(r.tick()) == "Waiting for iPad’s camera…", "the next app's wait is its own")
    // How often the feeder is asked while it has nothing: 200 times a second for an app, 4 for nobody.
    check(r.p.pollWait == 0.005, "an app runs it: 5 ms")
    r.p.sourceStopped()
    check(r.p.pollWait == 0.25, "nobody does: a quarter of a second")
}

// MARK: - Apps that start and stop the stream

do {
    var r = Run()
    r.p.sourceStarted()
    r.p.sourceStarted()
    r.p.sourceStopped()
    check(r.p.running, "two apps started it, one stopped: it runs")
    r.p.sourceStopped()
    check(!r.p.running && r.tick() == nil, "the last stop ends the run")
    r.p.sourceStopped()
    r.p.sourceStarted()
    check(r.p.running && r.p.starts == 1, "a stop too many changes nothing: the next start runs it")
}

// MARK: - 20,000 random lives

var lives = 0, framesSent = 0, placeholdersSent = 0, deviceWords = 0, retiredSeen = 0, steadyJudged = 0
var picturesShown = 0, unsendableSeen = 0, quietSeen = 0
var rng = Rand(state: 0x5111_CA)
let names = ["iPad", "Noah’s iPhone", "iPad\nSoftware Update", "  "]
outer: for life in 0..<20_000 {
    var p = P()
    var t: Double = 0
    // The check's own record of what happened, to judge the policy's answers by; `seq` orders events at one time.
    var seq = 0
    var feeding: UUID?
    var said: P.Show?
    var fmt = 0
    var lastFrame: (at: Double, seq: Int, format: Int)?
    var retiredSeq = -1
    var running = false
    var starts = 0
    var nilTicks = 0
    // What is wrong with the pictures, by the check's own count, since when words stood in for a live camera, what went out.
    var trouble: P.Trouble?, bad = 0, waiting: Double?, shown: P.Shows?
    func afresh() { trouble = nil; bad = 0; waiting = nil }
    /// A picture goes out, as the engine does it: mostly it goes; now and then no sample can be made of it.
    func goOut(_ p: inout P) -> Bool {
        if rng.chance(0.9) {
            let news = p.pictureSent()
            if news != (shown != .picture || trouble != nil) { check(false, "life \(life): a picture went, and the demand's change was not said right"); return false }
            shown = .picture; trouble = nil; picturesShown += 1
        } else {
            let news = p.unsendable(-12743)
            if news != (trouble != .status(-12743)) { check(false, "life \(life): a picture could not go, and the demand's change was not said right"); return false }
            trouble = .status(-12743); lastFrame = nil; retiredSeq = seq; unsendableSeen += 1
        }
        return true
    }
    let steady = rng.chance(0.3)
    // One life in five: no picture ever comes from the feeder, and time goes by faster, so the words for a camera that sends
    // nothing have their turn.
    let mute = rng.chance(0.2)
    func isLive(_ s: P.Show?) -> Bool { if case .device(_, false, _)? = s { return true }; return false }
    for _ in 0..<rng.int(20...160) {
        seq += 1
        switch rng.int(0...99) {
        case 0..<8:
            let client = [sill, sill2, other][rng.int(0...2)]
            // What Sill Camera saw, and the reason the check's own table gives it (never by calling `look`): Sill by the
            // code that runs, Sill unprovable (no team, gone, outside /Applications, a refused read), or a stranger by any
            // name and with any file at its path, Sill's too, CoreMediaIO's identifier random every time.
            let ids: [String?] = [nil, "", "unknown", P.sillIdentifier, "com.example.camera", "Sill"]
            let id = ids[rng.int(0...ids.count - 1)]
            let sillCases: [(P.Seen, P.Refusal?)] = [
                (P.Seen(signingID: id, pid: pid(client), team: team, process: 0, path: sillPath), nil),
                (P.Seen(signingID: id, pid: pid(client), team: team, token: .connected, process: 0, path: sillPath, file: 0), nil),
                (P.Seen(signingID: id, pid: pid(client), team: nil, process: nil, path: sillPath), .unchecked),
                (P.Seen(signingID: id, pid: pid(client), team: team, process: 100001, path: nil), .unchecked),
                (P.Seen(signingID: id, pid: pid(client), team: team, process: 100001, path: "/Users/x/Sill.app/Contents/MacOS/Sill"), .elsewhere),
                (P.Seen(signingID: id, pid: pid(client), team: team, process: 100001, path: sillPath, file: 0), .unchecked),
            ]
            let strangerCases: [(P.Seen, P.Refusal?)] = [
                (P.Seen(signingID: id, pid: 666, team: team, process: -67050, path: "/Applications/Evil.app/Contents/MacOS/Evil"), .notSill),
                (P.Seen(signingID: id, pid: 666, team: team, process: 100001, path: "/Applications/Evil.app/Contents/MacOS/Evil", file: -67050), .notSill),
                (P.Seen(signingID: id, pid: 666, team: team, process: 100001, path: "/tmp/x/me.saffer.sill.mac"), .elsewhere),
                (P.Seen(signingID: id, pid: 666, team: team, process: 100001, path: sillPath, file: -67061), .notSill),
                (P.Seen(signingID: id, pid: 666, team: team, process: -67049, path: sillPath, file: 0), .changed),
                (P.Seen(signingID: id, pid: 666, team: team, process: -67065, path: sillPath, file: 0), .unchecked),
            ]
            let (s, reason) = client == other ? strangerCases[rng.int(0...strangerCases.count - 1)] : sillCases[rng.int(0...sillCases.count - 1)]
            let v = p.sinkStart(client: client, seen: s)
            let want: P.SinkVerdict = reason.map { .refuse($0) } ?? ((feeding != nil && feeding != client) ? .refuse(.busy) : .accept)
            if v != want { check(false, "life \(life): a feed from \(s) was \(v), the rule \(want)"); break outer }
            if v == .accept { feeding = client }
            else if case .refuse(let r) = v, p.refused != P.Refused(pid: s.pid, reason: r.rawValue) {
                check(false, "life \(life): refused, but the demand's refusal is \(String(describing: p.refused))"); break outer
            }
        case 8..<12:
            let client = [sill, sill2, other][rng.int(0...2)]
            if rng.chance(0.5) { p.sinkStop(client: client) } else { p.clientLeft(client, pid: Int32(rng.int(1...4))) }
            if client == feeding { feeding = nil; said = nil; lastFrame = nil; retiredSeq = seq; afresh() }
        case 12..<24:
            let s: P.Show = rng.chance(0.6) ? .device(name: names[rng.chance(0.9) ? rng.int(0...2) : 3], paused: rng.chance(0.2))
                : [P.Show.off, .unavailable, .waiting][rng.int(0...2)]
            let text = rng.chance(0.1) ? "{\"show\":\"device\"}" : P.encode(s)
            // Through the feed, so by the client whose buffer it came in: mostly the feeder, sometimes anyone.
            let by = rng.chance(0.85) ? feeding ?? sill : [sill, sill2, other][rng.int(0...2)]
            let taken = p.said(text, by: by)
            let reads = P.decode(text)
            if taken != (feeding != nil && by == feeding && reads != nil) { check(false, "life \(life): a state taken \(taken) while feeding \(feeding != nil)"); break outer }
            if taken, let n = reads {
                var keeps = false
                if case .device(let a, false, _) = n, case .device(let b, false, _)? = said { keeps = a == b }
                if !keeps { lastFrame = nil; retiredSeq = seq; retiredSeen += 1; afresh() }
                said = n
            }
        case 24..<56:
            if mute { continue }
            t += rng.chance(0.5) ? 0.0 : Double(rng.int(1...40)) / 1000
            let client = [sill, sill, sill2, other][rng.int(0...3)]
            let size = rng.chance(0.85) ? P.formats[fmt] : P.formats[1 - fmt]
            let pixels: UInt32 = rng.chance(0.95) ? P.pixelFormat : 0x3432_3066
            let more = rng.chance(0.15)
            let v = p.frame(from: client, width: size.width, height: size.height, pixelFormat: pixels, more: more, at: t)
            let want: P.FrameVerdict = client != feeding ? .notFeeder : !isLive(said) ? .notLive : pixels != P.pixelFormat ? .wrongFormat
                : size != P.formats[fmt] ? .wrongSize : (running && !more) ? .send : .kept
            if v != want { check(false, "life \(life): a frame was \(v), the rule \(want)"); break outer }
            if v == .send || v == .kept { lastFrame = (t, seq, fmt); bad = 0; waiting = nil }
            switch v {
            case .notLive: bad += 1; if bad >= P.troubleAfter { trouble = .notLive }
            case .wrongFormat: bad += 1; if bad >= P.troubleAfter { trouble = .format }
            case .wrongSize: bad += 1; if bad >= P.troubleAfter { trouble = .size }
            case .send, .kept, .notFeeder: break
            }
            if v == .send { framesSent += 1; nilTicks = 0; if !goOut(&p) { break outer } }
        case 56..<60:
            let i = rng.int(-1...2)
            let ok = p.formatChosen(i)
            if ok != (0...1).contains(i) { check(false, "life \(life): format \(i) taken \(ok)"); break outer }
            if ok, i != fmt { fmt = i; lastFrame = nil; retiredSeq = seq }
        case 60..<62:
            p.frameDurationChosen(seconds: [1.0 / 30, 1.0 / 15, 1.0 / 24, 0, 1.0 / 60][rng.int(0...4)])
        case 62..<66:
            if rng.chance(0.55) { p.sourceStarted(); starts += 1 } else { p.sourceStopped(); starts = max(0, starts - 1) }
            running = starts > 0
            if !running { afresh(); shown = nil }
            nilTicks = 0
        case 66..<68:
            _ = p.appsNow((0..<rng.int(0...3)).map { P.App(id: "app\($0)", pid: Int32($0 + 1)) })
        default:
            t += steady ? P.tickInterval : mute ? Double(rng.int(1...4)) / 2 : [0.001, 0.01, P.tickInterval, 0.05, 0.3, 1.2][rng.int(0...5)]
            let out = p.tick(at: t)
            if !running, out != nil { check(false, "life \(life): something went out while no app runs the stream"); break outer }
            let fresh = lastFrame.map { $0.seq > retiredSeq && $0.format == fmt && t - $0.at < P.frameLifetime } ?? false
            // An app looks at a live camera that has nothing to show: the wait runs from here.
            if running, !fresh, isLive(said), trouble == nil, waiting == nil { waiting = t }
            switch out {
            case .frame?:
                framesSent += 1
                if !(fresh && feeding != nil && isLive(said)) {
                    check(false, "life \(life): a picture went out that may not (\(String(describing: lastFrame)), retired at \(retiredSeq), feeding \(feeding != nil), said \(String(describing: said)))")
                    break outer
                }
                nilTicks = 0
                if !goOut(&p) { break outer }
            case .placeholder(let ph)?:
                placeholdersSent += 1
                if fresh, feeding != nil, isLive(said) { check(false, "life \(life): the placeholder over a live frame"); break outer }
                let want: String
                switch (feeding, said) {
                case (nil, _): want = P.Copy.noSill
                case (_, nil), (_, .unavailable?): want = P.Copy.unavailable
                case (_, .off?): want = P.Copy.off
                case (_, .waiting?): want = P.Copy.waiting
                case (_, .device(let n, true, let why)?): want = P.Copy.paused(n, why)
                case (_, .device(let n, false, _)?):
                    // Words in place of a live camera: what is wrong with its pictures, else how long none has come.
                    let isQuiet = waiting.map { t - $0 >= P.quietAfter } ?? false
                    if isQuiet, trouble == nil { quietSeen += 1 }
                    want = trouble != nil ? P.Copy.cannotShow(n) : isQuiet ? P.Copy.quiet(n) : P.Copy.starting(n)
                }
                if ph.line != want || ph.title != P.Copy.title || ph.format != P.formats[fmt] {
                    check(false, "life \(life): the placeholder said \(ph), the rule \(want)"); break outer
                }
                // The names in it, but for the sentences that say "iPhone or iPad" of any device; "iPad" is a part of the longer one.
                let plain = [P.Copy.noSill, P.Copy.off, P.Copy.unavailable, P.Copy.waiting].contains(ph.line)
                let named = plain ? [] : names.map(P.cleanName).filter { !$0.isEmpty && ph.line.contains($0) && !($0 == "iPad" && ph.line.contains("iPad Software Update")) }
                if !named.isEmpty {
                    deviceWords += 1
                    guard case .device(let n, _, _)? = said, named.contains(P.cleanName(n)) else {
                        check(false, "life \(life): a placeholder names \(named) while the state is \(String(describing: said))"); break outer
                    }
                }
                nilTicks = 0
                if p.wordsSent() != (shown != .words) { check(false, "life \(life): the words went, and the demand's change was not said right"); break outer }
                shown = .words
            case nil:
                if steady, running {
                    nilTicks += 1
                    steadyJudged += 1
                    // At 15 fps a frame duration is four ticks: never more than four ticks running without anything.
                    if nilTicks > 4 { check(false, "life \(life): \(nilTicks) ticks without anything while an app runs the stream"); break outer }
                }
            }
        }
        if p.feeder == nil, p.show != nil || p.frameAt != nil { check(false, "life \(life): nothing feeds, yet something is said or kept"); break outer }
        if p.feeder != feeding || p.show != said || p.formatIndex != fmt {
            check(false, "life \(life): feeder \(String(describing: p.feeder)), state \(String(describing: p.show)), format \(p.formatIndex); the rule \(String(describing: feeding)), \(String(describing: said)), \(fmt)")
            break outer
        }
        if p.demand.shows != (running ? shown?.rawValue : nil) || p.demand.why != (running ? trouble?.word : nil) || p.trouble != trouble {
            check(false, "life \(life): the demand says \(String(describing: p.demand.shows)), \(String(describing: p.demand.why)); the rule \(String(describing: shown)), \(String(describing: trouble))"); break outer
        }
        if p.pollWait != (running ? 0.005 : 0.25) { check(false, "life \(life): the next ask in \(p.pollWait) s while running \(running)"); break outer }
        if p.demand.running != running || (!running && !p.demand.apps.isEmpty) { check(false, "life \(life): the demand \(p.demand) while running \(running)"); break outer }
        if p.demand.feeder != feeding.map(pid) || p.demand.v != 3 || p.demand.told != (said == nil ? nil : true) || (feeding != nil && p.feederPid != pid(feeding!)) {
            check(false, "life \(life): the demand's feeder \(String(describing: p.demand.feeder)), the rule \(String(describing: feeding.map(pid)))"); break outer
        }
    }
    lives += 1
}
check(lives == 20_000, "every life ran to its end (\(lives))")
// Floors of the reach (the seed is fixed: 19,308 pictures and 29,861 device words since 36221617 made four of a
// Sill's six cases a refusal, so fewer lives feed; 2026-12-15).
check(picturesShown > 8_000 && unsendableSeen > 800 && quietSeen > 300, "and what the apps see: \(picturesShown) pictures shown, \(unsendableSeen) that could not go, \(quietSeen) words for a camera that sends nothing")
check(framesSent > 12_000 && placeholdersSent > 100_000 && deviceWords > 25_000 && retiredSeen > 50_000 && steadyJudged > 30_000,
      "the lives reached every part: \(framesSent) pictures out, \(placeholdersSent) placeholders, \(deviceWords) naming a device, \(retiredSeen) frames retired by a state, \(steadyJudged) steady ticks judged")
print("lives: \(framesSent) pictures out, \(placeholdersSent) placeholders, \(deviceWords) naming a device, \(retiredSeen) states retiring a frame, \(steadyJudged) steady ticks judged")
print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
