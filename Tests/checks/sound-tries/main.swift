// SoundTries (Sources/SillAudio/SoundTries.swift): the Mac's sound tried again on a device after a start that failed. A device
// on a simulated clock: packets every 20 ms, a start at the first one that finds nothing blocked, and starts that fail for as
// long as something holds the sound. usage: check AudioOutput.swift
import Foundation

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if ok { passes += 1; print("ok   \(what)") } else { failures += 1; print("FAIL \(what) (line \(line))") }
}
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

var t = SoundTries()
let first = (0..<5).map { _ in t.failed() }
check(zip(first, [0.1, 0.2, 0.4, 0.8, 1.6]).allSatisfy(near), "the first five waits grow from 0.1 s to 1.6 s: \(first)")
check(t.says && near(t.failed(), 15) && t.says, "then 15 s, the last one that is said")
check((0..<200).allSatisfy { _ in near(t.failed(), 15) } && !t.says, "and every 15 s after that, without a line")
t.afresh()
check(t == SoundTries() && near(t.failed(), 0.1), "a start that worked, or a sign that the sound is free: from the beginning")

/// What the device does: `held(at)` says whether a start fails then. When the sound came, and how many starts were made.
func live(for length: Double, packets: (Double) -> Bool = { _ in true }, again: Bool = true, held: (Double) -> Bool) -> (at: Double?, starts: Int) {
    var tries = SoundTries(), blockedUntil = -1.0, starts = 0, at = 0.0
    while at < length {
        defer { at += 0.02 }
        guard packets(at), at >= blockedUntil else { continue }
        starts += 1
        guard held(at) else { return (at, starts) }
        blockedUntil = again ? at + tries.failed() : .infinity
    }
    return (nil, starts)
}
check(live(for: 600, again: false, held: { $0 < 0.3 }).at == nil, "as it was until 2026-12-30: a headset whose route takes 0.3 s to settle, and no sound for good")
for settles in stride(from: 0.02, through: 3.0, by: 0.02) {
    let r = live(for: 60) { $0 < settles }
    if r.at.map({ $0 <= settles * 2 + 0.2 }) != true { check(false, "a route that settles in \(settles) s: sound at \(String(describing: r.at))"); break }
}
check(live(for: 60) { $0 < 3.0 }.at! <= 3.2, "a route that settles in up to 3 s has its sound within twice that and 0.2 s")
for call in [20.0, 63, 600, 3600] {
    let r = live(for: call + 60) { $0 < call }
    check(r.at.map { $0 - call <= 15.1 } == true && Double(r.starts) <= call / 15 + 8, "a call of \(Int(call)) s: the sound back within 15 s of its end, in \(r.starts) starts")
}
let quiet = live(for: 3600, packets: { $0 < 1 }) { _ in true }
check(quiet.starts <= 5, "a Mac that sends no sound costs no start at all: \(quiet.starts) in the second it sent some, none in the hour after")

// Where it is used.
let out = CommandLine.arguments.dropFirst().first.flatMap { try? String(contentsOfFile: $0, encoding: .utf8) } ?? ""
func body(_ head: String) -> String {
    guard let from = out.range(of: head) else { return "" }
    let rest = out[from.lowerBound...]
    return String(rest[..<(rest.range(of: "\n    }\n")?.upperBound ?? rest.endIndex)])
}
let start = body("    private func startEngine() {"), again = body("    private func soundAgain("), free = body("    private func soundFree() {")
check(start.contains("            } else {\n                soundAgain(reason)\n            }") && start.contains("soundTries.afresh()\n            cancelSoundAgain()\n"), "a start that failed is tried again, one that worked begins afresh")
check(again.contains("let wait = soundTries.failed()") && again.contains("self.activationBlocked = false\n            self.updateSilence()") && again.contains("queue.asyncAfter(deadline: .now() + wait, execute: next)")
      && !again.contains("startEngine"), "the wait lifts the block and starts nothing: the next packet does")
check(free.contains("soundTries.afresh()") && free.contains("cancelSoundAgain()") && free.contains("activationBlocked = false"), "a sign that the sound is free ends the wait")
let interrupted = body("    private func interrupted(")
check(interrupted.contains("activationBlocked = true\n            cancelSoundAgain()\n"), "an interruption ends the tries: no wait lifts it")
check(interrupted.contains("if options.contains(.shouldResume) {\n                soundFree()\n            } else if soundNext == nil {"), "its end with \"should resume\" is a sign, and one without never stops the tries")
check(out.contains("didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in\n            self?.queue.async { self?.soundFree() }")
      && out.contains("if !on { soundFree(); quietSince") && out.contains("if soundNext != nil { soundFree() }"), "so are Sill in front again, Mute off and a new session")

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
