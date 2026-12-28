import Foundation

// Sill Microphone's feed on the Mac (docs/microphone-plan.md §16): what it does when its sound engine says that its
// configuration changed, which every new engine says once about its own move from the Mac's output to the feed
// (MicrophoneFeedPolicy), and the log's one line on whether the app that records hears the device (MicrophoneWatch).
// Until 2026-12-22 that word made Sill say "not ready, ready", and the device record anew, five times a second.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias F = MicrophoneFeedPolicy
typealias W = MicrophoneWatch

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

// MARK: - Each answer

do {
    var f = F()
    check(f.changed(engineRuns: true, feedThere: true, at: 0) == .keep, "the engine's own move, and it runs: nothing")
    check(f.changed(engineRuns: false, feedThere: true, at: 0.1) == .restart, "it stopped itself: started again where it is")
    check(f.changed(engineRuns: true, feedThere: false, at: 0.2) == .gone && f.changed(engineRuns: false, feedThere: false, at: 0.3) == .gone, "the feed gone: read afresh, running or not")
    check(f == F(), "and nothing of before is kept")
    check(F.most == 4 && F.window == 10 && F.rests == [5, 15, 60], "four times in ten seconds, then 5, 15 and 60 s")
    // It keeps stopping: four times where it is, then a rest, longer each time.
    f = F()
    var answers: [F.Answer] = [], t = 0.0
    for _ in 0..<20 { t += 0.1; answers.append(f.changed(engineRuns: false, feedThere: true, at: t)) }
    let round = Array(repeating: F.Answer.restart, count: 4)
    check(answers == round + [.rest(5)] + round + [.rest(15)] + round + [.rest(60)] + round + [.rest(60)], "four restarts and a rest, longer each time: \(answers)")
    // Four in ten seconds, and one a little later: never a rest.
    f = F()
    check((0..<40).allSatisfy { f.changed(engineRuns: false, feedThere: true, at: Double($0) * 2.5) == .restart }, "a stop every 2.5 s: started again each time")
    f = F()
    check((0..<5).map { f.changed(engineRuns: false, feedThere: true, at: Double($0) * 2.49) }.last == .rest(5), "one more in the ten seconds: a rest")
    // A minute of quiet: what went wrong before is over.
    f = F()
    for i in 0..<5 { _ = f.changed(engineRuns: false, feedThere: true, at: Double(i) * 0.1) }
    var g = f
    for i in 0..<4 { _ = f.changed(engineRuns: false, feedThere: true, at: 50 + Double(i) * 0.1) }
    check(f.changed(engineRuns: false, feedThere: true, at: 50.5) == .rest(15), "again within the minute: the longer rest")
    for i in 0..<4 { _ = g.changed(engineRuns: false, feedThere: true, at: 60.5 + Double(i) * 0.1) }
    check(g.changed(engineRuns: false, feedThere: true, at: 61) == .rest(5), "after a quiet minute: the first one again")
    // It did not start again: a rest at once.
    f = F()
    check(f.startFailed() == .rest(5) && f.startFailed() == .rest(15), "a start that fails: a rest")
    // It runs by its own word and stands still: started again once, then a rest.
    f = F()
    check(f.stood(at: 0) == .restart && f.stood(at: 3) == .rest(5) && f.stood(at: 62) == .rest(15) && f.stood(at: 123) == .restart, "standing still: once again, then a rest; a minute later once again")
    check(F.restLine(15) == "Microphone: Sill Microphone’s sound keeps stopping on this Mac; Sill tries it again in 15 s.", "the rest's line")
}

// MARK: - The night of 2026-12-22, and the rule before

/// What the engine does 0.1 s after each start.
enum Engine: CaseIterable { case runs, stops, keepsStopping }
/// An app records from Sill Microphone for `seconds`: how many recordings the device starts, and for how long the feed
/// plays. The device answers "ready" with a new recording 0.1 s later (offer, answer, format), as on that night. `before`:
/// every word of a changed configuration was "not ready", and "ready again" in the same breath.
func night(_ engine: Engine, seconds: Double, before: Bool) -> (recordings: Int, playing: Double) {
    var f = F(), t = 0.0, recordings = 0, playing = 0.0
    recording: while t < seconds {
        recordings += 1
        t += 0.1
        var first = true
        while t < seconds {
            t += 0.1                                                    // the engine's word on its own move
            let runs = engine == .runs || engine == .stops && !first
            if !first, engine != .keepsStopping { break }               // an engine started again says nothing more
            first = false
            switch before ? F.Answer.gone : f.changed(engineRuns: runs, feedThere: true, at: t) {
            case .keep: playing += max(0, seconds - t); break recording
            case .restart: if engine == .stops { playing += max(0, seconds - t); break recording }
            case .rest(let s): t += s; continue recording
            case .gone: continue recording
            }
        }
    }
    return (recordings, playing)
}
for engine in Engine.allCases {
    let was = night(engine, seconds: 60, before: true), now = night(engine, seconds: 60, before: false)
    print("an engine that \(engine): before, \(was.recordings) recordings a minute and \(Int(was.playing)) s of sound; now \(now.recordings) and \(Int(now.playing)) s")
    check(was.recordings > 250 && was.playing == 0, "\(engine): the rule before: \(was)")
    if engine == .keepsStopping { check(now.recordings == 3 && now.playing == 0, "\(engine): \(now)") }
    else { check(now.recordings == 1 && now.playing > 59, "\(engine): one recording, heard at once: \(now)") }
}

// MARK: - 20,000 random lives: never more than five new engines' worth in ten seconds, never a rest without cause

