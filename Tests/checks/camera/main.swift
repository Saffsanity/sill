import Foundation

// The device's rules for Share Camera (CameraPolicy, CameraPacing; docs/camera-plan.md §6.1, §6.2 with §0's
// settlement), compiled with Sources/StreamProtocol as one module (module.txt): the row, offering and
// capturing over every combination of their inputs, the pause's order, the format, the heat, the bitrate and
// its steps, the keyframes, the key row's Camera and Flip, Mirror Camera upright however the device is held, every word; then the send budget on a virtual clock: a link of 1, 2, 5,
// 20 and 100 Mbit/s carrying the camera and a person's taps, against the budget's promises.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias P = CameraPolicy
typealias C = CameraPolicy.Copy
func st(_ s: String, holder: String? = nil, app: String? = nil) -> CameraState { CameraState(state: s, holder: holder, app: app) }
let inUse = st(CameraState.inUse, app: "FaceTime")
let all: (Int, Int, Int) -> Bool = { _, _, _ in true }

// MARK: - The row

check(P.row(hostCamera: 1, hostVersion: "0.7.0", locked: false) == .enabled, "a Mac that takes the camera: the switch")
check(P.row(hostCamera: 2, hostVersion: "0.9.0", locked: false) == .enabled, "a later generation too (it takes generation 1 still)")
check(P.row(hostCamera: 0, hostVersion: "0.7.0", locked: false) == .disabled, "camera 0 (the Mac's switch off, Sill Camera not ready): disabled")
check(P.row(hostCamera: nil, hostVersion: "0.6.3", locked: false) == .updateMac, "a Sill.app from before the camera: Update Sill")
check(P.row(hostCamera: nil, hostVersion: nil, locked: false) == .hidden, "the CLI (no version, no camera): nothing")
check(P.row(hostCamera: 1, hostVersion: "0.7.0", locked: true) == .hidden && P.row(hostCamera: nil, hostVersion: "0.7.0", locked: true) == .hidden,
      "a locked Mac: hidden (the header says why)")

// MARK: - Offering, capturing and the pause, every combination

check(P.offers(switchOn: true, hostCamera: 1, connected: true), "offers: on, a Mac that takes it, connected")
for (on, cam, conn) in [(false, 1, true), (true, 0, true), (true, nil, true), (true, 1, false)] as [(Bool, Int?, Bool)] {
    check(!P.offers(switchOn: on, hostCamera: cam, connected: conn), "no offer: switch \(on), camera \(String(describing: cam)), connected \(conn)")
}
let states: [CameraState?] = [nil, st("off"), st("notReady"), st("unpaired"), st("idle"), st("another", holder: "iPhone"), inUse, st("later")]
var combos = 0, captured = 0
for offering in [false, true] { for state in states { for bits in 0..<(1 << 6) { for pressure in P.Pressure.allCases {
    let d = P.Device(denied: bits & 1 != 0, hasCamera: bits & 2 == 0, front: bits & 4 == 0, multitasking: bits & 8 != 0,
                     busy: bits & 16 != 0, scanner: bits & 32 != 0, pressure: pressure)
    combos += 1
    let runs = P.captures(offering: offering, state: state, device: d)
    let clear = !d.denied && d.hasCamera && d.front && !d.multitasking && !d.busy && !d.scanner && pressure != .shutdown
    let want = offering && state?.state == CameraState.inUse && clear
    if runs != want { check(false, "captures(offering \(offering), \(String(describing: state?.state)), \(d)) is \(want)") }
    if runs { captured += 1 }
    let pause = P.pause(state: state, device: d)
    // The order: denied, no camera, too warm, not in front, multitasking, the scanner, busy, then waiting.
    let expected: String? = d.denied ? "denied" : !d.hasCamera ? "unavailable" : pressure == .shutdown ? "thermal" : !d.front ? "background"
        : d.multitasking ? "multitasking" : d.scanner ? "scanner" : d.busy ? "busy" : state?.state == "inUse" ? nil : "waiting"
    if pause != expected { check(false, "pause(\(String(describing: state?.state)), \(d)) is \(String(describing: expected)), got \(String(describing: pause))") }
    if runs != (offering && pause == nil) { check(false, "captures exactly when it offers and nothing pauses it") }
    if P.countsAsUse(capturing: runs) != runs { check(false, "counts as use exactly while capturing") }
} } } }
check(combos == 2 * 8 * 64 * 5 && captured == 4, "every combination judged (\(combos)), the camera running in \(captured): in use, all clear, four pressures under shutdown")
check(Set(CameraFormat.pauses).isSuperset(of: ["denied", "unavailable", "thermal", "background", "multitasking", "scanner", "busy", "waiting"]),
      "every pause said is one of the wire's")

// MARK: - The session's run, the offer on the wire

