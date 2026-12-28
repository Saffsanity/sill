import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
var passed = 0
var failures = 0

func check(_ ok: Bool, _ what: String) {
    if ok {
        passed += 1
        print("ok   \(what)")
    } else {
        failures += 1
        print("FAIL \(what)")
    }
}

func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) {
    check(a == b, "\(what): \(a)" + (a == b ? "" : " (want \(b))"))
}

// MARK: Constants

eq(HomePacing.maxInflight, 2, "steady-state inflight cap is 2 messages")
eq(HomePacing.backlogBudget, 262_144, "recovery keyframe backlog budget is 256 KB")
eq(HomePacing.holdCap, 524_288, "in-flight keyframe follower hold cap is 512 KB")
eq(HomePacing.backlogSlack, 131_072, "post-keyframe backlog slack is 128 KB")
eq(HomePacing.idleBytes, 32_768, "idle queue mark is 32 KB (above 100 home audio packets)")
eq(HomePacing.keyframeSpacing, 0.25, "the least time between two home requests is 0.25 s")
eq(HomePacing.inFlightKeyframeWait, 4.0, "sibling in-flight keyframe wait matches 4.0 s deadAfter")
eq(HomePacing.homeLate, 1.0, "the time cap at home: a frame waiting over 1 s is late")
eq(HomePacing.calmAfter, 2.0, "a device that lost nothing for 2 s keeps up")
eq(HomePacing.repeatSpacing, 2.0, "a device that keeps losing frames asks at most every 2 s")
eq(HomePacing.calmSpacing, 4.0, "beside a device that keeps up: 4 s, the encoder's own interval")
eq(HomePacing.quickRepeats, 1, "a one-off may ask once more at 0.25 s before the spacing applies")

// MARK: Requests spacing and sibling in-flight wait

do {
    var req = HomePacing.Requests()
    check(req.due(now: 0), "first keyframe request is immediately due")
    check(req.due(now: 0, besideCalm: true), "first keyframe request is due beside a calm device too")
    req.recordRequest(now: 10.0)
    check(!req.due(now: 10.249999, oneOff: true), "a one-off: not due just before 0.25 s")
    check(req.due(now: 10.25, oneOff: true), "a one-off: due at exact 0.25 s boundary")
    check(req.due(now: 10.25, besideCalm: true, oneOff: true), "a one-off: due at 0.25 s beside a calm device too")
    check(!req.due(now: 11.999999), "a repeated request: not due just before 2 s")
    check(req.due(now: 12.0), "a repeated request: due at exact 2 s")
    check(!req.due(now: 13.999999, besideCalm: true), "beside a calm device: not due just before 4 s")
    check(req.due(now: 14.0, besideCalm: true), "beside a calm device: due at exact 4 s since the last request and keyframe")

    req.recordKeyframe(now: 20.0)
    check(req.due(now: 20.5, otherHomeKeyframeInFlight: false),
          "a single or idle sibling never holds a repeated request 2 s after the last one")
    check(!req.due(now: 23.999999, besideCalm: true),
          "beside a calm device: not due within 4 s of the last keyframe of any kind")
    check(req.due(now: 24.0, besideCalm: true),
          "beside a calm device: due at exact 4 s since the last keyframe")
    check(!req.due(now: 23.999999, otherHomeKeyframeInFlight: true),
          "waits while another home client is still taking a keyframe (< 4.0 s)")
    check(!req.due(now: 23.999999, otherHomeKeyframeInFlight: true, oneOff: true),
          "a one-off too waits while another home client is still taking a keyframe")
    check(req.due(now: 24.0, otherHomeKeyframeInFlight: true),
          "stops waiting at exact 4.0 s so a stalled sibling never starves recovery")
}

// MARK: Who keeps up (calm), one-offs, and the losses decide records

do {
    var p = HomePacing()
    check(p.calm(now: 0) && p.lastLossAt == nil && !p.oneOff, "a new client keeps up, has lost nothing, owes no request")
    var needs = true, first = true
    _ = p.decide(isKeyframe: false, hasParameterSets: false, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                 inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true, now: 1)
    check(p.lastLossAt == nil && p.calm(now: 1), "the wait for the first keyframe is no loss")
    _ = p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                 inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true, now: 1)
    // A loss after keeping up: a one-off, whose first request is not spaced.
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 3, inflightFrames: 3, pendingBytes: 24_000, mayAskKeyframe: true, now: 10),
       .drop, "a delta at inflight == 3 is dropped")
    check(p.oneOff && p.lastLossAt == 10, "a loss after keeping up is a one-off, its time recorded")
    check(!p.calm(now: 11.999999) && p.calm(now: 12), "it keeps up again 2 s after its last loss, not before")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 30_000, mayAskKeyframe: true, now: 10.1),
       .waitKey(countWithheld: true, askKeyframe: false), "the next delta is withheld while its queue drains")
    check(p.oneOff && p.lastLossAt == 10.1, "a withheld frame is a loss too; still a one-off, no request made yet")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true, now: 10.2),
       .waitKey(countWithheld: true, askKeyframe: true), "drained: it asks")
    check(!p.oneOff, "the request made, it owes no first request any more")
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: false, now: 10.25),
       .send(sendParameterSets: true), "its keyframe goes")
    // A loss soon after: not a one-off.
    _ = p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                 inflight: 3, inflightFrames: 3, pendingBytes: 24_000, mayAskKeyframe: true, now: 11)
    check(needs && !p.oneOff && p.lastLossAt == 11, "a loss within 2 s of the last is no one-off: its requests are spaced")
    // A recovery keyframe withheld (its queue not drained) is a loss.
    _ = p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                 inflight: 1, inflightFrames: 1, pendingBytes: 30_000, mayAskKeyframe: true, now: 11.5)
    check(needs && p.lastLossAt == 11.5, "a recovery keyframe withheld counts as a loss")
    // The keyframe that ends a one-off's wait clears it, as the sweep's request does.
    var q = HomePacing(); var n2 = false, f2 = false
    _ = q.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &n2, awaitingFirstKeyframe: &f2,
                 inflight: 3, inflightFrames: 3, pendingBytes: 24_000, mayAskKeyframe: false, now: 50)
    check(q.oneOff, "a one-off owed")
    _ = q.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &n2, awaitingFirstKeyframe: &f2,
                 inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: false, now: 50.5)
    check(!n2 && !q.oneOff, "the keyframe that ends its wait clears the one-off (the encoder's own came first)")
    _ = q.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &n2, awaitingFirstKeyframe: &f2,
                 inflight: 3, inflightFrames: 3, pendingBytes: 24_000, mayAskKeyframe: false, now: 60)
    check(q.oneOff, "another one-off 9.5 s later")
    q.requested()
    check(!q.oneOff, "the sweep's request clears it")
    // A keyframe without parameter sets while synchronized is a loss like a drop.
    var r = HomePacing(); var n3 = false, f3 = false
    _ = r.decide(isKeyframe: true, hasParameterSets: false, needsKeyframe: &n3, awaitingFirstKeyframe: &f3,
                 inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: false, now: 70)
    check(n3 && r.oneOff && r.lastLossAt == 70, "a keyframe without parameter sets starts a one-off wait")
}

// MARK: The quick repeat: the keyframe asked for after a pause, lost behind what the path still holds

do {
    var p = HomePacing(); var needs = false, first = false
    func frame(_ key: Bool, _ inflight: Int, _ pending: Int, _ mayAsk: Bool, _ t: Double) -> HomePacing.Decision {
        p.decide(isKeyframe: key, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                 inflight: inflight, inflightFrames: inflight, pendingBytes: pending, mayAskKeyframe: mayAsk, now: t)
    }
    check(!p.asksSoon && p.quickLeft == 0, "a new client owes no request and has no quick repeat")
    eq(frame(false, 3, 400_000, true, 20), .drop, "a pause: a delta at inflight == 3 is dropped")
    check(p.oneOff && p.quickLeft == 1 && p.asksSoon, "a loss after keeping up: a one-off, with one quick repeat")
    eq(frame(false, 0, 0, true, 20.2), .waitKey(countWithheld: true, askKeyframe: true), "drained: it asks")
    check(!p.oneOff && p.quickLeft == 1 && p.asksSoon,
          "its first request made: the quick repeat kept, in case that keyframe does not get through")
    eq(frame(true, 0, 0, false, 20.21), .send(sendParameterSets: true), "its keyframe goes")
    p.keyframeSent(bytes: 2_000_000)
    check(!needs && p.quickLeft == 1, "the keyframe that ends its wait keeps the quick repeat: its followers may be lost yet")
    eq(frame(false, 5, 2_600_000, true, 20.25), .drop, "the path still full from the pause: a follower past the hold cap")
    check(needs && !p.oneOff && p.asksSoon,
          "a follower lost 50 ms after its last loss: no one-off, but it may ask again at 0.25 s")
    p.keyframeTaken(bytes: 2_000_000, pendingBytes: 0)
    var req = HomePacing.Requests(); req.recordRequest(now: 20.2)
    check(!req.due(now: 20.449, oneOff: p.asksSoon) && req.due(now: 20.45, oneOff: p.asksSoon),
          "its repeat due 0.25 s after its first request, not 2 s")
    eq(frame(false, 0, 0, true, 20.45), .waitKey(countWithheld: true, askKeyframe: true), "drained: it asks again")
    check(p.quickLeft == 0 && !p.asksSoon, "the quick repeat spent: its next request waits out repeatSpacing")
    eq(frame(true, 0, 0, false, 20.46), .send(sendParameterSets: true), "the second keyframe goes")
    p.keyframeSent(bytes: 2_000_000)
    eq(frame(false, 5, 2_600_000, true, 20.5), .drop, "and is lost behind the path too")
    check(!p.asksSoon && p.quickLeft == 0, "a further loss before it keeps up again brings no new quick repeat")
    p.keyframeTaken(bytes: 2_000_000, pendingBytes: 0)
    eq(frame(true, 0, 0, false, 21), .send(sendParameterSets: true), "a keyframe ends that wait")
    p.keyframeTaken(bytes: 2_000_000, pendingBytes: 0)
    eq(frame(false, 3, 400_000, true, 23.5), .drop, "the next pause, 3 s after its last loss")
    check(p.oneOff && p.quickLeft == 1, "kept up for 2 s: the next loss brings a one-off and a quick repeat again")
    // The sweep's requests spend them the same way.
    var s = HomePacing(); var n = false, f = false
    _ = s.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &n, awaitingFirstKeyframe: &f,
                 inflight: 3, inflightFrames: 3, pendingBytes: 24_000, mayAskKeyframe: false, now: 5)
    s.requested()
    check(!s.oneOff && s.asksSoon, "the sweep's first request spends the one-off, not the quick repeat")
    s.requested()
    check(!s.asksSoon && s.quickLeft == 0, "the sweep's second request spends the quick repeat")
}