var rand = Rand(state: 0x5111_3EED_2026_1222), rests = 0, restarts = 0
lives: for life in 0..<20_000 {
    var f = F(), t = 0.0, stops: [Double] = []
    for _ in 0..<rand.int(5...60) {
        t += rand.chance(0.7) ? Double(rand.int(1...30)) / 10 : Double(rand.int(1...90))
        let runs = rand.chance(0.3), there = rand.chance(0.97)
        let a = f.changed(engineRuns: runs, feedThere: there, at: t)
        if !there { stops = []; if a != .gone { check(false, "life \(life): the feed gone, and \(a)"); break lives }; continue }
        if runs { if a != .keep { check(false, "life \(life): it runs, and \(a)"); break lives }; continue }
        stops.append(t)
        let lately = stops.filter { t - $0 < F.window }.count
        switch a {
        case .restart:
            restarts += 1
            if lately > F.most { check(false, "life \(life): \(lately) in ten seconds, started again"); break lives }
        case .rest(let s):
            rests += 1
            if lately <= F.most || !F.rests.contains(s) { check(false, "life \(life): a rest of \(s) s after \(lately)"); break lives }
            stops = []; t += s
        case .keep, .gone: check(false, "life \(life): stopped, and \(a)"); break lives
        }
    }
}
check(rests > 5_000 && restarts > 100_000, "every life ran: \(restarts) restarts, \(rests) rests")

// MARK: - An output that did not start is tried again (the review of 2026-12-21)

do {
    typealias A = MicrophoneFeedPolicy.StartAgain
    var a = A()
    check(!a.due(at: 0) && !a.due(at: 1e9), "nothing failed: nothing to try again")
    // Asked every second, as the receiver does, while every try fails.
    var tries: [Double] = []
    a.failed(at: 0)
    for t in 1...200 where a.due(at: Double(t)) { tries.append(Double(t)); a.failed(at: Double(t)) }
    check(tries == [1, 3, 8, 23, 83, 143], "tried after 1, 2, 5 and 15 s, then once a minute, never given up: \(tries)")
    a.over()
    check(a == A() && !a.due(at: 1e9), "started, or nobody records: over")
    a.failed(at: 500)
    check(!a.due(at: 500.9) && a.due(at: 501), "the next failure counts as the first again")
    // The receiver does so (it is not compiled here): only while a device records and the output does not run.
    let receiver = (try? String(contentsOfFile: "Sources/SillHost/MicrophoneReceiver.swift", encoding: .utf8)) ?? ""
    check(receiver.contains("        if source != nil, !output.running, startAgain.due(at: t) { startOutput() }\n"), "the receiver's second tries it again")
    check(receiver.contains("                startAgain.failed(at: now)\n                return\n            }\n            startAgain.over()\n            apply(model.reset(.playback))\n"),
          "a failure counted, a start its end, the playout on the new timeline")
    check(receiver.components(separatedBy: "startAgain.over()").count == 4 && receiver.contains("        source = nil\n        startAgain.over()\n"), "a new recording, a start and no device each end the tries")
}

// MARK: - The log's line on whether the app hears the device

do {
    func second(_ device: String = "iPhone Duo", recording: Bool = true, packets: Int = 100, moved: Bool = true, delay: Int = 141) -> W.Second {
        W.Second(device: device, recording: recording, packets: packets, moved: moved, delayMs: delay)
    }
    func said(_ seconds: [W.Second?], _ w: inout W) -> (lines: [String], stands: Int) {
        seconds.reduce(into: ([], 0)) { let r = w.second($1); if let l = r.line { $0.0.append(l) }; if r.stands { $0.1 += 1 } }
    }
    var w = W()
    check(W.soundAfter == 2 && W.nothingAfter == 3 && W.stillAfter == 3, "its waits")
    let good = said(Array(repeating: second(), count: 600), &w)
    check(good.lines == ["Microphone: iPhone Duo’s sound goes into Sill Microphone: 100 packets a second, 141 ms behind."] && good.stands == 0, "ten minutes of sound: one line (\(good))")
    w = W()
    check(said(Array(repeating: second(recording: false, packets: 0), count: 60), &w).lines == ["Microphone: iPhone Duo was asked for its microphone, and hasn’t started it in 3 s."], "asked, never started: said once")
    w = W()
    check(said(Array(repeating: second(packets: 0), count: 60), &w).lines == ["Microphone: iPhone Duo records, but none of its sound has come in 3 s."], "started, no sound: said once")
    w = W()
    check(said([second(recording: false, packets: 0), second(packets: 0), second(), second(), second()], &w).lines.count == 1, "a start of two seconds: the sound's line alone")
    w = W()
    check(said([second(), second()] + Array(repeating: second(packets: 0), count: 9), &w).lines.count == 1, "sound that stops is the rules' own line")
    // The feed stands still: said at each three seconds of it, and the sound's line once it moves.
    w = W()
    let still = said(Array(repeating: second(moved: false), count: 7) + [second(), second(), second()], &w)
    check(still.stands == 2 && still.lines == Array(repeating: "Microphone: iPhone Duo’s sound comes, but Sill Microphone’s feed on this Mac stands still; Sill starts it again.", count: 2)
          + ["Microphone: iPhone Duo’s sound goes into Sill Microphone: 100 packets a second, 141 ms behind."], "a feed that stands still: \(still)")
    w = W()
    check(said([second(moved: false), second(moved: false), second(), second(moved: false), second(moved: false)], &w).stands == 0, "two seconds are no standstill")
    // A use each, a device each.
    w = W()
    check(said([second(), second(), nil, second(), second()], &w).lines.count == 2, "another use: its own line")
    w = W()
    check(said([second(), second(), second("iPad"), second("iPad")], &w).lines.last?.contains("iPad’s sound goes") == true, "another device: its own line")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