// The capture session runs through iOS's own interruptions and the worst pressure (iOS gives the camera back and says so),
// never otherwise; its pictures go only while `captures`.
var runsSwept = 0
for offering in [false, true] { for state in states { for bits in 0..<(1 << 6) { for pressure in P.Pressure.allCases {
    let d = P.Device(denied: bits & 1 != 0, hasCamera: bits & 2 == 0, front: bits & 4 == 0, multitasking: bits & 8 != 0,
                     busy: bits & 16 != 0, scanner: bits & 32 != 0, pressure: pressure)
    var calm = d; calm.busy = false; calm.multitasking = false; calm.pressure = min(pressure, .critical)
    let want = P.captures(offering: offering, state: state, device: calm)
    if P.sessionRuns(offering: offering, state: state, device: d) != want {
        check(false, "sessionRuns(offering \(offering), \(String(describing: state?.state)), \(d)) is \(want)")
    }
    if P.captures(offering: offering, state: state, device: d), !P.sessionRuns(offering: offering, state: state, device: d) {
        check(false, "a capture without its session: \(d)")
    }
    runsSwept += 1
} } } }
check(runsSwept == 5_120, "the session's run judged over every combination (\(runsSwept))")
let clear = P.Device()
check(P.sessionRuns(offering: true, state: inUse, device: P.Device(busy: true)) && !P.captures(offering: true, state: inUse, device: P.Device(busy: true)),
      "another app has the camera: the session stays (iOS says when it is back), no picture goes")
check(P.sessionRuns(offering: true, state: inUse, device: P.Device(multitasking: true)), "the iPad's multitasking: the session stays")
check(P.sessionRuns(offering: true, state: inUse, device: P.Device(pressure: .shutdown)) && !P.captures(offering: true, state: inUse, device: P.Device(pressure: .shutdown)),
      "the worst pressure: the session stays, no picture goes")
check(!P.sessionRuns(offering: true, state: inUse, device: P.Device(denied: true)) && !P.sessionRuns(offering: true, state: inUse, device: P.Device(front: false))
      && !P.sessionRuns(offering: true, state: inUse, device: P.Device(scanner: true)) && !P.sessionRuns(offering: true, state: st("idle"), device: clear)
      && !P.sessionRuns(offering: false, state: inUse, device: clear), "refused, in the background, the scanner, not wanted, not offering: no session")

// iOS's word on the capture session (`Device.heard`; review-071-ios-input, 10): another app takes the camera, the Mac's app
// lets it go meanwhile, so Sill stops the session, whose interruption iOS then never ends; the Mac's app uses it again.
do {
    var d = P.Device()
    check(d.heard(.busy) && P.pause(state: inUse, device: d) == CameraFormat.busy, "another app has the camera: paused, busy")
    check(!d.heard(.busy), "said again: nothing new to decide (or a start that is refused at once goes round and round)")
    check(!P.sessionRuns(offering: true, state: st("idle"), device: d), "the Mac's app lets it go: the session stops, no end to hear")
    check(P.sessionRuns(offering: true, state: inUse, device: d) && !P.captures(offering: true, state: inUse, device: d),
          "wanted again: the session starts, its pictures still held back")
    check(d.heard(.running) && P.captures(offering: true, state: inUse, device: d), "it runs: the camera is Sill's, and its pictures go")
    check(!d.heard(.running), "it runs, as it did: nothing to decide")
    check(d.heard(.multitasking) && P.pause(state: inUse, device: d) == CameraFormat.multitasking && d.heard(.running)
          && P.captures(offering: true, state: inUse, device: d), "the iPad's shared screen: the same")
    check(d.heard(.busy) && d.heard(.multitasking) && d.heard(.interruptionEnded) && d == P.Device(), "an interruption's end clears both")
    check(!d.heard(.interruptionEnded), "an end after none: nothing new")
    var other = P.Device(denied: true, front: false, scanner: true, pressure: .serious)
    other.heard(.running)
    check(other == P.Device(denied: true, front: false, scanner: true, pressure: .serious), "a start clears nothing else")
}
check(P.retryAfter >= 1 && P.retryAfter <= 5, "a camera that would not open is tried again after a second, never at once")

check(!P.refuses(nil) && P.refuses(st("off")) && P.refuses(st("notReady")) && P.refuses(st("unpaired")) && !P.refuses(st("idle"))
      && !P.refuses(st("another")) && !P.refuses(inUse) && P.refuses(st("later")),
      "kind 16 refuses: off, not ready, unpaired, and a state this build does not know (read as off); nothing said refuses nothing")
check(P.offersAgain(from: st("off"), to: st("idle")) && P.offersAgain(from: st("notReady"), to: inUse) && P.offersAgain(from: st("unpaired"), to: st("another")),
      "back from a refusal to a word that takes the camera: the offer said again")
check(!P.offersAgain(from: nil, to: st("idle")) && !P.offersAgain(from: st("idle"), to: inUse) && !P.offersAgain(from: st("off"), to: nil)
      && !P.offersAgain(from: st("off"), to: st("notReady")), "a first word, a word that still takes it, none, or still a refusal: nothing said again")

var o = P.Offer()
var said = P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: "waiting", position: "front")
check(said == CameraFormat(position: "front", pause: "waiting") && o.offered, "the first offer on a connection, with its pause, no claim")
check(P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: "waiting", position: "front") == nil, "never said twice unchanged")
check(P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: nil, position: "front") == CameraFormat(position: "front"),
      "the pause ended: said again")
check(P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: nil, position: "back") == CameraFormat(position: "back"),
      "the other camera chosen: said again")
o.claimOwed = true; o.offered = false
check(P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: nil, position: "back") == CameraFormat(position: "back", claim: true),
      "the switch just turned on: the offer claims the camera")
