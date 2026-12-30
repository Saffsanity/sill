import Foundation

/// Frame pacing for a client at home (`!client.route.isRemote`: Wi-Fi, Personal Hotspot over a
/// link-local address, Ethernet, peer-to-peer Wi-Fi, USB cable, loopback).
///
/// Steady state keeps the two-message bound (`maxInflight = 2`): latency beats quality, so a third
/// unacknowledged message drops the frame rather than building a standing queue. Four rules prevent
/// the keyframe livelock seen on Personal Hotspot and congested Wi-Fi (where dropping a delta asked
/// for an immediate keyframe, and the next frame sent that keyframe unconditionally onto the same
/// full queue, encoding and queueing ~28 keyframes a second up to multi-second RTTs):
/// - Parameter sets go out paired with each admitted home keyframe (`sendParameterSets: true`),
///   never ahead of `decide` (where they could raise `inflight` past `maxInflight` and drop their
///   own keyframe or flush the display on a dropped keyframe). Only the first keyframe of a
///   connection or restarted stream (`awaitingFirstKeyframe`) bypasses backpressure; every later
///   recovery keyframe goes out only when no keyframe or video frame remains unacknowledged
///   (`keyframesInFlight == 0`, `inflightFrames == 0`) and `pendingBytes <= backlogBudget`.
/// - Dropping a frame sets `needsKeyframe` without asking the encoder while backed up. A recovery
///   keyframe is asked for once `inflightFrames == 0` and `pendingBytes <= idleBytes` (above
///   `audioCapHome`'s ~19 KB so live audio never starves recovery, while connect catalog bursts and
///   stalled frames drain first), and when a request is due (`Requests.due`), and waiting up to
///   `inFlightKeyframeWait` while another home client is still taking the previous keyframe so two
///   slow home clients on a still window synchronize instead of ping-ponging. Because eligibility
///   follows `needsKeyframe && !awaitingFirstKeyframe` rather than a one-shot latch, a request the
///   encoder drops or refuses retries on the next due check.
/// - While a keyframe is still being taken by `NWConnection` (`keyframesInFlight > 0`), follower
///   deltas reference it and pass up to `holdCap` beyond the in-flight keyframes rather than
///   dropping on the third message behind a large Retina keyframe; another non-first keyframe is
///   never stacked onto one still in flight. When the last in-flight keyframe finishes,
///   `backlogFloor` captures the remaining follower bytes and follows `pendingBytes` down on every
///   completion (`bytesTaken`) and frame (`decide`) until `0`, where `inflight > maxInflight`
///   governs again.
///
/// Three more since 2026-11-29 (docs/steps/2026-11-29-home-pacing.md, from the draft #432):
/// - The time cap: with no keyframe in flight, a frame (other than a first keyframe) is dropped once
///   the oldest frame not taken has waited more than `homeLate`, counted from when the keyframe ahead
///   of it was taken if that is later (`Backlog.FrameTimes.lateWait`). A link that holds a frame that
///   long cannot carry the stream, and every frame sent behind it adds to the wait (and to the sound's,
///   which shares the connection); the frames behind a keyframe the link takes slowly (a Retina one
///   on a phone's hotspot) are not late for it.
/// - Spaced requests (`Requests.due`): the encoder is shared, so a keyframe asked for on one device's
///   behalf goes to every device, and at Retina size each one is a 50–100 ms hitch on a device that
///   did not need it (the trackpad stutter's cause 2, docs/steps/2026-09-22-trackpad-stutter.md). A
///   device whose wait began after `calmAfter` without a loss (`oneOff`) asks as soon as its queue
///   has drained; a device that keeps losing frames asks at most every `repeatSpacing`, and beside a
///   home device that has lost nothing for `calmAfter` (`calm`) only once `calmSpacing` has passed
///   since the last request and since the last keyframe of any kind.
///   Since 2026-12-07 a one-off also brings `quickRepeats` (docs/steps/2026-11-29-home-pacing.md, "The
///   quick repeat"): the keyframe asked for right after a pause can be lost behind what the path still
///   holds from it (its followers dropped past `holdCap` while the kernel takes it), and a device that
///   was keeping up then asks again at `keyframeSpacing` instead of waiting out `repeatSpacing`, once.
/// - A periodic keyframe is not dropped for messages that are not frames (a thumbnail pass is 11
///   at once): it counts `inflightFrames` against `maxInflight`, and the bytes against
///   `backlogBudget` as before.
package struct HomePacing: Equatable {
    package static let maxInflight = 2
    package static let backlogBudget = 256 * 1024
    package static let holdCap = 512 * 1024
    package static let backlogSlack = 128 * 1024
    package static let idleBytes = 32 * 1024
    /// The least time between two requests of any kind, across home clients: one keyframe serves
    /// every device that waits for one.
    package static let keyframeSpacing: TimeInterval = 0.25
    package static let inFlightKeyframeWait: TimeInterval = 4.0
    /// The time cap: a frame that has waited this long in its connection is late, and so is every
    /// frame behind it (`Backlog.FrameTimes.lateWait`).
    package static let homeLate: TimeInterval = 1.0
    /// A device that has lost no frame for this long keeps up (`calm`): its next loss is a one-off,
    /// and a device beside it spaces its requests by `calmSpacing`.
    package static let calmAfter: TimeInterval = 2.0
    /// A device that keeps losing frames: its requests at least this far apart.
    package static let repeatSpacing: TimeInterval = 2.0
    /// The same beside a calm device, and as long since the last keyframe of any kind: as many as
    /// the encoder made by itself until 2026-12-30 (KeyframeRhythm, now one in 30 s), so what a
    /// device that keeps up pays for one that does not has not grown; as away beside a home device
    /// since PR #34.
    package static let calmSpacing: TimeInterval = 4.0
    /// A one-off's requests after its first that may still go at `keyframeSpacing` (`asksSoon`), until it
    /// keeps up again: one, for a keyframe lost behind the path after a pause.
    package static let quickRepeats = 1

    /// Shared monotonic spacing across home clients for encoder keyframe requests (`onKeyframeNeeded`).
    package struct Requests: Equatable {
        package private(set) var lastRequestAt: TimeInterval?
        package private(set) var lastKeyframeAt: TimeInterval?

        package init() {}

        /// Whether a request may be made now on behalf of a device: never within `keyframeSpacing`
        /// of the last, nor while another home client is still taking a keyframe sent less than
        /// `inFlightKeyframeWait` ago. Then at once for a `oneOff`; for a device that keeps losing
        /// frames `repeatSpacing` after the last request, and `besideCalm` (another home device
        /// has lost nothing for `calmAfter`) `calmSpacing` after it and after the last keyframe.
        package func due(now: TimeInterval, otherHomeKeyframeInFlight: Bool = false,
                         besideCalm: Bool = false, oneOff: Bool = false) -> Bool {
            if let last = lastRequestAt, now - last < HomePacing.keyframeSpacing {
                return false
            }
            if otherHomeKeyframeInFlight, let kf = lastKeyframeAt,
               now - kf < HomePacing.inFlightKeyframeWait {
                return false
            }
            if oneOff { return true }
            if besideCalm {
                if let last = lastRequestAt, now - last < HomePacing.calmSpacing { return false }
                if let kf = lastKeyframeAt, now - kf < HomePacing.calmSpacing { return false }
                return true
            }
            if let last = lastRequestAt, now - last < HomePacing.repeatSpacing {
                return false
            }
            return true
        }

        package mutating func recordRequest(now: TimeInterval) {
            lastRequestAt = now
        }

        package mutating func recordKeyframe(now: TimeInterval) {
            lastKeyframeAt = now
        }
    }

    /// What `decide` tells `StreamServer` to do with one video frame for one home client.
    package enum Decision: Equatable {
        /// Send `lastParameterSets` first when `sendParameterSets` is true (every admitted
        /// keyframe), then send the frame (`net.sent`, `sentThisSecond += 1`).
        case send(sendParameterSets: Bool)
        /// Skip the frame while already waiting for a keyframe (`net.waitKey`; counts in
        /// `withheldThisSecond` when `countWithheld` is true, never before the stream's first
        /// keyframe). `askKeyframe` is true when the client's queue is idle and `mayAskKeyframe`
        /// allowed a request.
        case waitKey(countWithheld: Bool, askKeyframe: Bool)
        /// Drop the frame because the queue is backed up (`net.dropped`, `withheldThisSecond += 1`).
        case drop
    }

    package private(set) var keyframesInFlight = 0
    package private(set) var keyframeBytesInFlight = 0
    package private(set) var backlogFloor = 0
    /// When it last lost a frame (dropped, or withheld while it waited, not counting the wait for
    /// its first keyframe), by the requests' clock; nil while it has lost none.
    package private(set) var lastLossAt: TimeInterval?
    /// Its wait began after `calmAfter` without a loss and no request was made for it since: its
    /// first request goes as soon as its queue has drained (`asksSoon`, `Requests.due`'s `oneOff`).
    package private(set) var oneOff = false
    /// What is left of the one-off's `quickRepeats`: requests after its first that may still go at
    /// `keyframeSpacing`. Kept when a keyframe ends the wait, since what is lost next may be its followers.
    package private(set) var quickLeft = 0

    package init() {}

    /// Its next request may go at `keyframeSpacing` (`Requests.due`'s `oneOff`): its wait began as a
    /// one-off, or the keyframe asked for then did not get through and a quick repeat is left.
    package var asksSoon: Bool { oneOff || quickLeft > 0 }

    /// It has lost no frame for `calmAfter` (or never): it keeps up.
    package func calm(now: TimeInterval) -> Bool {
        lastLossAt.map { now - $0 >= Self.calmAfter } ?? true
    }

    /// `now`: the requests' clock (seconds of system uptime). `lateWait`: how long the oldest frame
    /// it has not taken has waited, as the time cap counts it (`Backlog.FrameTimes.lateWait`).
    package mutating func decide(
        isKeyframe: Bool,
        hasParameterSets: Bool,
        needsKeyframe: inout Bool,
        awaitingFirstKeyframe: inout Bool,
        inflight: Int,
        inflightFrames: Int,
        pendingBytes: Int,
        mayAskKeyframe: Bool,
        now: TimeInterval = 0,
        lateWait: TimeInterval = 0
    ) -> Decision {
        backlogFloor = min(backlogFloor, max(0, pendingBytes))
        if needsKeyframe {
            guard isKeyframe else {
                let countWithheld = !awaitingFirstKeyframe
                if countWithheld { lastLossAt = now }
                let ask = !awaitingFirstKeyframe
                    && inflightFrames == 0
                    && pendingBytes <= Self.idleBytes
                    && mayAskKeyframe
                if ask { spend() }
                return .waitKey(countWithheld: countWithheld, askKeyframe: ask)
            }
            guard hasParameterSets else {
                if !awaitingFirstKeyframe { lastLossAt = now }
                return .waitKey(countWithheld: !awaitingFirstKeyframe, askKeyframe: false)
            }
            let readyForRecovery = keyframesInFlight == 0
                && inflightFrames == 0
                && pendingBytes <= Self.backlogBudget
            guard awaitingFirstKeyframe || readyForRecovery else {
                lastLossAt = now
                return .waitKey(countWithheld: true, askKeyframe: false)
            }
            needsKeyframe = false
            awaitingFirstKeyframe = false
            oneOff = false
            return .send(sendParameterSets: true)
        }

        if isKeyframe, !hasParameterSets {
            lost(now: now)
            needsKeyframe = true
            return .waitKey(countWithheld: true, askKeyframe: false)
        }

        let tooMuch: Bool
        if keyframesInFlight == 0, lateWait > Self.homeLate {
            tooMuch = true
        } else if isKeyframe {
            tooMuch = keyframesInFlight > 0
                || inflightFrames > Self.maxInflight
                || pendingBytes > Self.backlogBudget
        } else if keyframesInFlight > 0 {
            tooMuch = pendingBytes - keyframeBytesInFlight > Self.holdCap
        } else {
            tooMuch = inflight > Self.maxInflight
                && (backlogFloor == 0 || pendingBytes > backlogFloor + Self.backlogSlack)
        }
        if tooMuch {
            lost(now: now)
            needsKeyframe = true
            return .drop
        }
        return .send(sendParameterSets: isKeyframe)
    }

    /// Its wait for a keyframe begins with this loss: a one-off when it had lost nothing for
    /// `calmAfter` before it.
    private mutating func lost(now: TimeInterval) {
        if calm(now: now) {
            oneOff = true
            quickLeft = Self.quickRepeats
        }
        lastLossAt = now
    }

    /// A request was made on its behalf: its first (`oneOff`), else one of its quick repeats.
    private mutating func spend() {
        if oneOff {
            oneOff = false
        } else if quickLeft > 0 {
            quickLeft -= 1
        }
    }

    /// Whether the 1 s sweep should ask for a recovery keyframe on this home client's behalf once
    /// the window has gone still (or an earlier request produced no keyframe).
    package func canAskOnSweep(
        needsKeyframe: Bool,
        awaitingFirstKeyframe: Bool,
        inflightFrames: Int,
        pendingBytes: Int
    ) -> Bool {
        needsKeyframe && !awaitingFirstKeyframe
            && inflightFrames == 0 && pendingBytes <= Self.idleBytes
    }

    /// The sweep asked for a keyframe on its behalf (`canAskOnSweep`, `Requests.due`): its next
    /// request is a repeated one (a quick repeat while one is left).
    package mutating func requested() {
        spend()
    }

    /// Records a sent keyframe on the network queue.
    package mutating func keyframeSent(bytes: Int) {
        keyframesInFlight += 1
        keyframeBytesInFlight += bytes
    }

    /// Follows `pendingBytes` down on every send completion (video, catalog, or audio), so a queue
    /// that empties between video frames clears `backlogFloor` immediately.
    package mutating func bytesTaken(pendingBytes: Int) {
        backlogFloor = min(backlogFloor, max(0, pendingBytes))
    }

    /// Marks one in-flight keyframe taken by `NWConnection`; when the last of them finishes, what
    /// remains in `pendingBytes` is the follower wave's initial `backlogFloor`.
    package mutating func keyframeTaken(bytes: Int, pendingBytes: Int) {
        guard keyframesInFlight > 0 else { return }
        keyframesInFlight -= 1
        keyframeBytesInFlight = max(0, keyframeBytesInFlight - bytes)
        if keyframesInFlight == 0 {
            backlogFloor = max(0, pendingBytes)
        }
    }
}