// MARK: The time cap: a frame dropped once the oldest frame not taken has waited past 1 s

do {
    var p = HomePacing()
    var needs = false, first = false
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 31_000, mayAskKeyframe: true, now: 5, lateWait: 1.0),
       .send(sendParameterSets: false), "a delta behind a frame waiting exactly 1 s goes")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 31_000, mayAskKeyframe: true, now: 5, lateWait: 1.000001),
       .drop, "a delta behind a frame waiting just over 1 s is dropped, however short the queue")
    check(needs && p.oneOff && p.lastLossAt == 5, "a late frame is a loss like any other: it waits for a keyframe, a one-off")
    // A periodic keyframe late too.
    p = HomePacing(); needs = false
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 31_000, mayAskKeyframe: true, now: 6, lateWait: 1.5),
       .drop, "the encoder's own keyframe behind a late frame is dropped too")
    // While a keyframe is still being taken the cap waits: its followers are held by holdCap alone.
    p = HomePacing(); needs = false
    p.keyframeSent(bytes: 2_500_000)
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 40, inflightFrames: 40, pendingBytes: 2_500_000 + 300_000, mayAskKeyframe: true, now: 7, lateWait: 1.4),
       .send(sendParameterSets: false), "a follower of a Retina keyframe still being taken 1.4 s goes (the hotspot's case)")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 80, inflightFrames: 80, pendingBytes: 2_500_000 + 524_289, mayAskKeyframe: true, now: 7.1, lateWait: 1.5),
       .drop, "…up to holdCap, as before")
    // Taken: the floor's wave, and the cap counted from the keyframe's taking (the caller's lateWait).
    p = HomePacing(); needs = false
    p.keyframeSent(bytes: 1_000_000)
    p.keyframeTaken(bytes: 1_000_000, pendingBytes: 300_000)
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 10, inflightFrames: 10, pendingBytes: 300_000, mayAskKeyframe: true, now: 8, lateWait: 0.3),
       .send(sendParameterSets: false), "the wave behind a keyframe just taken goes while it is not late")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 10, inflightFrames: 10, pendingBytes: 280_000, mayAskKeyframe: true, now: 9, lateWait: 1.2),
       .drop, "the same wave late is dropped, though the floor and slack would pass it")
    // A first keyframe, and a recovery keyframe onto a drained queue, are never late.
    p = HomePacing(); needs = true; first = true
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 200, inflightFrames: 3, pendingBytes: 1_200_000, mayAskKeyframe: true, now: 10, lateWait: 3),
       .send(sendParameterSets: true), "a restarted stream's first keyframe goes whatever waits, late or not")
    p = HomePacing(); needs = true; first = false
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 0, pendingBytes: 2_000, mayAskKeyframe: true, now: 11, lateWait: 0),
       .send(sendParameterSets: true), "a recovery keyframe onto a drained queue goes")
}

// MARK: A periodic keyframe and a thumbnail pass (11 messages at once)

do {
    var p = HomePacing()
    var needs = false, first = false
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 13, inflightFrames: 2, pendingBytes: 88_000 + 62_000, mayAskKeyframe: true, now: 1),
       .send(sendParameterSets: true), "the encoder's own keyframe goes behind a thumbnail pass and two frames")
    check(!needs, "and nothing is lost")
    p = HomePacing()
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 14, inflightFrames: 3, pendingBytes: 88_000 + 93_000, mayAskKeyframe: true, now: 2),
       .drop, "behind three frames it is dropped, as before")
    p = HomePacing(); needs = false
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 30, inflightFrames: 0, pendingBytes: 262_145, mayAskKeyframe: true, now: 3),
       .drop, "behind more than 256 KB of anything it is dropped, as before")
    p = HomePacing(); needs = false
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 13, inflightFrames: 2, pendingBytes: 88_000 + 62_000, mayAskKeyframe: true, now: 4),
       .drop, "a delta during a thumbnail pass is still dropped by the message rule (main's, unchanged)")
}

// MARK: Beside a device that keeps up: the slow one's requests 4 s apart and 4 s after any keyframe

/// One slow home device for 60 s at 60 fps: it loses the first delta, then waits for a keyframe for good (every keyframe
/// comes while its queue holds a frame, so each is withheld), drained whenever a delta comes, so it asks whenever a
/// request is due. The encoder makes a keyframe the frame after a request, and its own every `gopFrames`.
func slowDevice(besideCalm: Bool, gopFrames: Int) -> (requests: [Double], keyframes: [Double]) {
    var req = HomePacing.Requests()
    var slow = HomePacing(); var needs = false, first = false
    var requests: [Double] = [], keyframes: [Double] = []
    for i in 0..<3_600 {
        let t = Double(i) / 60
        let asked = requests.last.map { t > $0 && t - $0 < 0.02 } ?? false
        let key = i % gopFrames == 0 || asked
        if key { req.recordKeyframe(now: t); keyframes.append(t) }
        let mayAsk = req.due(now: t, besideCalm: besideCalm, oneOff: slow.asksSoon)
        let d = slow.decide(isKeyframe: key, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                            inflight: key ? 1 : (needs ? 0 : 3), inflightFrames: key ? 1 : (needs ? 0 : 3),
                            pendingBytes: key ? 40_000 : 0, mayAskKeyframe: mayAsk, now: t)
        if case .waitKey(_, true) = d { req.recordRequest(now: t); requests.append(t) }
    }
    return (requests, keyframes)
}

do {
    for gop in [240, 480] {
        let (requests, keyframes) = slowDevice(besideCalm: true, gopFrames: gop)
        // Its one-off's first request, then its quick repeat 0.25 s later (the keyframe it asked for was withheld).
        let quick = requests.count >= 2 && requests[1] - requests[0] >= 0.25 - 1e-9 && requests[1] - requests[0] < 0.27
        let gaps = zip(requests.dropFirst(), requests.dropFirst(2)).map { $1 - $0 }
        let afterKey = requests.dropFirst(2).map { r in r - (keyframes.last(where: { $0 < r }) ?? -100) }
        check(quick && gaps.allSatisfy { $0 >= 4 - 1e-9 } && afterKey.allSatisfy { $0 >= 4 - 1e-9 },
              "beside a calm device (the encoder's own keyframe every \(gop / 60) s), after its one-off and quick repeat the "
              + "slow one's requests come 4 s apart and 4 s after any keyframe (\(requests.count) in 60 s)")
        check(Double(keyframes.count - 2) / 60 <= 0.25 + 1e-9 || gop == 480,
              "with the encoder's own every 4 s, the calm device gets only those, and two for the slow one's one-off "
              + "(\(keyframes.count) in 60 s)")
        if gop == 480 {
            check(requests.count >= 8 && Double(keyframes.count) / 60 <= 0.5 + 1e-9,
                  "with the encoder's own every 8 s the slow one brings keyframes forward, at most one in any 4 s after another "
                  + "(\(requests.count) requests, \(keyframes.count) keyframes in 60 s)")
        }
    }
    let (alone, _) = slowDevice(besideCalm: false, gopFrames: 240)
    let gaps = zip(alone.dropFirst(), alone.dropFirst(2)).map { $1 - $0 }
    check(alone.count >= 25 && alone[1] - alone[0] >= 0.25 - 1e-9 && alone[1] - alone[0] < 0.27 && gaps.allSatisfy { $0 >= 2 - 1e-9 },
          "alone, after its one-off and quick repeat, the slow one asks again every 2 s, whatever the encoder's own did "
          + "(\(alone.count) requests in 60 s)")
}

// MARK: First keyframe and pre-keyframe accounting

do {
    var p = HomePacing()
    var needs = true
    var first = true
    eq(p.decide(isKeyframe: false, hasParameterSets: false, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true),
       .waitKey(countWithheld: false, askKeyframe: false),
       "delta before first keyframe neither counts as withheld nor asks")
    check(needs && first, "still awaiting first keyframe after skipped delta")

    eq(p.decide(isKeyframe: true, hasParameterSets: false, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true),
       .waitKey(countWithheld: false, askKeyframe: false),
       "first keyframe without parameter sets waits without counting")

    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 230, inflightFrames: 1, pendingBytes: 1_400_000, mayAskKeyframe: false),
       .send(sendParameterSets: true),
       "first keyframe bypasses connect catalog burst and pairs parameter sets")
    check(!needs && !first, "first keyframe clears needsKeyframe and awaitingFirstKeyframe")
}

// MARK: Steady-state 2-message bound, audio-safe idle threshold, and retry if unanswered

do {
    var p = HomePacing()
    var needs = true, first = true
    _ = p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                 inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true)

    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 2, inflightFrames: 2, pendingBytes: 16_000, mayAskKeyframe: true),
       .send(sendParameterSets: false),
       "delta at inflight == 2 is sent without parameter sets")

    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 3, inflightFrames: 3, pendingBytes: 24_000, mayAskKeyframe: true),
       .drop,
       "delta at inflight == 3 is dropped without immediate keyframe request")
    check(needs && !first, "drop sets needsKeyframe while keeping awaitingFirstKeyframe false")

    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 8_000, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: false),
       "delta while inflightFrames == 1 waits without asking")

    // Exact 32 KB literal boundaries (and 95 home audio packets = 18,050 B <= 32,768 B).
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 32_769, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: false),
       "delta at 32,769 B (idleBytes + 1) waits without asking")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 18_050, mayAskKeyframe: false),
       .waitKey(countWithheld: true, askKeyframe: false),
       "delta with 95 audio packets (18,050 B) waits while spacing is not due")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 32_768, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: true),
       "delta at exact 32,768 B with inflightFrames == 0 asks")

    // If the encoder drops/refuses the forced keyframe, once spacing is due again (mayAskKeyframe: true)
    // the client asks again rather than staying stale forever.
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 18_050, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: true),
       "unanswered request retries once spacing is due again")
}