o.offered = false
check(P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: nil, position: "back") == CameraFormat(position: "back"),
      "said again later (a move, a reconnect): no claim")
said = P.offerStep(&o, offering: false, switchOn: false, hostTakes: true, pause: nil, position: "back")
check(said == CameraFormat(stop: true) && !o.offered && o.pause == nil, "the switch off while the Mac takes the camera: stop")
check(P.offerStep(&o, offering: false, switchOn: false, hostTakes: true, pause: nil, position: "back") == nil, "stop said once")
_ = P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: nil, position: "front")
check(P.offerStep(&o, offering: false, switchOn: true, hostTakes: false, pause: nil, position: "front") == nil && !o.offered,
      "the Mac's list stopped saying camera (locked, its switch off): nothing sent, the offer said again when it comes back")
_ = P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: nil, position: "front")
check(P.offerStep(&o, offering: false, switchOn: false, hostTakes: false, pause: nil, position: "front") == nil,
      "the switch off with a Mac that no longer takes the camera: no kind 46 to it")
_ = P.offerStep(&o, offering: true, switchOn: true, hostTakes: true, pause: nil, position: "front")
check(P.offerStep(&o, offering: false, switchOn: true, hostTakes: true, pause: nil, position: "front") == nil && !o.offered,
      "the offer ends with the switch still on and the Mac still taking cameras (kind 16 refuses: unpaired, not ready): no stop, the offer said again when it may")
var never = P.Offer()
check(P.offerStep(&never, offering: false, switchOn: false, hostTakes: true, pause: nil, position: "front") == nil, "nothing offered: no stop")

// MARK: - The format

func fmt(_ d: CameraDemand?, upright: Bool = false, away: Bool = false, p: P.Pressure = .nominal,
         supports: @escaping (Int, Int, Int) -> Bool = all) -> String {
    let f = P.format(demand: d, upright: upright, away: away, pressure: p, supports: supports)
    return "\(f.width)x\(f.height)@\(f.fps)"
}
check(fmt(CameraDemand(width: 1280, height: 720, fps: 30)) == "1280x720@30", "the demand's size and rate")
check(fmt(nil) == "1280x720@30", "no demand yet: 1280×720 at 30")
check(fmt(CameraDemand(width: 1920, height: 1080, fps: 30)) == "1920x1080@30", "1080p at home")
check(fmt(CameraDemand(width: 1920, height: 1080, fps: 30), away: true) == "1280x720@30", "away: 1280×720 at most")
check(fmt(CameraDemand(width: 640, height: 360, fps: 30), away: true) == "640x360@30", "away, smaller: as asked")
check(fmt(CameraDemand(width: 1280, height: 720, fps: 30), upright: true) == "720x1280@30", "a phone held upright: the picture upright inside it")
check(fmt(CameraDemand(width: 720, height: 1280, fps: 30)) == "1280x720@30" && fmt(CameraDemand(width: 720, height: 1280, fps: 30), upright: true) == "720x1280@30",
      "a tall demand read in the camera's own terms, then turned as the device stands")
check(fmt(CameraDemand(width: 1024, height: 768, fps: 24), supports: { w, _, _ in w != 1024 }) == "1280x720@24", "no format at that size: 1280×720, the rate kept")
check(fmt(CameraDemand(width: 1280, height: 720, fps: 60)) == "1280x720@30", "never over 30 fps")
check(fmt(CameraDemand(width: 1920, height: 1080, fps: 60), supports: { _, _, fps in fps <= 30 }) == "1920x1080@30",
      "a 60 fps demand: the camera's format asked for at 30 fps, so 1080p is kept")
check(fmt(CameraDemand(width: 1280, height: 720, fps: 30), p: .fair) == "1280x720@30", "fair: as asked")
check(fmt(CameraDemand(width: 1920, height: 1080, fps: 30), p: .serious) == "1920x1080@20", "serious: 20 fps")
check(fmt(CameraDemand(width: 1920, height: 1080, fps: 30), p: .critical) == "1280x720@15", "critical: 15 fps and 1280×720 at most")
check(fmt(CameraDemand(width: 640, height: 360, fps: 10), p: .critical) == "640x360@10", "a slower demand stays slower")
check(P.maxRate(.nominal) == 30 && P.maxRate(.serious) == 20 && P.maxRate(.critical) == 15 && P.thermalRecovery == 30, "the heat's steps")

// MARK: - The heat: a rise at once, a fall a step at a time

