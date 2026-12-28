import Foundation

// AudioIdle and AudioSourceRule, compiled on their own with this file (run.sh). usage: check StreamServer.swift StreamCoordinator.swift

var checks = 0, failed = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failed += 1; print("FAIL \(what()) (line \(line))") }
}
func near(_ a: TimeInterval?, _ b: TimeInterval) -> Bool { a.map { abs($0 - b) < 1e-9 } ?? false }

// MARK: - Who hears it

check(AudioIdle.heard(playing: 1, hearing: 1), "one device, not muted")
check(!AudioIdle.heard(playing: 1, hearing: 0), "one device, muted")
check(AudioIdle.heard(playing: 3, hearing: 1), "one of three hears it")
check(!AudioIdle.heard(playing: 3, hearing: 0), "three devices, each muted or away")
check(AudioIdle.heard(playing: 0, hearing: 0), "no device plays it: not unheard, another rule's stop")

// MARK: - The grace

do {
    var idle = AudioIdle()
    check(!idle.rests(at: 0) && !idle.rests(at: 1e9) && idle.restsIn(at: 1e9) == nil, "as a connection starts it is heard, for ever")
    idle.heard(false, at: 100)
    check(!idle.rests(at: 100) && near(idle.restsIn(at: 100), 5), "just muted: captured on, 5 s to go")
    check(!idle.rests(at: 104.9) && near(idle.restsIn(at: 104), 1), "still in the grace")
    check(idle.rests(at: 105) && idle.restsIn(at: 105) == nil, "at 5 s it rests, and there is nothing more to wait for")
    check(idle.rests(at: 5000), "and goes on resting")
    idle.heard(false, at: 103)
    check(idle.rests(at: 105), "said twice: the first counts")
    idle.heard(true, at: 200)
    check(!idle.rests(at: 200) && !idle.rests(at: 300) && idle.restsIn(at: 300) == nil, "heard again: at once, and for good")
    idle.heard(false, at: 300)
    check(!idle.rests(at: 304.9) && idle.rests(at: 305), "a grace of its own the next time")
    var clock = AudioIdle()
    clock.heard(false, at: 100)
    check(!clock.rests(at: 90) && near(clock.restsIn(at: 90), 5), "a clock behind: never more than the whole grace")
}

// MARK: - A session, with AudioSourceRule

/// The pipeline as `AudioPipeline.run` and the coordinator's `audioKey` use the two rules, with starts that succeed or not.
struct Session {
    var idle = AudioIdle()
    var current = AudioKey.none, phase = AudioSourceRule.Phase.idle, lastStartAt = -TimeInterval.infinity, failures = 0
    var starts: [TimeInterval] = [], stops: [TimeInterval] = []
    var succeeds = true
    func wanted(_ now: TimeInterval) -> AudioKey { idle.rests(at: now) ? .none : .test }
    mutating func follow(_ now: TimeInterval) {
        // Not a switch: an answer the rule may have besides these (a sound left off, #716) does nothing here.
        let action = AudioSourceRule.decide(current: current, phase: phase, lastStartAt: lastStartAt, wanted: wanted(now), now: now)
        if action == .stop {
            stops.append(now); current = .none; phase = .idle
        } else if action == .start {
            if !(current == .test && phase == .ended) { failures = 0 }
            starts.append(now); current = .test; lastStartAt = now
            phase = succeeds ? .running : .ended
            if !succeeds { failures = AudioSourceRule.failures(after: failures, ranFor: nil) }
        }
    }
    func retryIn(_ now: TimeInterval) -> TimeInterval? {
        AudioSourceRule.retryIn(phase: phase, wanted: wanted(now), lastStartAt: lastStartAt, failures: failures, now: now)
    }
}
do {
    var s = Session()
    s.follow(0)
    check(s.starts == [0], "a device that hears it: captured")
    s.idle.heard(false, at: 10); s.follow(10); s.idle.heard(true, at: 12); s.follow(12); s.follow(20)
    check(s.starts == [0] && s.stops.isEmpty, "a mute of 2 s: the capture never stopped")
    s.idle.heard(false, at: 30); s.follow(34); check(s.stops.isEmpty, "4 s into a mute: still captured")
    s.follow(35); check(s.stops == [35] && s.phase == .idle, "5 s into it: stopped")
    s.follow(60); s.follow(600)
    check(s.starts == [0] && s.stops == [35], "nothing starts while nobody hears it, whatever asks")
    s.idle.heard(true, at: 601); s.follow(601)
    check(s.starts == [0, 601] && s.phase == .running, "unmuted: started at once")
    // A start that fails after an unmute.
    s.idle.heard(false, at: 700); s.follow(705)
    s.succeeds = false; s.idle.heard(true, at: 710); s.follow(710)
    check(s.starts.last == 710 && s.phase == .ended, "a start that fails")
    check(near(s.retryIn(710), 10), "tried again after 10 s, as ever")
    s.follow(715); check(s.starts.last == 710, "not before")
    s.follow(720); check(s.starts.last == 720 && near(s.retryIn(720), 20), "then after 20 s")
    // Muted while it is down: no more tries, and the next one at the unmute.
    s.idle.heard(false, at: 722); s.follow(727)
    check(s.retryIn(727) == nil && s.phase == .idle, "nobody hears it: no retry")
    s.succeeds = true; s.idle.heard(true, at: 730); s.follow(730)
    check(s.starts.last == 730 && s.phase == .running, "unmuted: tried at once")
}

// MARK: - Where it is used

let paths = Array(CommandLine.arguments.dropFirst())
if paths.count == 2, let server = try? String(contentsOfFile: paths[0], encoding: .utf8),
   let coordinator = try? String(contentsOfFile: paths[1], encoding: .utf8) {
    func body(_ start: String) -> String {
        guard let from = coordinator.range(of: start), let to = coordinator[from.upperBound...].range(of: "\n    }\n") else { return "" }
        return String(coordinator[from.upperBound..<to.lowerBound])
    }
    check(server.contains("AudioIdle.heard(playing: listeners.count, hearing: hearing.count)"), "the server asks who hears it")
    let count = server.range(of: "onAudioListenersChanged?(n)"), heard = server.range(of: "onAudioHeardChanged?(heard)")
    check(count.flatMap { c in heard.map { c.upperBound <= $0.lowerBound } } == true,
          "how many play it is told before whether one hears it: the last device leaves muted, and no capture starts for it")
    check(coordinator.contains("Task { @MainActor in self?.audioHeard(heard) }"), "the coordinator is told")
    check(body("private func audioKey() -> (AudioKey, String) {").contains("guard !audioIdle.rests(at: HostClock.now()) else { return (.none,"),
          "no sound is asked for while it rests")
    let look = body("private func audioIdleLook() {")
    check(look.contains("} else if !switching {\n            audioFollow()"), "no start is asked for during a switch: the picture first")
    check(look.contains("audioIdleTask?.cancel()") && look.contains("self?.audioIdleLook()"), "one look at a time, and one again once the grace is over")
} else {
    check(false, "the sources to read: \(paths)")
}

print("\(checks) checks, \(failed) failed")
exit(failed == 0 ? 0 : 1)