// MARK: Recovery and periodic keyframe admission boundaries (fixed byte literals)

do {
    var p = HomePacing()
    var needs = true, first = false

    eq(p.decide(isKeyframe: true, hasParameterSets: false, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: false),
       "recovery keyframe without parameter sets counts as withheld")

    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 8_000, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: false),
       "recovery keyframe rejected while an old frame is still unacked")

    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 0, pendingBytes: 262_145, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: false),
       "recovery keyframe rejected at 262,145 B (backlogBudget + 1)")

    p.keyframeSent(bytes: 100_000)
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 0, pendingBytes: 100_000, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: false),
       "recovery keyframe rejected while a keyframe is still in flight")
    p.keyframeTaken(bytes: 100_000, pendingBytes: 0)

    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 11, inflightFrames: 0, pendingBytes: 262_144, mayAskKeyframe: true),
       .send(sendParameterSets: true),
       "recovery keyframe accepted at exact 262,144 B with 11 non-frame thumbnails in flight")
    check(!needs, "accepted recovery keyframe clears needsKeyframe")

    // Periodic keyframe on a synchronized client (`needs == false`) with 2 thumbnails in flight:
    // because parameter sets are paired (`sendParameterSets: true`) rather than sent ahead, inflight == 2 passes!
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 2, inflightFrames: 0, pendingBytes: 262_144, mayAskKeyframe: true),
       .send(sendParameterSets: true),
       "periodic keyframe at inflight == 2 and exact 262,144 B sends with paired parameter sets")

    eq(p.decide(isKeyframe: true, hasParameterSets: false, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true),
       .waitKey(countWithheld: true, askKeyframe: false),
       "keyframe without parameter sets while synchronized transitions cleanly to waitKey")
    check(needs, "missing parameter sets marks needsKeyframe")
}

// MARK: Still-window recovery on sweep (including 95 audio packets and unanswered retry)

do {
    let p = HomePacing()
    check(!p.canAskOnSweep(needsKeyframe: false, awaitingFirstKeyframe: false, inflightFrames: 0, pendingBytes: 0),
          "sweep never asks when needsKeyframe is false")
    check(!p.canAskOnSweep(needsKeyframe: true, awaitingFirstKeyframe: true, inflightFrames: 0, pendingBytes: 0),
          "sweep never asks while awaitingFirstKeyframe")
    check(!p.canAskOnSweep(needsKeyframe: true, awaitingFirstKeyframe: false, inflightFrames: 1, pendingBytes: 0),
          "sweep waits for inflightFrames == 0")
    check(!p.canAskOnSweep(needsKeyframe: true, awaitingFirstKeyframe: false, inflightFrames: 0, pendingBytes: 32_769),
          "sweep waits at 32,769 B")
    check(p.canAskOnSweep(needsKeyframe: true, awaitingFirstKeyframe: false, inflightFrames: 0, pendingBytes: 32_768),
          "sweep asks at exact 32,768 B")
    check(p.canAskOnSweep(needsKeyframe: true, awaitingFirstKeyframe: false, inflightFrames: 0, pendingBytes: 18_050),
          "sweep asks even with 95 home audio packets (18,050 B) in flight")
}

// MARK: In-flight keyframe wave, non-stacking (< 256 KB), stream restart, and bytesTaken floor reset

do {
    var p = HomePacing()
    var needs = false, first = false
    p.keyframeSent(bytes: 1_500_000)

    // Exact 512 KB literal boundary (524,288 vs 524,289).
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 18, inflightFrames: 18, pendingBytes: 1_500_000 + 524_288, mayAskKeyframe: true),
       .send(sendParameterSets: false),
       "follower delta at exact 524,288 B behind in-flight keyframe is sent")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 19, inflightFrames: 19, pendingBytes: 1_500_000 + 524_289, mayAskKeyframe: true),
       .drop,
       "follower delta at 524,289 B behind in-flight keyframe is dropped")

    // Non-stacking with a small 120 KB in-flight keyframe (below 256 KB budget and inflight == 1 <= 2),
    // proving `keyframesInFlight > 0` itself blocks stacking!
    p = HomePacing(); needs = false; first = false
    p.keyframeSent(bytes: 120_000)
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 120_000, mayAskKeyframe: true),
       .drop,
       "second non-first 120 KB keyframe is never stacked onto an in-flight keyframe")

    // Stream restart while 120 KB keyframe from old stream is still in flight:
    // new stream's first keyframe (200 KB) passes; taking the first of the two must NOT set backlogFloor
    // (behavioral check: once the second also finishes at 0 B, backlogFloor must be 0, not stale!).
    needs = true; first = true
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 1, inflightFrames: 1, pendingBytes: 120_000, mayAskKeyframe: true),
       .send(sendParameterSets: true),
       "restarted stream's first keyframe passes while previous stream's keyframe is still in flight")
    p.keyframeSent(bytes: 200_000)
    // Suppose old 120 KB keyframe completes while 280 KB (new 200 KB keyframe + 80 KB deltas) remains:
    p.keyframeTaken(bytes: 120_000, pendingBytes: 280_000)
    eq(p.backlogFloor, 0, "backlogFloor stays 0 while second keyframe remains in flight")
    // Now second keyframe completes with 0 B remaining, then 3 thumbnails (24 KB) arrive before next frame:
    // if backlogFloor had been set to 280 KB on the first completion, this delta at inflight == 3 would wrongly pass!
    p.keyframeTaken(bytes: 200_000, pendingBytes: 0)
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 3, inflightFrames: 0, pendingBytes: 24_000, mayAskKeyframe: true),
       .drop,
       "behavioral check: earlier keyframe completion did not leave stale backlogFloor")

    // Exact 128 KB (131,072 B) backlogSlack boundaries after keyframe completion:
    p = HomePacing(); needs = false; first = false
    p.keyframeSent(bytes: 500_000)
    p.keyframeTaken(bytes: 500_000, pendingBytes: 300_000)
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 15, inflightFrames: 15, pendingBytes: 300_000 + 131_072, mayAskKeyframe: true),
       .send(sendParameterSets: false),
       "delta at exact backlogFloor + 131,072 B passes while wave drains")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 10, inflightFrames: 10, pendingBytes: 200_000, mayAskKeyframe: true),
       .send(sendParameterSets: false),
       "shrinking wave passes")
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 11, inflightFrames: 11, pendingBytes: 200_000 + 131_073, mayAskKeyframe: true),
       .drop,
       "growing backlog at backlogFloor + 131,073 B drops")

    // Non-first keyframe is NOT exempted by backlogFloor > 0, and fails above 262,144 B even at inflight <= 2.
    p = HomePacing(); needs = false; first = false
    p.keyframeSent(bytes: 500_000)
    p.keyframeTaken(bytes: 500_000, pendingBytes: 200_000)
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 3, inflightFrames: 3, pendingBytes: 200_000, mayAskKeyframe: true),
       .drop,
       "non-first keyframe at inflight == 3 drops even when backlogFloor > 0")
    p = HomePacing(); needs = false; first = false
    eq(p.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 2, inflightFrames: 0, pendingBytes: 262_145, mayAskKeyframe: true),
       .drop,
       "non-first keyframe at 262,145 B drops even when inflight == 2")

    // Queue empties completely between video frames (`bytesTaken(pendingBytes: 0)`), then 3 thumbnails
    // (24 KB) arrive before the next delta: steady-state `inflight > 2` MUST drop immediately!
    p = HomePacing(); needs = false; first = false
    p.keyframeSent(bytes: 400_000)
    p.keyframeTaken(bytes: 400_000, pendingBytes: 24_000)
    p.bytesTaken(pendingBytes: 0)
    eq(p.decide(isKeyframe: false, hasParameterSets: true, needsKeyframe: &needs, awaitingFirstKeyframe: &first,
                inflight: 3, inflightFrames: 0, pendingBytes: 24_000, mayAskKeyframe: true),
       .drop,
       "bytesTaken(0) between frames zeroes backlogFloor so fresh thumbnails + stall drop at inflight == 3")
}

// MARK: Two slow home clients on a still window converge without ping-ponging