do {
    var h = P.Heat()
    check(h.followed == .nominal && h.reading == .nominal && h.nextStep == nil, "the heat starts nominal, no step due")
    check(h.read(.critical, at: 10) && h.followed == .critical && h.nextStep == nil, "a rise: at once")
    check(!h.read(.critical, at: 11) && h.followed == .critical && h.nextStep == nil, "the same reading: nothing")
    check(!h.read(.nominal, at: 20) && h.followed == .critical && h.nextStep == 50, "a fall: nothing yet, the first step 30 s after the reading went under")
    check(!h.read(.fair, at: 40) && h.followed == .critical && h.nextStep == 50, "a reading that changes while still under: the clock runs on")
    check(!h.step(at: 49.5) && h.followed == .critical, "no step before it is due")
    check(h.step(at: 50) && h.followed == .serious && h.nextStep == 80, "a step down when due, one level, the next 30 s after it")
    check(!h.step(at: 50) && h.followed == .serious, "one step at a time")
    check(h.step(at: 95) && h.followed == .fair && h.nextStep == nil, "a late wake: one step, down to the reading, then nothing due")
    check(!h.step(at: 500) && h.followed == .fair, "never under the reading")
    check(h.read(.serious, at: 510) && h.followed == .serious, "a rise again: at once")
    check(!h.read(.nominal, at: 520) && h.nextStep == 550, "a fall again, its own clock")
    check(h.step(at: 600) && h.followed == .fair && h.nextStep == 630, "woken late: one step, the next 30 s after it, not at once")
    check(!h.read(.fair, at: 610) && h.followed == .fair && h.nextStep == nil, "back to what it follows: the fall's clock cleared")
    check(!h.read(.nominal, at: 620) && h.nextStep == 650, "a new fall: its clock from its own start")
    check(P.pause(state: inUse, device: P.Device(pressure: h.followed)) == nil, "what it follows is what the pause reads")
}
// 2,000 random lives of iOS's readings, woken at `nextStep` as StreamClient+Camera is: never under the reading, a rise
// at once, a step one level and only after the reading stayed under that level the whole 30 s before it, steps at
// least 30 s apart, and, once the readings stop, down to the last one, a step at a time.
do {
    var seed: UInt64 = 0x4EA7
    func rnd(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
    var lives = 0, stepsTaken = 0, risesTaken = 0, bad: [String] = []
    for _ in 0..<2000 {
        var h = P.Heat()
        var readings: [(at: Double, p: P.Pressure)] = [(0, .nominal)]
        var lastStep = -Double.infinity
        var t = 0.0
        func wake(until end: Double) {
            while let due = h.nextStep, due <= end {
                let before = h.followed
                guard h.step(at: due) else { bad.append("a due step not taken at \(due)"); return }
                stepsTaken += 1
                if h.followed.rawValue != before.rawValue - 1 { bad.append("a step of more than one level") }
                if due - lastStep < P.thermalRecovery { bad.append("two steps \(due - lastStep) s apart") }
                // The reading in effect at every instant of the 30 s before the step was under the level it left.
                let inEffect = readings.last(where: { $0.at <= due - P.thermalRecovery })
                if (inEffect.map { $0.p >= before } ?? false) || readings.contains(where: { $0.at > due - P.thermalRecovery && $0.at <= due && $0.p >= before }) {
                    bad.append("a step down at \(due) while the reading was not under \(before) for 30 s")
                }
                if h.followed < h.reading { bad.append("under the reading") }
                lastStep = due
            }
        }
        for _ in 0..<(5 + rnd(40)) {
            let next = t + Double(rnd(4) == 0 ? rnd(200) : rnd(40)) + 0.5
            wake(until: next)
            t = next
            let p = P.Pressure(rawValue: rnd(5))!
            let before = h.followed
            let rose = h.read(p, at: t)
            readings.append((t, p))
            if rose != (p > before) { bad.append("read said \(rose) for \(before) to \(p)") }
            if rose { risesTaken += 1 }
            if p > before && h.followed != p { bad.append("a rise not taken at once") }
            if h.followed < p { bad.append("under the reading") }
        }
        // The readings stop: it comes down to the last, a step every 30 s.
        let levels = h.followed.rawValue - h.reading.rawValue
        let quietFrom = t
        wake(until: t + 1_000_000)
        if h.followed != h.reading || h.nextStep != nil { bad.append("not down to the last reading") }
        if levels > 0 && lastStep > quietFrom + Double(levels) * P.thermalRecovery + 0.001 { bad.append("too slow down: \(lastStep - quietFrom) s for \(levels)") }
        lives += 1
    }
    check(bad.isEmpty, "2,000 random lives of the heat: \(bad.count) faults, the first \(bad.first ?? "")")
    check(stepsTaken > 1_000 && risesTaken > 1_000, "the random lives stepped (\(stepsTaken)) and rose (\(risesTaken))")
}

// MARK: - The bitrate and its steps

check(P.bitrate(width: 1280, height: 720, fps: 30, away: false, ceiling: nil) == 2_500_000, "720p30 at home: 2.5 Mbit/s")
check(P.bitrate(width: 1280, height: 720, fps: 30, away: true, ceiling: nil) == 1_200_000, "720p30 away: 1.2")
check(P.bitrate(width: 1920, height: 1080, fps: 30, away: false, ceiling: nil) == 4_000_000, "1080p30 at home: 4")
check(P.bitrate(width: 720, height: 1280, fps: 30, away: false, ceiling: nil) == 2_500_000, "upright, the same pixels")
check(P.bitrate(width: 1280, height: 720, fps: 15, away: false, ceiling: nil) == 1_250_000, "half the rate, half")
check(P.bitrate(width: 1920, height: 1080, fps: 30, away: false, ceiling: 3_000_000) == 3_000_000, "never over the demand's ceiling")
check(P.bitrate(width: 160, height: 90, fps: 5, away: false, ceiling: 100_000) == 300_000, "at least 300 kbit/s")
check(P.bitrate(width: 1920, height: 1920, fps: 30, away: false, ceiling: nil) == 4_000_000, "4 at most")
do {
    var b = P.BitrateStep(target: 2_400_000, at: 0)
    b.second(dropped: true, at: 1)
    check(b.current == 1_600_000, "a drop: a third down (\(b.current))")
    b.second(dropped: true, at: 2); b.second(dropped: true, at: 3); b.second(dropped: true, at: 4); b.second(dropped: true, at: 5)
    check(b.current == 480_000, "never under a fifth of the target (\(b.current))")
    b.second(dropped: false, at: 9)
    check(b.current == 480_000, "4 s without a drop: no step yet")
    b.second(dropped: false, at: 10)
    check(b.current == 720_000, "5 s: a tenth of the target back (\(b.current))")
    for t in stride(from: 15.0, through: 100, by: 5) { b.second(dropped: false, at: t) }
    check(b.current == 2_400_000, "back to the target, never over it")
    b.retarget(1_200_000, at: 101)
    check(b.current == 1_200_000 && b.target == 1_200_000, "a new target taken at once")
    var small = P.BitrateStep(target: 600_000, at: 0)
    for t in 1...10 { small.second(dropped: true, at: Double(t)) }
    check(small.current == 300_000, "a small target's floor is 300 kbit/s (\(small.current))")
}

// MARK: - Keyframes

check(P.keyframe(newEpoch: true, demanded: false, lastDemandedAt: nil, droppedSince: false, at: 5), "a new epoch starts with one")
check(P.keyframe(newEpoch: false, demanded: false, lastDemandedAt: nil, droppedSince: true, at: 5), "after a drop")
check(P.keyframe(newEpoch: false, demanded: true, lastDemandedAt: nil, droppedSince: false, at: 5), "a demand's")
check(!P.keyframe(newEpoch: false, demanded: true, lastDemandedAt: 4.5, droppedSince: false, at: 5), "a demand's within a second of the last: no")
check(P.keyframe(newEpoch: false, demanded: true, lastDemandedAt: 4, droppedSince: false, at: 5), "a second later: yes")
check(!P.keyframe(newEpoch: false, demanded: false, lastDemandedAt: nil, droppedSince: false, at: 5), "otherwise never (an infinite GOP)")

// MARK: - What the Mac's client line hears (2026-12-22)

do {
    // Its last second's figures only while the camera runs: a camera that stopped said its last one for good ("camera 4
    // fps" in the Mac's log for minutes after Share Camera was off). Its pause only while the Mac wants it.
    for capturing in [true, false] { for offering in [true, false] { for pause in [nil, CameraFormat.background, CameraFormat.busy] {
        for state in [nil, CameraState(state: CameraState.idle), CameraState(state: CameraState.inUse, app: "Zoom"), CameraState(state: CameraState.another, holder: "iPad")] {
            let r = P.reports(offering: offering, state: state, capturing: capturing, pause: pause)
            check(r.second == capturing, "the second's figures exactly while it runs (\(capturing), \(String(describing: state?.state)))")
            check(r.pause == (offering && state?.state == CameraState.inUse ? pause : nil), "its pause exactly while the Mac wants it: \(String(describing: r.pause))")
        }
    } } }
}

// MARK: - Camera in the key row

for state in [nil, "idle", "inUse", "another", "later"] as [String?] {
    check(P.offersKey(row: .enabled, state: state), "the key while the Mac takes the camera: \(state ?? "nothing said yet")")
}
for state in ["off", "notReady", "unpaired"] {
    check(!P.offersKey(row: .enabled, state: state), "none while the Mac says \(state)")
}
for row in [P.Row.hidden, .updateMac, .disabled] {
    check(!P.offersKey(row: row, state: nil) && !P.offersKey(row: row, state: "idle"), "none where Settings has no switch to turn: \(row)")
}

// MARK: - Flip in the key row: the other of Camera: Front | Back

check(P.other("front") == "back" && P.other("back") == "front", "the other camera")
check(P.other("") == "back" && P.other("later") == "back", "a choice this build does not know is the front one, as everywhere: the other is the back one")
check(C.flip(position: "front") == "Switch to Back Camera" && C.flip(position: "back") == "Switch to Front Camera", "VoiceOver says which camera a tap changes to")

// MARK: - Mirror Camera: left to right, and upright, however the device is held

/// The capture's connection as Apple describes it (AVCaptureSession.h, AVCaptureOutputBase.h): the sensor's picture turned
/// clockwise by `videoRotationAngle`, then "mirrored about its vertical axis"; 0, 90, 180 and 270 alone taken; the mirroring
/// never set while iOS adjusts it or where it is not supported (AVFoundation throws).
final class Connection: CameraConnection {
    var automaticallyAdjustsVideoMirroring = true { didSet { changes += 1 } }
    var isVideoMirroringSupported = true
    var isVideoMirrored = false {
        didSet {
            changes += 1
            if automaticallyAdjustsVideoMirroring || !isVideoMirroringSupported { thrown += 1 }
        }
    }
    var videoRotationAngle: CGFloat = 0 { didSet { changes += 1; if !isVideoRotationAngleSupported(videoRotationAngle) { thrown += 1 } } }
    func isVideoRotationAngleSupported(_ a: CGFloat) -> Bool { [0, 90, 180, 270].contains(a) }
    var changes = 0, thrown = 0
    /// Where a direction on the sensor's picture (x right, y up) points in the picture that comes out.
    func out(_ v: (Int, Int), mirrorFirst: Bool = false) -> [Int] {
        var p = v
        if mirrorFirst, isVideoMirrored { p.0 = -p.0 }
        for _ in 0..<Int(videoRotationAngle / 90) { p = (p.1, -p.0) }       // a quarter turn clockwise
        if !mirrorFirst, isVideoMirrored { p.0 = -p.0 }
        return [p.0, p.1]
    }
    /// The size of the picture that comes out of a 1280 by 720 sensor.
    var size: [Int] { videoRotationAngle == 90 || videoRotationAngle == 270 ? [720, 1280] : [1280, 720] }
}
/// Where the world's direction lies on the sensor of a camera whose picture is level once turned clockwise by `angle`.
func sensor(_ v: (Int, Int), angle: CGFloat) -> (Int, Int) {
    var p = v
    for _ in 0..<Int(angle / 90) { p = (-p.1, p.0) }
    return p
}
/// The angle RotationCoordinator gives, by posture, for a built-in camera: sideways the front and the back one's differ by half a turn.
let postures: [(name: String, back: CGFloat, front: CGFloat)] =
    [("upright", 90, 90), ("on its left side", 0, 180), ("on its right side", 180, 0), ("upside down", 270, 270)]
let held = postures.flatMap { [("\($0.name), the back camera", $0.back), ("\($0.name), the front camera", $0.front)] }
var turned = 0
for (name, angle) in held { for mirror in [false, true] {
    let c = Connection()
    P.turn(c, horizon: angle, mirror: mirror)
    let up = c.out(sensor((0, 1), angle: angle)), right = c.out(sensor((1, 0), angle: angle))
    check(up == [0, 1], "\(name), Mirror Camera \(mirror ? "on" : "off"): up is up, got \(up)")
    check(right == [mirror ? -1 : 1, 0], "\(name): left and right \(mirror ? "change places" : "as they are"), got \(right)")
    check(c.thrown == 0, "\(name): nothing AVFoundation throws at")
    let before = c.changes
    P.turn(c, horizon: angle, mirror: mirror)
    check(c.changes == before, "\(name): said again, nothing set")
    // The switch while the camera runs: the mirroring alone, the picture's size as it was, so CameraStream keeps its encoder.
    let size = c.size
    P.turn(c, horizon: angle, mirror: !mirror)
    check(c.changes == before + 1 && c.size == size && c.videoRotationAngle == angle && c.isVideoMirrored != mirror, "\(name): the switch sets the mirroring alone")
    check(c.out(sensor((0, 1), angle: angle)) == [0, 1], "\(name): still upright after the switch")
    // The device turned meanwhile: upright, and mirrored as before.
    for (to, next) in held {
        P.turn(c, horizon: next, mirror: !mirror)
        check(c.out(sensor((0, 1), angle: next)) == [0, 1] && c.out(sensor((1, 0), angle: next)) == [mirror ? 1 : -1, 0], "from \(name) to \(to): upright, the mirroring kept")
        turned += 1
    }
} }
check(turned == 128, "every turn from every way of holding it, both cameras, on and off (\(turned))")
// Not empty: a connection that mirrored before it turned would have an upright phone's picture on its head (what Noah's try
// would show), and the same picture sideways.
do {
    let c = Connection()
    P.turn(c, horizon: 90, mirror: true)
    check(c.out(sensor((0, 1), angle: 90), mirrorFirst: true) == [0, -1], "the other order, upright: on its head")
    P.turn(c, horizon: 180, mirror: true)
    check(c.out(sensor((0, 1), angle: 180), mirrorFirst: true) == [0, 1], "the other order, sideways: no difference")
    let none = Connection(); none.isVideoMirroringSupported = false
    P.turn(none, horizon: 90, mirror: true)
    check(!none.isVideoMirrored && none.thrown == 0 && none.videoRotationAngle == 90, "a connection that cannot mirror: level, not mirrored, nothing thrown")
    let odd = Connection()
    P.turn(odd, horizon: 45, mirror: true)
    P.turn(odd, horizon: nil, mirror: true)
    check(odd.isVideoMirrored && odd.videoRotationAngle == 0 && odd.thrown == 0, "no angle yet, or one it does not take: mirrored, the angle left alone")
}
check(!P.mirrorDefaultOn, "off unless turned on")
check(C.mirror == "Mirror Camera", "its name")
check(C.mirrorFootnote(mac: "Mac mini") == "Mirror Camera flips the camera’s picture left to right, for an app on Mac mini that shows it backwards. In a call, the others see it flipped too.",
      "what it does, and who sees it")

// MARK: - The words

let mac = "Mac mini", dev = "iPad"
func note(_ s: CameraState? = st("idle"), row: P.Row = .enabled, on: Bool = true, pause: String? = nil) -> String {
    C.footnote(row: row, switchOn: on, state: s, pause: pause, mac: mac, device: dev)
}
check(note(row: .hidden) == "", "hidden: no words")
check(note(row: .updateMac) == "Update Sill on Mac mini to share this iPad’s camera with it.", "an older Mac")
check(note(nil, row: .disabled) == "Turn on Use iPhone and iPad cameras in Sill’s Settings on Mac mini to share this iPad’s camera with it." && note(st("off")) == note(nil, row: .disabled),
      "the Mac's switch off, from the list's 0 or kind 16")
check(note(st("notReady")) == "Sill Camera isn’t ready on Mac mini. In Sill’s Settings there, Streaming shows what it needs.", "not ready")
check(note(st("notReady"), row: .disabled) == note(st("notReady")),
      "not ready with the list's 0, which disables the row: kind 16's words, never the switch's")
check(note(st("unpaired")) == "Pair this iPad with Mac mini to share its camera.", "unpaired")
check(note(on: false) == "Lets apps on Mac mini, such as FaceTime or Zoom, use this iPad’s camera as “Sill Camera”. The camera turns on only while one of them uses it, and a green dot shows when it’s on. Share Camera turns off when Sill closes or connects to another Mac.",
      "the switch off: what it does")
check(note(st("idle")) == "Apps on Mac mini can choose “Sill Camera”. The camera turns on only while one of them uses it.", "on, nothing using it")
check(note(inUse) == "FaceTime on Mac mini is using this iPad’s camera." && note(st("inUse")) == "An app on Mac mini is using this iPad’s camera.", "in use, named or not")
check(note(st("another", holder: "iPhone")) == "iPhone is Mac mini’s camera now. Turn Share Camera off and on to use this iPad instead.", "another device")
check(note(st("another")) == "Another device is Mac mini’s camera now. Turn Share Camera off and on to use this iPad instead.", "another, unnamed")
check(note(st("another", holder: "")) == "Another device is Mac mini’s camera now. Turn Share Camera off and on to use this iPad instead.",
      "another, its name empty (a name SafeText left nothing of)")
check(note(pause: "denied") == "Sill isn’t allowed to use the camera. Open the Settings app and turn on Camera for Sill." && C.showsOpenSettings(pause: "denied")
      && !C.showsOpenSettings(pause: "busy") && C.openSettings == "Open Settings", "denied: the words and Open Settings")
check(note(pause: "unavailable") == "This iPad has no camera Sill can use.", "no camera")
check(note(inUse, pause: "thermal") == "The camera is paused while this iPad cools down.", "too warm")
check(note(inUse, pause: "multitasking") == "The camera pauses while another app shares the screen with Sill.", "multitasking")
check(note(inUse, pause: "busy") == "Another app is using the camera. Sill’s comes back when it’s done.", "busy")
check(note(inUse, pause: "background") == note(inUse) && note(inUse, pause: "scanner") == note(inUse), "Sill away or its scanner up: the Mac's word stands")
check(note(st("later")) == note(st("idle")), "a later state never captures, and its words are the switch's own")
check(C.row == "Share Camera" && C.beta == "Beta" && C.position == "Camera" && C.front == "Front" && C.back == "Back", "the row's words")
check(C.keySpoken(on: false, capturing: false, app: nil, mac: mac) == "Off" && C.keySpoken(on: true, capturing: false, app: "FaceTime", mac: mac) == "On",
      "Camera in the key row, its state spoken")
check(C.keySpoken(on: true, capturing: true, app: "FaceTime", mac: mac) == "On. FaceTime on Mac mini is using this camera."
      && C.keySpoken(on: true, capturing: true, app: nil, mac: mac) == "On. An app on Mac mini is using this camera.", "and who uses it while it runs")

// MARK: - The send budget

check(CameraPacing.minimumBudget == 16_384 && CameraPacing.budgetSeconds == 0.040, "16 KB, or 40 ms of what the link takes")
check(CameraPacing.budget(takenLastSecond: 0) == 16_384 && CameraPacing.budget(takenLastSecond: 1_000_000) == 40_000, "the budget")
do {
    var p = CameraPacing()
    check(p.encodes(fenced: false, unsent: 0, takenLastSecond: 0), "an empty link: encode")
    check(p.encodes(fenced: false, unsent: 16_384, takenLastSecond: 0), "at the budget: encode")
    check(!p.encodes(fenced: false, unsent: 16_385, takenLastSecond: 0) && p.skipped == 1, "over it: skipped before the encoder, counted")
    check(p.encodes(fenced: false, unsent: 30_000, takenLastSecond: 1_000_000), "a fast link's larger budget (40 KB)")
    check(!p.encodes(fenced: true, unsent: 0, takenLastSecond: 0) && p.skipped == 2, "a fence: skipped")
    check(!p.needsKeyframe, "a skip forces no keyframe (the encoder never made that frame)")
    check(p.sends(keyframe: false, fenced: false), "an encoded frame goes")
    check(!p.sends(keyframe: false, fenced: true) && p.dropped == 1 && p.needsKeyframe, "a fence after encoding: dropped, a keyframe next")
    check(!p.sends(keyframe: false, fenced: false) && p.dropped == 2, "never a frame that needs a dropped one")
    check(p.sends(keyframe: true, fenced: false) && !p.needsKeyframe, "the keyframe goes, and frames after it")
    check(p.sends(keyframe: false, fenced: false), "a P-frame again")
}

// The model: one TCP connection at `mbps`; pictures at 30 fps, each encoded only as CameraPacing allows, by an
// encoder at the stepped bitrate (a keyframe five P-frames' size: at the start and after a move); a tap every
// 0.37 s, which goes at once whatever is queued; a move's fence for 0.3 s at 20 s (its new epoch starts with a
// keyframe). Promised: a tap never waits behind more than the budget and one frame; nothing sent that needs a
// dropped frame; on a link with room for the stream, nothing skipped but around a keyframe; on any link, the
// picture keeps coming, and once the bitrate has stepped down a tap waits under 0.3 s.
struct Model { var worstTapMs = 0.0, worstLateTapMs = 0.0, boundExceeded = 0, sent = 0, skipped = 0, dropped = 0, brokenChain = 0 }
func model(mbps: Double, seconds: Double = 60) -> Model {
    let bytesPerMs = mbps * 1_000_000 / 8 / 1000
    var queue: [(bytes: Double, isTap: Bool, at: Double, bound: Double)] = []
    var pacing = CameraPacing()
    var step = P.BitrateStep(target: P.bitrate(width: 1280, height: 720, fps: 30, away: false, ceiling: nil), at: 0)
    var taken: [(t: Double, bytes: Double)] = []
    var m = Model()
    var forceKey = true, lostSinceKey = false, skippedThisSecond = false
    var nextPicture = 0.0, nextTap = 185.0, nextSecond = 1000.0
    var t = 0.0
    while t < seconds * 1000 {
        var room = bytesPerMs
        while room > 0, !queue.isEmpty {
            let take = min(room, queue[0].bytes)
            queue[0].bytes -= take; room -= take
            taken.append((t, take))
            if queue[0].bytes <= 0.0001 {
                let done = queue.removeFirst()
                if done.isTap {
                    let wait = t + 1 - done.at
                    m.worstTapMs = max(m.worstTapMs, wait)
                    if done.at > seconds * 1000 / 2 { m.worstLateTapMs = max(m.worstLateTapMs, wait) }
                    if wait > done.bound { m.boundExceeded += 1 }
                }
            }
        }
        if let first = taken.first, first.t < t - 1000 { taken.removeAll { $0.t < t - 1000 } }
        let unsent = Int(queue.reduce(0) { $0 + $1.bytes })
        let tookLastSecond = Int(taken.reduce(0) { $0 + $1.bytes })
        let fenced = t >= 20_000 && t < 20_300
        if t >= nextPicture {
            if pacing.encodes(fenced: fenced, unsent: unsent, takenLastSecond: tookLastSecond) {
                let pBytes = Double(step.current) / 8 / 30
                let key = forceKey
                if pacing.sends(keyframe: key, fenced: fenced) {
                    if lostSinceKey && !key { m.brokenChain += 1 }
                    if key { lostSinceKey = false }
                    queue.append((key ? pBytes * 5 : pBytes, false, t, 0)); m.sent += 1; forceKey = false
                } else {
                    m.dropped += 1; lostSinceKey = true; forceKey = true
                }
            } else {
                m.skipped += 1; skippedThisSecond = true
                if fenced { forceKey = true }      // the move's new epoch
            }
            nextPicture += 1000.0 / 30
        }
        if t >= nextTap {
            // Its bound: the budget it was sent under, one frame at the target's keyframe size, and itself.
            let maxFrame = Double(step.target) / 8 / 30 * 5
            queue.append((200, true, t, (Double(CameraPacing.budget(takenLastSecond: tookLastSecond)) + maxFrame + 200) / bytesPerMs + 2))
            nextTap += 370
        }
        if t >= nextSecond {
            step.second(dropped: skippedThisSecond, at: t / 1000); skippedThisSecond = false
            nextSecond += 1000
        }
        t += 1
    }
    m.skipped = pacing.skipped; m.dropped = pacing.dropped
    return m
}
for mbps in [1.0, 2, 5, 20, 100] {
    let m = model(mbps: mbps)
    print("model \(mbps) Mbit/s: \(m.sent) frames sent, \(m.skipped) skipped, \(m.dropped) dropped; a tap's worst wait \(Int(m.worstTapMs)) ms, \(Int(m.worstLateTapMs)) ms once settled")
    check(m.boundExceeded == 0, "\(mbps) Mbit/s: no tap waits past the budget and one frame (\(m.boundExceeded) did; worst \(Int(m.worstTapMs)) ms)")
    check(m.brokenChain == 0, "\(mbps) Mbit/s: nothing sent that needs a dropped frame")
    check(m.sent > 30 * 60 / 4, "\(mbps) Mbit/s: the picture keeps coming (\(m.sent) frames sent, \(m.skipped) skipped, \(m.dropped) dropped)")
    check(m.dropped <= 10, "\(mbps) Mbit/s: frames dropped only at the move's fence (\(m.dropped))")
    if mbps >= 5 { check(m.skipped <= 30, "\(mbps) Mbit/s: room for the stream, a picture skipped only around a keyframe or the fence (\(m.skipped))") }
    check(m.worstLateTapMs < 300, "\(mbps) Mbit/s: once the bitrate has settled, a tap waits under 0.3 s (\(Int(m.worstLateTapMs)) ms)")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