do {
    final class ClientSim {
        var pacing = HomePacing()
        var needs = false
        var first = false
        var inflight = 0
        var inflightFrames = 0
        var pendingBytes = 0
        var keyFinishAt: Double?
        init(needs: Bool = false, inflight: Int = 0, inflightFrames: Int = 0, pendingBytes: Int = 0) {
            self.needs = needs
            self.inflight = inflight
            self.inflightFrames = inflightFrames
            self.pendingBytes = pendingBytes
        }
    }
    // At t = 0, final repaint is encoded as a keyframe (takes 3.5 s on each client, just under 4 s deadAfter).
    // Client 0 accepts it; Client 1 has 1 older delta until t = 0.2 s so Client 1 withholds it.
    let clients = [
        ClientSim(),
        ClientSim(needs: true, inflight: 1, inflightFrames: 1, pendingBytes: 8_000),
    ]
    var req = HomePacing.Requests()
    req.recordKeyframe(now: 0.0)
    _ = clients[0].pacing.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &clients[0].needs, awaitingFirstKeyframe: &clients[0].first,
                                 inflight: 0, inflightFrames: 0, pendingBytes: 0, mayAskKeyframe: true)
    clients[0].pacing.keyframeSent(bytes: 1_500_000)
    clients[0].inflight = 2; clients[0].inflightFrames = 1; clients[0].pendingBytes = 1_500_086; clients[0].keyFinishAt = 3.5

    _ = clients[1].pacing.decide(isKeyframe: true, hasParameterSets: true, needsKeyframe: &clients[1].needs, awaitingFirstKeyframe: &clients[1].first,
                                 inflight: clients[1].inflight, inflightFrames: clients[1].inflightFrames, pendingBytes: clients[1].pendingBytes, mayAskKeyframe: true)
    // At t = 0.2 s, Client 1's old delta finishes draining.
    clients[1].inflight = 0; clients[1].inflightFrames = 0; clients[1].pendingBytes = 0; clients[1].pacing.bytesTaken(pendingBytes: 0)

    var sweepRequests = 0
    for sec in 1...20 {
        let t = Double(sec)
        for i in clients.indices {
            if let fin = clients[i].keyFinishAt, fin <= t {
                clients[i].keyFinishAt = nil
                clients[i].inflight = 0; clients[i].inflightFrames = 0; clients[i].pendingBytes = 0
                clients[i].pacing.bytesTaken(pendingBytes: 0)
                clients[i].pacing.keyframeTaken(bytes: 1_500_000, pendingBytes: 0)
            }
        }
        let otherInFlight = clients.contains { $0.pacing.keyframesInFlight > 0 }
        let waiting = clients.contains {
            $0.pacing.canAskOnSweep(needsKeyframe: $0.needs, awaitingFirstKeyframe: $0.first,
                                    inflightFrames: $0.inflightFrames, pendingBytes: $0.pendingBytes)
        }
        if waiting, req.due(now: t, otherHomeKeyframeInFlight: otherInFlight) {
            req.recordRequest(now: t)
            sweepRequests += 1
            let kt = t + 0.05
            req.recordKeyframe(now: kt)
            for i in clients.indices {
                if case .send = clients[i].pacing.decide(
                    isKeyframe: true, hasParameterSets: true,
                    needsKeyframe: &clients[i].needs, awaitingFirstKeyframe: &clients[i].first,
                    inflight: clients[i].inflight, inflightFrames: clients[i].inflightFrames,
                    pendingBytes: clients[i].pendingBytes, mayAskKeyframe: false
                ) {
                    clients[i].pacing.keyframeSent(bytes: 1_500_000)
                    clients[i].inflight = 2; clients[i].inflightFrames = 1
                    clients[i].pendingBytes = 1_500_086; clients[i].keyFinishAt = kt + 3.5
                }
            }
        }
    }
    eq(sweepRequests, 1, "two slow home clients on a still window request only 1 recovery keyframe across 20 sweeps")
    check(!clients[0].needs && !clients[1].needs, "both home clients converge on the still window's picture")
}

// MARK: Personal Hotspot livelock reproduction (Sill.log 2026-11-25 17:48 and 17:49)

struct LinkSim {
    struct Item {
        var remaining: Int
        var total: Int
        var isFrame: Bool
        var isKeyframe: Bool
    }
    var queue: [Item] = []
    var inflight = 0
    var inflightFrames = 0
    var pendingBytes = 0

    mutating func enqueue(bytes: Int, isFrame: Bool, isKeyframe: Bool = false) {
        queue.append(Item(remaining: bytes, total: bytes, isFrame: isFrame, isKeyframe: isKeyframe))
        inflight += 1
        if isFrame { inflightFrames += 1 }
        pendingBytes += bytes
    }

    mutating func drain(bytes budget: Int, onDone: (_ total: Int, _ isKeyframe: Bool, _ pending: Int) -> Void) {
        var left = budget
        while left > 0, !queue.isEmpty {
            let take = min(left, queue[0].remaining)
            queue[0].remaining -= take
            left -= take
            if queue[0].remaining == 0 {
                let done = queue.removeFirst()
                inflight -= 1
                pendingBytes -= done.total
                if done.isFrame { inflightFrames -= 1 }
                onDone(done.total, done.isKeyframe, pendingBytes)
            }
        }
    }
}

func simulateHotspot(useNewPacing: Bool) -> (keyframesSent: Int, maxPendingBytes: Int, steadyFPS: Int, steadyDrops: Int) {
    var link = LinkSim()
    for _ in 0..<192 { link.enqueue(bytes: 6_000, isFrame: false) }

    var needs = true, first = true
    var pacing = HomePacing()
    var requests = HomePacing.Requests()
    var forcedNext = true
    var sinceKey = 0
    var keyframesSent = 0
    var maxPending = link.pendingBytes
    var steadySent = 0
    var steadyDrops = 0

    let fps = 60
    let dt = 1.0 / Double(fps)
    for step in 0..<(8 * fps) {
        let t = Double(step) * dt
        let stalled = (t >= 3.0 && t < 3.2)
        link.drain(bytes: stalled ? 0 : Int(2_500_000.0 * dt)) { bytes, isKey, pending in
            pacing.bytesTaken(pendingBytes: pending)
            if isKey { pacing.keyframeTaken(bytes: bytes, pendingBytes: pending) }
        }

        let isKey = forcedNext || sinceKey >= fps * 4
        if isKey { forcedNext = false; sinceKey = 0 } else { sinceKey += 1 }
        let frameBytes = isKey ? 120_000 : 8_000

        if !useNewPacing {
            if isKey { link.enqueue(bytes: 86, isFrame: false) }
            if needs {
                if isKey {
                    link.enqueue(bytes: 86, isFrame: false)
                    link.enqueue(bytes: frameBytes, isFrame: true)
                    needs = false; first = false
                    keyframesSent += 1
                    if t >= 4.0 { steadySent += 1 }
                }
            } else if link.inflight > 2 && !isKey {
                needs = true
                forcedNext = true
                if t >= 4.0 { steadyDrops += 1 }
            } else {
                link.enqueue(bytes: frameBytes, isFrame: true)
                if isKey { keyframesSent += 1 }
                if t >= 4.0 { steadySent += 1 }
            }
        } else {
            if isKey { requests.recordKeyframe(now: t) }
            let mayAsk = requests.due(now: t, oneOff: pacing.asksSoon)
            switch pacing.decide(
                isKeyframe: isKey,
                hasParameterSets: true,
                needsKeyframe: &needs,
                awaitingFirstKeyframe: &first,
                inflight: link.inflight,
                inflightFrames: link.inflightFrames,
                pendingBytes: link.pendingBytes,
                mayAskKeyframe: mayAsk,
                now: t
            ) {
            case .waitKey(_, let ask):
                if ask { requests.recordRequest(now: t); forcedNext = true }
            case .drop:
                if t >= 4.0 { steadyDrops += 1 }
            case .send(let sendPS):
                if sendPS { link.enqueue(bytes: 86, isFrame: false) }
                if isKey { pacing.keyframeSent(bytes: frameBytes); keyframesSent += 1 }
                link.enqueue(bytes: frameBytes, isFrame: true, isKeyframe: isKey)
                if t >= 4.0 { steadySent += 1 }
            }
        }
        maxPending = max(maxPending, link.pendingBytes)
    }
    return (keyframesSent, maxPending, steadySent / 4, steadyDrops)
}

do {
    let oldRun = simulateHotspot(useNewPacing: false)
    let newRun = simulateHotspot(useNewPacing: true)
    check(oldRun.keyframesSent > 150 && oldRun.steadyDrops > 80 && oldRun.maxPendingBytes > 3_000_000,
          "legacy Home rule enters 28-keyframes/s livelock (\(oldRun.keyframesSent) keys, \(oldRun.maxPendingBytes) B max, \(oldRun.steadyDrops) steady drops)")
    check(newRun.keyframesSent <= 6 && newRun.steadyDrops == 0 && newRun.steadyFPS == 60 && newRun.maxPendingBytes < 1_500_000,
          "HomePacing recovers cleanly to 60 fps and 0 steady drops (\(newRun.keyframesSent) keys, \(newRun.maxPendingBytes) B max)")
}

// MARK: Reference model across 20,000 seeded random runs

struct SplitMix64 {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
    mutating func int(_ upper: Int) -> Int { Int(next() % UInt64(upper)) }
    mutating func chance(_ num: Int, _ den: Int) -> Bool { int(den) < num }
}

struct RefModel {
    var inFlight = 0
    var inFlightBytes = 0
    var floor = 0

    mutating func decide(isKey: Bool, hasPS: Bool, needs: inout Bool, first: inout Bool,
                         inflight: Int, frames: Int, pending: Int, mayAsk: Bool) -> HomePacing.Decision {
        floor = min(floor, max(0, pending))
        if needs {
            if !isKey {
                let count = !first
                let ask = !first && frames == 0 && pending <= 32 * 1024 && mayAsk
                return .waitKey(countWithheld: count, askKeyframe: ask)
            }
            if !hasPS { return .waitKey(countWithheld: !first, askKeyframe: false) }
            if first || (inFlight == 0 && frames == 0 && pending <= 256 * 1024) {
                needs = false; first = false
                return .send(sendParameterSets: true)
            }
            return .waitKey(countWithheld: true, askKeyframe: false)
        }
        if isKey && !hasPS {
            needs = true
            return .waitKey(countWithheld: true, askKeyframe: false)
        }
        let drop: Bool
        if isKey {
            drop = inFlight > 0 || frames > 2 || pending > 256 * 1024
        } else if inFlight > 0 {
            drop = pending - inFlightBytes > 512 * 1024
        } else {
            drop = inflight > 2 && (floor == 0 || pending > floor + 128 * 1024)
        }
        if drop { needs = true; return .drop }
        return .send(sendParameterSets: isKey)
    }
}

do {
    var rng = SplitMix64(state: 0x5111_2026_1126)
    var mismatches = 0
    var invariantViolations = 0
    for _ in 0..<20_000 {
        var real = HomePacing()
        var ref = RefModel()
        var req = HomePacing.Requests()
        var needsReal = true, firstReal = true
        var needsRef = true, firstRef = true
        var hasPS = false
        var now = 0.0
        var activeKeys: [Int] = []
        var frames = 0
        var nonFrameMsgs = 0
        var pending = 0

        for _ in 0..<40 {
            now += Double(rng.int(350)) / 1000.0
            let op = rng.int(10)
            if op == 0 {
                if !activeKeys.isEmpty, rng.chance(1, 2) {
                    let i = rng.int(activeKeys.count)
                    let bytes = activeKeys.remove(at: i)
                    pending = max(0, pending - bytes)
                    frames = max(0, frames - 1)
                    real.bytesTaken(pendingBytes: pending)
                    real.keyframeTaken(bytes: bytes, pendingBytes: pending)
                    ref.floor = min(ref.floor, max(0, pending))
                    ref.inFlight -= 1
                    ref.inFlightBytes = max(0, ref.inFlightBytes - bytes)
                    if ref.inFlight == 0 { ref.floor = max(0, pending) }
                } else {
                    frames = max(0, frames - rng.int(3))
                    nonFrameMsgs = max(0, nonFrameMsgs - rng.int(5))
                    pending = (frames == 0 && nonFrameMsgs == 0) ? 0 : max(0, pending - rng.int(200_000))
                    real.bytesTaken(pendingBytes: pending)
                    ref.floor = min(ref.floor, max(0, pending))
                }
            } else if op == 1 {
                let otherInFlight = rng.chance(1, 4)
                let sReal = real.canAskOnSweep(needsKeyframe: needsReal, awaitingFirstKeyframe: firstReal,
                                               inflightFrames: frames, pendingBytes: pending)
                let sRef = needsRef && !firstRef && frames == 0 && pending <= 32 * 1024
                if sReal != sRef { mismatches += 1 }
                if sReal, req.due(now: now, otherHomeKeyframeInFlight: otherInFlight) {
                    req.recordRequest(now: now)
                }
            } else if op == 2 {
                needsReal = true; firstReal = true; hasPS = rng.chance(1, 2)
                needsRef = true; firstRef = true
            } else if op == 3 {
                let n = 1 + rng.int(12)
                nonFrameMsgs += n
                pending += n * 8_000
            } else {
                let isKey = rng.chance(1, 4)
                if isKey, rng.chance(4, 5) { hasPS = true }
                if isKey { req.recordKeyframe(now: now) }
                let otherInFlight = rng.chance(1, 5)
                let inflight = frames + nonFrameMsgs
                let mayAsk = req.due(now: now, otherHomeKeyframeInFlight: otherInFlight)
                let dReal = real.decide(isKeyframe: isKey, hasParameterSets: hasPS,
                                        needsKeyframe: &needsReal, awaitingFirstKeyframe: &firstReal,
                                        inflight: inflight, inflightFrames: frames, pendingBytes: pending,
                                        mayAskKeyframe: mayAsk)
                let dRef = ref.decide(isKey: isKey, hasPS: hasPS, needs: &needsRef, first: &firstRef,
                                      inflight: inflight, frames: frames, pending: pending, mayAsk: mayAsk)
                if dReal != dRef || needsReal != needsRef || firstReal != firstRef
                    || real.backlogFloor != ref.floor
                    || real.keyframesInFlight != ref.inFlight
                    || real.keyframeBytesInFlight != ref.inFlightBytes {
                    mismatches += 1
                }
                switch dReal {
                case .send(let sendPS):
                    if sendPS != isKey { invariantViolations += 1 }
                    if sendPS { nonFrameMsgs += 1; pending += 86 }
                    let sz = isKey ? (80_000 + rng.int(600_000)) : (4_000 + rng.int(40_000))
                    frames += 1
                    pending += sz
                    if isKey {
                        real.keyframeSent(bytes: sz)
                        ref.inFlight += 1
                        ref.inFlightBytes += sz
                        activeKeys.append(sz)
                    }
                case .waitKey(let countWithheld, let ask):
                    if firstReal && (countWithheld || ask) { invariantViolations += 1 }
                    if ask { req.recordRequest(now: now) }
                case .drop:
                    if !needsReal { invariantViolations += 1 }
                }
            }
        }
    }
    eq(mismatches, 0, "20,000 random runs match the reference model")
    eq(invariantViolations, 0, "20,000 random runs uphold every state invariant")
}

// MARK: Backlog: the ceiling, the drain backstop and the one line (docs/steps/2026-11-29-home-pacing.md)

eq(Backlog.ceilingBytes, 67_108_864, "the ceiling is 64 MiB (twice StreamMessage.maxFramePayload)")
eq(Backlog.ceilingWait, 30, "at home the oldest frame may wait 30 s, a Retina picture on 0.5 Mbit/s among them")
eq(Backlog.remoteCeilingWait, 30, "away the oldest frame may wait 30 s")
eq(Backlog.deadAfter, 4, "the drain backstop at home: 4 s")
eq(Backlog.graceAfterConnect, 8, "after an 8 s grace")
eq(Backlog.remoteDeadAfter, 15, "away: 15 s")
eq(Backlog.remoteGrace, 15, "after a 15 s grace")

do {
    // The ceiling's bytes count at any time, the grace included, on either route.
    eq(Backlog.eviction(away: false, connectedFor: 1, noFrameTakenFor: nil, bytes: 67_108_865, oldestFrameWait: 0.5),
       .tooFarBehind(bytes: 67_108_865, wait: 0.5), "home: 64 MiB + 1 queued drops it, within its grace too")
    eq(Backlog.eviction(away: false, connectedFor: 100, noFrameTakenFor: nil, bytes: 67_108_864, oldestFrameWait: 0),
       nil, "home: exactly 64 MiB queued does not")
    eq(Backlog.eviction(away: true, connectedFor: 0, noFrameTakenFor: nil, bytes: 67_108_865, oldestFrameWait: 2),
       .tooFarBehind(bytes: 67_108_865, wait: 2), "away: 64 MiB + 1 queued drops it at once too")
    // The oldest frame's wait: 30 s on either route, each after its grace.
    eq(Backlog.eviction(away: false, connectedFor: 8.000001, noFrameTakenFor: nil, bytes: 5_000, oldestFrameWait: 30.000001),
       .tooFarBehind(bytes: 5_000, wait: 30.000001), "home: the oldest frame waiting just over 30 s drops it")
    eq(Backlog.eviction(away: false, connectedFor: 100, noFrameTakenFor: nil, bytes: 5_000, oldestFrameWait: 30),
       nil, "home: waiting exactly 30 s does not")
    eq(Backlog.eviction(away: false, connectedFor: 8, noFrameTakenFor: nil, bytes: 5_000, oldestFrameWait: 60),
       nil, "home: nothing but the bytes within the 8 s grace (exactly 8 s connected)")
    eq(Backlog.eviction(away: true, connectedFor: 100, noFrameTakenFor: nil, bytes: 5_000, oldestFrameWait: 29.9),
       nil, "away: a frame waiting 29.9 s is kept (remote pacing holds up to ~24 s on a 0.3 Mbit/s link)")
    eq(Backlog.eviction(away: true, connectedFor: 100, noFrameTakenFor: nil, bytes: 5_000, oldestFrameWait: 30.000001),
       .tooFarBehind(bytes: 5_000, wait: 30.000001), "away: just over 30 s drops it")
    eq(Backlog.eviction(away: true, connectedFor: 15, noFrameTakenFor: 20, bytes: 5_000, oldestFrameWait: 40),
       nil, "away: nothing but the bytes within the 15 s grace (exactly 15 s connected)")
    // The drain backstop, as before: 4 s at home, 15 s away, after the grace.
    eq(Backlog.eviction(away: false, connectedFor: 9, noFrameTakenFor: 4.000001, bytes: 5_000, oldestFrameWait: 4.000001),
       .notDraining(seconds: 4), "home: nothing taken for just over 4 s: not draining")
    eq(Backlog.eviction(away: false, connectedFor: 9, noFrameTakenFor: 4, bytes: 5_000, oldestFrameWait: 4),
       nil, "home: exactly 4 s is kept")
    eq(Backlog.eviction(away: true, connectedFor: 16, noFrameTakenFor: 15.000001, bytes: 5_000, oldestFrameWait: 15.000001),
       .notDraining(seconds: 15), "away: just over 15 s: not draining")
    eq(Backlog.eviction(away: true, connectedFor: 16, noFrameTakenFor: 15, bytes: 5_000, oldestFrameWait: 15),
       nil, "away: exactly 15 s is kept")
    eq(Backlog.eviction(away: false, connectedFor: 100, noFrameTakenFor: nil, bytes: 0, oldestFrameWait: 0),
       nil, "nothing waiting: kept")
    // A slow but live link: something taken now and then (the drain clock restarts), the oldest frame still waiting long.
    eq(Backlog.eviction(away: false, connectedFor: 100, noFrameTakenFor: 0.2, bytes: 900_000, oldestFrameWait: 24),
       nil, "home: a link that keeps taking pieces of a picture for 24 s is kept (dropped at 10 s until 2026-12-28)")
    eq(Backlog.eviction(away: false, connectedFor: 100, noFrameTakenFor: 0.2, bytes: 900_000, oldestFrameWait: 31),
       .tooFarBehind(bytes: 900_000, wait: 31), "home: one that holds a frame 31 s is dropped (kept for ever until 2026-11-29)")
    eq(Backlog.eviction(away: false, connectedFor: 100, noFrameTakenFor: 5, bytes: 900_000, oldestFrameWait: 31),
       .notDraining(seconds: 5), "both at once: the drain backstop's line, as before")

    // A big frame in pieces, at home.
    eq(Backlog.piece, 65_536, "a piece is 64 KB: at 0.13 Mbit/s one still goes within 4 s")
    check(Backlog.inPieces(bytes: 65_537, isKeyframe: true, keepsUp: true) && !Backlog.inPieces(bytes: 65_536, isKeyframe: true, keepsUp: true),
          "a keyframe over 64 KB goes in pieces, one of 64 KB whole")
    check(!Backlog.inPieces(bytes: 312_500, isKeyframe: false, keepsUp: true), "a good link's other frames go whole, 312 KB ones too")
    check(Backlog.inPieces(bytes: 312_500, isKeyframe: false, keepsUp: false) && !Backlog.inPieces(bytes: 8_000, isKeyframe: false, keepsUp: false),
          "on a link that does not keep up any big frame goes in pieces, a small one whole")

    eq(Backlog.line(.notDraining(seconds: 4), endpoint: "192.168.1.20:52114"),
       "Client not draining for 4 s, dropping: 192.168.1.20:52114", "the drain backstop's line, word for word as before")
    eq(Backlog.line(.tooFarBehind(bytes: 67_200_000, wait: 3.7), endpoint: "[fe80::1%en0]:50000"),
       "Client too far behind (67.2 MB queued for it, its oldest frame waiting 3 s), dropping: [fe80::1%en0]:50000",
       "the ceiling's line: megabytes to a tenth, whole seconds")
    eq(Backlog.megabytes(900_000), "0.9 MB", "megabytes below one")
    eq(Backlog.megabytes(67_108_865), "67.1 MB", "megabytes of the ceiling")
    eq(Backlog.megabytes(49_999), "0.0 MB", "under a twentieth of a megabyte rounds down")
    eq(Backlog.megabytes(50_000), "0.1 MB", "a twentieth rounds up")
}

// MARK: Backlog.FrameTimes: the oldest frame's wait, and the time cap's clock behind a keyframe

do {
    var g = Backlog.FrameTimes()
    eq(g.count, 0, "no frame handed over")
    eq(g.oldestWait(now: 5), 0, "no frame: no wait")
    eq(g.lateWait(now: 5), 0, "no frame: no late wait")
    g.taken(at: 5)
    eq(g.count, 0, "taking from none leaves none")
    g.handed(at: 10, keyframe: true)
    g.handed(at: 10.1, keyframe: false)
    g.handed(at: 10.2, keyframe: false)
    eq(g.count, 3, "three frames handed over")
    eq(g.oldestWait(now: 11), 1, "the oldest (the keyframe) has waited 1 s")
    eq(g.lateWait(now: 11), 1, "and so for the time cap, no keyframe taken before it")
    g.taken(at: 11.5)
    eq(g.count, 2, "the keyframe taken")
    check(abs(g.oldestWait(now: 11.6) - 1.5) < 1e-9, "the follower handed at 10.1 has waited 1.5 s")
    check(abs(g.lateWait(now: 11.6) - 0.1) < 1e-9, "but only 0.1 s since the keyframe ahead of it was taken")
    check(abs(g.ceilingWait(away: false, now: 11.6) - 0.1) < 1e-9 && abs(g.ceilingWait(away: true, now: 11.6) - 1.5) < 1e-9,
          "the ceiling's wait: at home from the keyframe's taking, away from its own handing")
    g.taken(at: 11.7)
    check(abs(g.lateWait(now: 11.8) - 0.3) < 1e-9, "the next follower too counts from the keyframe's taking")
    g.handed(at: 12, keyframe: false)
    g.taken(at: 12.1)
    check(abs(g.lateWait(now: 13) - 1) < 1e-9, "a frame handed after the keyframe was taken counts from its own handing")
    g.taken(at: 13)
    eq(g.count, 0, "all taken")
    g.handed(at: 20, keyframe: false)
    g.taken(at: 20.5)
    g.handed(at: 21, keyframe: false)
    check(abs(g.lateWait(now: 22.5) - 1.5) < 1e-9, "a delta taken does not restart the clock of the frames behind it")
    // Thousands of frames: the store compacts, the order holds.
    var h = Backlog.FrameTimes()
    var ref: [Double] = []
    var t = 0.0
    var ok = true
    for i in 0..<5_000 {
        t += 0.004
        h.handed(at: t, keyframe: i % 7 == 0); ref.append(t)
        if i % 3 != 0 { h.taken(at: t); ref.removeFirst() }
        if h.count != ref.count || abs(h.oldestWait(now: t + 1) - (ref.first.map { t + 1 - $0 } ?? 0)) > 1e-9 { ok = false }
    }
    check(ok, "5,000 frames handed and taken in order: the count and the oldest wait follow a plain list")
}

// MARK: A connection in virtual time (the draft #432's model, carried over for the home rule)

/// One device's connection: Sill's own queue (messages handed over and not taken), the kernel's send buffer of `kernel`
/// bytes and a link of `rate` bytes a second behind it. A message is taken (`.contentProcessed`) once its last byte is
/// in the kernel's buffer; a frame is shown once its last byte has crossed the link. Sill's counts are kept as
/// StreamServer keeps them for a home client (`inflight`, `inflightFrames`, `pendingBytes`, the drain clock,
/// HomePacing's keyframes in flight and floor, Backlog.FrameTimes).
final class SimDevice {
    struct Message { let bytes: Int; var left: Int; let frame: Bool; let keyframe: Bool; let stamp: Double; var pieces = false }
    let kernel: Int
    var rate: Double
    var changes: [(t: Double, mbps: Double)]
    var sill: [Message] = [], sillHead = 0
    var chunks: [(left: Int, stamp: Double?)] = [], chunkHead = 0
    var kernelBytes = 0, credit = 0.0
    var pending = 0, inflight = 0, frames = 0
    var needs = true, first = true
    var pacing = HomePacing()
    var times = Backlog.FrameTimes()
    var oldestUnacked: Double?
    var connectedAt = 0.0
    var evicted: (t: Double, why: Backlog.Eviction)?
    var shown: [(t: Double, age: Double)] = []
    var maxPending = 0, sent = 0, dropped = 0, waited = 0
    /// Big frames whole, as until 2026-12-28 (else as Backlog.inPieces says, a slow link's deltas too).
    var whole = false
    var decisions: [HomePacing.Decision] = []

    init(mbps: Double, kernel: Int = 1 << 20, changes: [(t: Double, mbps: Double)] = []) {
        rate = mbps * 1e6 / 8; self.kernel = kernel; self.changes = changes
    }
    func hand(_ bytes: Int, at t: Double, frame: Bool = false, keyframe: Bool = false) {
        pending += bytes; inflight += 1
        if frame {
            frames += 1
            if oldestUnacked == nil { oldestUnacked = t }
            times.handed(at: t, keyframe: keyframe)
            if keyframe { pacing.keyframeSent(bytes: bytes) }
        }
        sill.append(Message(bytes: bytes, left: bytes, frame: frame, keyframe: keyframe, stamp: t,
                            pieces: !whole && frame && Backlog.inPieces(bytes: bytes, isKeyframe: keyframe, keepsUp: dropped == 0)))
    }
    private func taken(_ m: Message, at t: Double) {
        inflight -= 1; pending -= m.bytes
        pacing.bytesTaken(pendingBytes: pending)
        if m.keyframe { pacing.keyframeTaken(bytes: m.bytes, pendingBytes: pending) }
        if m.frame {
            times.taken(at: t)
            frames -= 1
            if frames <= 0 { frames = 0; oldestUnacked = (pending > 0 && needs) ? t : nil } else { oldestUnacked = t }
        } else if oldestUnacked != nil {
            oldestUnacked = (frames <= 0 && pending <= 0) ? nil : t
        }
    }
    func step(_ t: Double, _ dt: Double) {
        while let c = changes.first, t >= c.t { rate = c.mbps * 1e6 / 8; changes.removeFirst() }
        credit += rate * dt
        while credit >= 1, chunkHead < chunks.count {
            let n = min(Int(credit), chunks[chunkHead].left)
            chunks[chunkHead].left -= n; kernelBytes -= n; credit -= Double(n)
            if chunks[chunkHead].left == 0 {
                if let stamp = chunks[chunkHead].stamp { shown.append((t, t - stamp)) }
                chunkHead += 1
            }
        }
        if chunkHead == chunks.count { credit = min(credit, rate * dt) }   // an idle link banks nothing
        var room = kernel - kernelBytes
        while room > 0, sillHead < sill.count {
            let n = min(room, sill[sillHead].left)
            let gone = sill[sillHead].bytes - sill[sillHead].left
            sill[sillHead].left -= n; kernelBytes += n; room -= n
            let m = sill[sillHead]
            // A piece of it taken: the drain clock restarts, and nothing else (StreamServer.send).
            if m.pieces, oldestUnacked != nil, (gone + n) / Backlog.piece > gone / Backlog.piece { oldestUnacked = t }
            chunks.append((n, m.left == 0 && m.frame ? m.stamp : nil))
            if m.left == 0 { taken(m, at: t); sillHead += 1 }
        }
        if sillHead > 4096, sillHead * 2 > sill.count { sill.removeFirst(sillHead); sillHead = 0 }
        if chunkHead > 4096, chunkHead * 2 > chunks.count { chunks.removeFirst(chunkHead); chunkHead = 0 }
        maxPending = max(maxPending, pending)
    }
    func ages(_ a: Double, _ b: Double) -> [Double] { shown.filter { $0.t >= a && $0.t < b }.map { $0.age } }
    func fps(_ a: Double, _ b: Double) -> Double { Double(ages(a, b).count) / (b - a) }
    func medianAge(_ a: Double, _ b: Double) -> Double {
        let x = ages(a, b).sorted(); return x.isEmpty ? .nan : x[x.count / 2]
    }
    func worstAge(_ a: Double, _ b: Double) -> Double { ages(a, b).max() ?? .nan }
}

/// The host: one encoder for every device (a keyframe the frame after a request, or after `gop` seconds), the catalog
/// at connect (`icons` icons and 11 thumbnails) and a thumbnail pass every 6 s, a pong every 0.25 s, the sweep once a
/// second. `oldRule`: main's home rule at 22ab5a3e (a delta dropped while more than two messages wait asks for a
/// keyframe at once, and the keyframe is always sent, after parameter sets broadcast to every device); otherwise
/// HomePacing, Requests and Backlog as StreamServer calls them.
final class SimHost {
    let devices: [SimDevice], fps: Double, kf: Int, delta: Int, gop: Double, icons: Int, oldRule: Bool
    var requests = HomePacing.Requests()
    var askPending = true, lastKey = -100.0
    var keyframeTimes: [Double] = [], asks: [Double] = [], encoded: [Double] = []
    var stills: [(t: Double, d: Double)] = []
    init(_ devices: [SimDevice], fps: Double = 60, kf: Int, delta: Int, gop: Double = 4, icons: Int = 119, oldRule: Bool = false) {
        self.devices = devices; self.fps = fps; self.kf = kf; self.delta = delta; self.gop = gop; self.icons = icons
        self.oldRule = oldRule
    }
    var live: [SimDevice] { devices.filter { $0.evicted == nil } }
    func evicts(_ d: SimDevice, _ t: Double) -> Bool {
        if d.evicted != nil { return true }
        if oldRule { return false }
        guard let why = Backlog.eviction(away: false, connectedFor: t - d.connectedAt, noFrameTakenFor: d.oldestUnacked.map { t - $0 },
                                         bytes: d.pending, oldestFrameWait: d.times.ceilingWait(away: false, now: t)) else { return false }
        d.evicted = (t, why)
        return true
    }
    func frame(_ t: Double) {
        let key = askPending || t - lastKey >= gop
        askPending = false
        encoded.append(t)
        if key { lastKey = t; keyframeTimes.append(t); requests.recordKeyframe(now: t) }
        var otherInFlight = false, calm = 0
        for d in live {
            if d.pacing.keyframesInFlight > 0 { otherInFlight = true }
            if d.pacing.calm(now: t) { calm += 1 }
        }
        var ask = false
        for d in live {
            if evicts(d, t) { continue }
            if oldRule {
                if key { d.hand(100, at: t) }   // main broadcast the parameter sets to every device
                if d.needs {
                    guard key else { d.waited += 1; continue }
                    d.needs = false; d.first = false
                } else if d.inflight > 2 && !key {
                    d.dropped += 1; d.needs = true; ask = true; continue
                }
                d.hand(key ? kf : delta, at: t, frame: true, keyframe: key); d.sent += 1
                continue
            }
            let mayAsk = requests.due(now: t, otherHomeKeyframeInFlight: otherInFlight,
                                      besideCalm: calm - (d.pacing.calm(now: t) ? 1 : 0) > 0, oneOff: d.pacing.asksSoon)
            let decision = d.pacing.decide(isKeyframe: key, hasParameterSets: true, needsKeyframe: &d.needs,
                                           awaitingFirstKeyframe: &d.first, inflight: d.inflight, inflightFrames: d.frames,
                                           pendingBytes: d.pending, mayAskKeyframe: mayAsk, now: t, lateWait: d.times.lateWait(now: t))
            d.decisions.append(decision)
            switch decision {
            case .send(let ps):
                if ps { d.hand(100, at: t) }
                d.hand(key ? kf : delta, at: t, frame: true, keyframe: key); d.sent += 1
            case .drop:
                d.dropped += 1
                if d.pending > 0, d.oldestUnacked == nil { d.oldestUnacked = t }
            case .waitKey(let counted, let asked):
                d.waited += 1
                if counted, d.pending > 0, d.oldestUnacked == nil { d.oldestUnacked = t }
                if asked { ask = true }
            }
        }
        if ask { if !oldRule { requests.recordRequest(now: t) }; asks.append(t); askPending = true }
    }
    func sweep(_ t: Double) {
        guard !oldRule else { return }
        var waiting: [SimDevice] = [], otherInFlight = false, calm = 0
        for d in live {
            if evicts(d, t) { continue }
            if d.needs, !d.first, d.pending > 0, d.oldestUnacked == nil { d.oldestUnacked = t }
            if d.pacing.calm(now: t) { calm += 1 }
            if d.pacing.keyframesInFlight > 0 { otherInFlight = true }
            else if d.pacing.canAskOnSweep(needsKeyframe: d.needs, awaitingFirstKeyframe: d.first, inflightFrames: d.frames,
                                           pendingBytes: d.pending) { waiting.append(d) }
        }
        if waiting.contains(where: { requests.due(now: t, otherHomeKeyframeInFlight: otherInFlight,
                                                  besideCalm: calm - ($0.pacing.calm(now: t) ? 1 : 0) > 0, oneOff: $0.pacing.asksSoon) }) {
            requests.recordRequest(now: t); asks.append(t); askPending = true
            for d in waiting { d.pacing.requested() }
        }
    }
    @discardableResult
    func run(_ seconds: Double) -> SimHost {
        for d in devices {
            for _ in 0..<icons { d.hand(6_000, at: 0) }
            for _ in 0..<11 { d.hand(8_000, at: 0) }
        }
        var lastFrame = -1
        for i in 0..<Int(seconds * 1000) {
            let t = Double(i) / 1000
            for d in live { d.step(t, 0.001) }
            let f = Int(Double(i) * fps / 1000)
            if f > lastFrame {
                lastFrame = f
                if let spell = stills.first(where: { t >= $0.t && t < $0.t + $0.d }) {
                    if askPending, t - spell.t >= 0.05 { frame(t) }   // a still window's last frame again, as a keyframe
                } else {
                    frame(t)
                }
            }
            if i % 250 == 0 { for d in live { d.hand(22, at: t) } }   // a pong
            if i % 6000 == 0, i > 0 { for d in live { for _ in 0..<11 { d.hand(8_000, at: t) } } }   // a thumbnail pass
            if i % 1000 == 0, i > 0 { sweep(t) }
        }
        return self
    }
    func keyframesPerSecond(_ a: Double, _ b: Double) -> Double { Double(keyframeTimes.filter { $0 >= a && $0 < b }.count) / (b - a) }
    func asksPerSecond(_ a: Double, _ b: Double) -> Double { Double(asks.filter { $0 >= a && $0 < b }.count) / (b - a) }
}

func mb(_ n: Int) -> String { String(format: "%.2f MB", Double(n) / 1e6) }
func sec(_ x: Double) -> String { String(format: "%.2f s", x) }

do {
    // Issue #359's stream (a 1710x1106 Desktop at 15 Mbit/s: 250 KB keyframes, 31 KB deltas) through 6 Mbit/s.
    let old = SimHost([SimDevice(mbps: 6)], kf: 250_000, delta: 31_000, oldRule: true).run(40)
    let new = SimHost([SimDevice(mbps: 6)], kf: 250_000, delta: 31_000).run(60)
    let o = old.devices[0], n = new.devices[0]
    print("   model, 6 Mbit/s, main's rule: \(mb(o.pending)) queued at 40 s, frame age \(sec(o.worstAge(30, 40))), "
          + "\(String(format: "%.1f", old.keyframesPerSecond(10, 40))) keyframes a second")
    print("   model, 6 Mbit/s, this rule: at most \(mb(n.maxPending)) queued, frame age \(sec(n.medianAge(10, 60)))/\(sec(n.worstAge(10, 60))), "
          + "\(String(format: "%.1f", n.fps(10, 60))) fps, \(String(format: "%.2f", new.keyframesPerSecond(10, 60))) keyframes a second")
    check(o.pending > 50_000_000 && o.worstAge(30, 40) > 10 && old.keyframesPerSecond(10, 40) > 20,
          "model, main's home rule on 6 Mbit/s: the backlog grows without bound, keyframes every other frame (issue #359)")
    check(n.maxPending < 1_000_000 && n.worstAge(10, 60) < 2.5 && abs(n.medianAge(40, 60) - n.medianAge(10, 30)) < 0.5,
          "model, this rule on 6 Mbit/s: Sill's queue under 1 MB, the frame age bounded and settled")
    check(new.keyframesPerSecond(10, 60) <= 0.6 && n.fps(10, 60) > 15 && n.evicted == nil,
          "model, this rule on 6 Mbit/s: a keyframe every 2 s or so, over 15 frames a second, nobody dropped")
}
do {
    // Five connections from one device (issue #359's), each on its own 4–9 Mbit/s.
    let rates = [4.0, 5.0, 6.0, 7.0, 9.0]
    let m = SimHost(rates.map { SimDevice(mbps: $0) }, kf: 250_000, delta: 31_000).run(60)
    print("   model, five connections on 4–9 Mbit/s: at most \(mb(m.devices.map(\.maxPending).max()!)) on one, frame age at most "
          + "\(sec(m.devices.map { $0.worstAge(10, 60) }.max()!)), \(String(format: "%.2f", m.keyframesPerSecond(10, 60))) keyframes a second")
    check(m.devices.allSatisfy { $0.maxPending < 1_000_000 && $0.worstAge(10, 60) < 3.5 && $0.evicted == nil && $0.fps(10, 60) > 8 },
          "model, five connections: each under 1 MB queued and 3.5 s behind, each with frames, none dropped")
    check(m.keyframesPerSecond(10, 60) <= 0.75, "model, five connections: their requests share one clock, the stream stays deltas")
}
do {
    // Links that carry the stream: a cable at Pro · Retina, Extreme at 120 fps behind a 4 MB buffer, Balanced on 50 Mbit/s Wi-Fi.
    for (label, mbps, kernel, fps, kf, delta) in [("Pro Retina on a 400 Mbit/s cable", 400.0, 1 << 20, 60.0, 1_500_000, 83_000),
                                                 ("Extreme at 120 fps on a 600 Mbit/s cable", 600.0, 4 << 20, 120.0, 2_000_000, 312_500),
                                                 ("Balanced on 50 Mbit/s Wi-Fi", 50.0, 1 << 20, 60.0, 250_000, 31_000)] {
        let m = SimHost([SimDevice(mbps: mbps, kernel: kernel)], fps: fps, kf: kf, delta: delta).run(40)
        let d = m.devices[0]
        let notSent = d.decisions.dropFirst(Int(fps) * 10).filter { if case .send = $0 { return false }; return true }.count
        check(notSent == 0 && m.asksPerSecond(10, 40) == 0 && d.evicted == nil && d.fps(10, 40) >= fps - 1,
              "model, \(label): after the connect every frame sent, nothing asked for, \(String(format: "%.1f", d.fps(10, 40))) fps")
    }
}
do {
    // Issue #442: a phone's hotspot at 20 Mbit/s, 2.5 MB keyframes, Low's 8 KB deltas, after a 190-icon catalog.
    let m = SimHost([SimDevice(mbps: 20)], kf: 2_500_000, delta: 8_000, icons: 190).run(40)
    let d = m.devices[0]
    print("   model, a hotspot at 20 Mbit/s with 2.5 MB keyframes: \(String(format: "%.1f", d.fps(10, 40))) fps, worst frame age "
          + "\(sec(d.worstAge(10, 40))), \(d.dropped) dropped")
    check(d.fps(10, 40) >= 59 && m.asksPerSecond(10, 40) < 0.1,
          "model, the hotspot's Retina keyframes: smooth (the time cap waits while a keyframe is taken)")
}
do {
    // One 1.5 s stall on a 50 Mbit/s Wi-Fi at Balanced.
    let m = SimHost([SimDevice(mbps: 50, changes: [(30, 0), (31.5, 50)])], kf: 250_000, delta: 31_000).run(60)
    let d = m.devices[0]
    print("   model, one 1.5 s stall on 50 Mbit/s: frame age from 35 s \(sec(d.worstAge(35, 60))), "
          + "\(String(format: "%.0f", m.keyframesPerSecond(35, 60) * 60)) keyframes a minute")
    check(d.worstAge(35, 60) < 0.1 && d.fps(35, 60) > 59 && m.keyframesPerSecond(35, 60) <= 0.3 && d.evicted == nil,
          "model, one 1.5 s stall: current again within 3.5 s, at 60 fps, the encoder's own keyframes after")
}
do {
    // The pacing harness's gpause300x120 (docs/steps/2026-11-29-home-pacing.md, "The quick repeat"): 150 Mbit/s of
    // video at 120 fps (2 MB keyframes, 156 KB deltas) on 300 Mbit/s, the link stopped for 0.1, 0.2, 0.3 and 0.15 s.
    // The keyframe asked for once Sill's queue drains goes out behind what the path still holds from the pause, and its
    // fifth follower passes the hold cap; without the quick repeat the next request waits 2 s, a second without a frame.
    let pauses: [(t: Double, mbps: Double)] = [(10, 0), (10.1, 300), (20, 0), (20.2, 300), (30, 0), (30.3, 300),
                                               (40, 0), (40.15, 300)]
    let m = SimHost([SimDevice(mbps: 300, changes: pauses)], fps: 120, kf: 2_000_000, delta: 156_000).run(48)
    let d = m.devices[0]
    let dark = (5..<48).filter { s in !d.shown.contains { $0.t >= Double(s) && $0.t < Double(s + 1) } }.count
    print("   model, pauses of 0.1 to 0.3 s at 120 fps on 300 Mbit/s: \(String(format: "%.1f", d.fps(5, 48))) fps, "
          + "\(dark) s without a frame, \(m.asks.count) asked, \(d.dropped) dropped")
    check(dark == 0 && d.fps(5, 48) >= 112 && d.evicted == nil,
          "model, short pauses at 120 fps: no second without a frame (a keyframe lost behind the path asked for again at 0.25 s)")
}
do {
    // A slow device beside a fast one: the fast one gets no more keyframes than the encoder's own interval.
    let m = SimHost([SimDevice(mbps: 6), SimDevice(mbps: 300)], kf: 250_000, delta: 31_000).run(60)
    let slow = m.devices[0], fast = m.devices[1]
    print("   model, a 6 Mbit/s device beside a 300 Mbit/s one: \(String(format: "%.2f", m.keyframesPerSecond(10, 60))) keyframes a "
          + "second; the fast one \(String(format: "%.1f", fast.fps(10, 60))) fps, the slow one \(String(format: "%.1f", slow.fps(10, 60))) fps, "
          + "\(sec(slow.medianAge(10, 60))) behind")
    check(m.keyframesPerSecond(10, 60) <= 0.3 && fast.dropped == 0 && fast.fps(10, 60) > 59,
          "model, beside a device that keeps up: about the encoder's own 0.25 keyframes a second, nothing lost on the fast one")
    check(slow.maxPending < 1_000_000 && slow.worstAge(10, 60) < 3 && slow.evicted == nil && slow.fps(10, 60) > 3,
          "model, beside a device that keeps up: the slow one bounded, still shown")
}
do {
    // A still window right after losses: the sweep asks, the last picture arrives.
    let m = SimHost([SimDevice(mbps: 6)], kf: 250_000, delta: 31_000)
    m.stills = [(20, 8), (35, 8)]
    m.run(50)
    let d = m.devices[0]
    // Every still spell: within 5 s of its start the device shows the last frame before it, or a later one (that frame
    // encoded again as a keyframe), as the pacing harness's stillend gate asks.
    let caught = m.stills.allSatisfy { spell in
        guard let last = m.encoded.last(where: { $0 < spell.t }) else { return true }
        return d.shown.contains { $0.t <= spell.t + 5 && $0.t - $0.age >= last - 1e-9 }
    }
    check(caught, "model, the window still after losses: the last picture shown within 5 s of each still spell's start")
}
do {
    // A link that dies at 20 s: dropped once, by the drain backstop; nothing queued for it after.
    let m = SimHost([SimDevice(mbps: 6, changes: [(20, 0)])], kf: 250_000, delta: 31_000).run(40)
    let d = m.devices[0]
    if case .notDraining? = d.evicted?.why, let t = d.evicted?.t {
        check(t > 20 && t < 27, "model, a dead link at 20 s: dropped as not draining at \(sec(t))")
        check(d.sill.count == d.sill.filter { $0.stamp <= t }.count, "model, a dead link: nothing handed to it after it was dropped")
    } else {
        check(false, "model, a dead link at 20 s: not dropped as not draining (\(String(describing: d.evicted)))")
    }
    // A link that carries nothing of use (0.3 Mbit/s: a 1.5 MB keyframe takes 40 s) but lives: the ceiling drops it.
    let slow = SimHost([SimDevice(mbps: 0.3, kernel: 131_072)], kf: 1_500_000, delta: 83_000, icons: 4).run(60)
    if case .tooFarBehind(_, let wait)? = slow.devices[0].evicted?.why, let t = slow.devices[0].evicted?.t {
        check(t > 29 && t < 32 && wait > 30, "model, 1.5 MB pictures on 0.3 Mbit/s: dropped as too far behind at \(sec(t)), its oldest frame \(sec(wait))")
    } else {
        check(false, "model, 1.5 MB pictures on 0.3 Mbit/s: not dropped as too far behind (\(String(describing: slow.devices[0].evicted)))")
    }
}
// A weak link at home (docs/steps/2026-12-28-weak-home.md): macOS's 128 KB send buffer, the first few icons ahead of the picture
// (CatalogHold holds the rest). Whole frames were the sign of life until then, and a Retina picture was dropped at 8 to 10 s.
for (name, kf, delta) in [("a window", 250_000, 31_000), ("Pro at Retina", 1_500_000, 83_000)] {
    for mbps in [0.5, 1, 2] {
        let m = SimHost([SimDevice(mbps: mbps, kernel: 131_072)], kf: kf, delta: delta, icons: 4).run(100), d = m.devices[0]
        let first = d.shown.first?.t ?? .infinity, needs = Double(kf + 112_000) * 8 / mbps / 1e6
        check(d.evicted == nil && first < needs + 0.5 && d.maxPending < kf + 900_000,
              "model, a weak link, \(name) at \(mbps) Mbit/s: kept for 100 s, its first picture at \(sec(first)), at most \(mb(d.maxPending)) queued")
    }
}
do {
    let device = SimDevice(mbps: 1, kernel: 131_072)
    device.whole = true
    let was = SimHost([device], kf: 1_500_000, delta: 83_000, icons: 4).run(40)
    if case .notDraining? = was.devices[0].evicted?.why, let t = was.devices[0].evicted?.t {
        check(t < 10 && was.devices[0].shown.isEmpty, "model, the same handed over whole: dropped at \(sec(t)) before any picture, as it was")
    } else {
        check(false, "model, the same handed over whole: not dropped (\(String(describing: was.devices[0].evicted)))")
    }
    // Dead in the middle of its first picture: dropped 4 s after the last piece.
    let dead = SimHost([SimDevice(mbps: 1, kernel: 131_072, changes: [(9, 0)])], kf: 1_500_000, delta: 83_000, icons: 4).run(40)
    if case .notDraining? = dead.devices[0].evicted?.why, let t = dead.devices[0].evicted?.t {
        check(t > 12 && t < 14.1, "model, a weak link that dies at 9 s in its first picture: dropped as not draining at \(sec(t))")
    } else {
        check(false, "model, a weak link that dies in its first picture: not dropped (\(String(describing: dead.devices[0].evicted)))")
    }
}

// MARK: The wiring, read as text (StreamServer.swift)

do {
    let path = ProcessInfo.processInfo.environment["SILL_CHECK_SERVER"] ?? "Sources/SillHost/StreamServer.swift"
    let server = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    func ordered(_ parts: String...) -> Bool {
        var from = server.startIndex
        for p in parts {
            guard let r = server.range(of: p, range: from..<server.endIndex) else { return false }
            from = r.upperBound
        }
        return true
    }
    check(ordered("private func send(_ data: Data, to client: Client, isFrame: Bool = false",
                  "if !remote, isFrame, Backlog.inPieces(bytes: data.count, isKeyframe: isKeyframe, keepsUp: client.judge.state == .fine) {",
                  "while whole.count > Backlog.piece {", "client.send(content: whole.prefix(Backlog.piece)", "guard let client, error == nil else { return }",
                  "client.takenThisSecond += Backlog.piece", "if client.oldestUnackedFrameAt != nil { client.oldestUnackedFrameAt = now }",
                  "whole = whole.dropFirst(Backlog.piece)", "let last = whole.count", "client.send(content: whole,",
                  "client.pendingBytes -= data.count", "client.takenThisSecond += last"),
          "wiring: at home a big frame goes in pieces, each one taken restarts the drain clock, the bytes counted once")
    check(ordered("private func evicts(_ client: Client", "noFrameTakenFor: client.oldestUnackedFrameAt.map { now - $0 }",
                  "oldestFrameWait: client.frameTimes.ceilingWait(away: client.route.isRemote, now: uptime)"),
          "wiring: who is dropped goes by the drain clock and the ceiling's wait of its route")
}

print("\nhome-pacing: \(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
