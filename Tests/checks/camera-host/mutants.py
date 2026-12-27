"""CameraHostPolicy and MediaBacklog mutants (Sources/SillHost/CameraHostPolicy.swift, …): each must compile and make
camera-host/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
F = "Sources/SillHost/CameraHostPolicy.swift"
T = "Sources/SillHost/CameraTestHook.swift"
B = "Sources/SillHost/MediaBacklog.swift"
W = "Sources/SillHost/CameraWatch.swift"
M = [
    ("no time kept for an offer's grace", F, "sessions.isEmpty && offers.isEmpty", "sessions.isEmpty"),
    ("no time kept for a session", F, "sessions.isEmpty && offers.isEmpty", "offers.isEmpty"),
    ("time kept with nothing to count", F, "sessions.isEmpty && offers.isEmpty", "false"),
    # What waits for the receivers.
    ("any message but a frame waits, however long", B, "        return !sample && size <= small && pending + size <= most + reserve", "        return !sample"),
    ("small messages without end", B, "size <= small && pending + size <= most + reserve", "size <= small"),
    ("long messages in the small ones' room", B, "!sample && size <= small && pending", "!sample && pending"),
    ("frames in the small messages' room", B, "        return !sample && size", "        return size"),
    ("a format dropped while frames fill it", B, "        return !sample && size <= small && pending + size <= most + reserve", "        return false"),
    ("a byte past the bound", B, "        if pending + size <= most { return true }", "        if pending <= most { return true }"),
    # What a device says before its session is there.
    ("an early offer thrown away", B, "        held[id] = mine + [(now, message)]\n        return true", "        return false"),
    ("early frames kept", B, "        guard !sample, size <= small else { return false }", "        guard size <= small else { return false }"),
    ("early messages of any length", B, "        guard !sample, size <= small else { return false }", "        guard !sample else { return false }"),
    ("early messages without end", B, "guard mine.count < Self.perConnection, held", "guard held"),
    ("any number of early connections", B, "mine.count < Self.perConnection, held[id] != nil || held.count < Self.connections else", "mine.count < Self.perConnection else"),
    ("a full house lets none add", B, "held[id] != nil || held.count < Self.connections", "held.count < Self.connections"),
    ("only the newest early message", B, "        held[id] = mine + [(now, message)]", "        held[id] = [(now, message)]"),
    ("early messages newest first", B, "        held[id] = mine + [(now, message)]", "        held[id] = [(now, message)] + mine"),
    ("early messages read however old", B, "        (held.removeValue(forKey: id) ?? []).filter { now - $0.at < Self.lifetime }.map(\\.message)", "        (held.removeValue(forKey: id) ?? []).map(\\.message)"),
    ("early messages read twice", B, "        (held.removeValue(forKey: id) ?? [])", "        (held[id] ?? [])"),
    ("early messages never let go", B, "            return left.isEmpty ? nil : left", "            return list"),
    # Who may.
    ("refusal: a locked Mac takes the camera", F, "        if !unlocked { return .locked }\n", ""),
    ("refusal: an unpaired key takes it", F, "        if !s.paired || s.key == nil { return .unpaired }", "        if s.key == nil { return .unpaired }"),
    ("refusal: the switch off takes it", F, "        if !switchOn { return .off }\n", ""),
    ("refusal: a refusal's line every time", F, "        if now - (s.refusalLineAt[r] ?? -.infinity) >= Self.refusalLineSpacing {", "        if now - (s.refusalLineAt[r] ?? -.infinity) >= 0 {"),
    # The holder.
    ("a claim takes nothing from a holder", F, "        if f.claim == true, holder != key {", "        if f.claim == true, holder == nil {"),
    ("an offer takes the camera from its holder", F, "        } else if holder == nil {\n            holder = key\n        }", "        } else {\n            holder = key\n        }"),
    ("a holder kept without its offer", F, "        if let h = holder, offers[h] == nil { holder = nil }\n", ""),
    ("a freed camera to the oldest offer", F, "                .max { ($0.value.since, $0.key) < ($1.value.since, $1.key) }", "                .min { ($0.value.since, $0.key) < ($1.value.since, $1.key) }"),
    ("a claim never refreshes the offer's place", F, "            if f.claim == true { o.since = now }\n", ""),
    ("the grace three times as long", F, "        if let left = o.leftAt { return now - left < Self.grace }", "        if let left = o.leftAt { return now - left < Self.grace * 3 }"),
    ("an offer stands for ever once the camera is back", F, "        return o.said >= availableSince || now - availableSince < Self.grace", "        return true"),
    # Wanted, kind 16, the demand.
    ("wanted without an app", F, "        guard refusal(id) == nil, app != nil, let key", "        guard refusal(id) == nil, let key"),
    ("another said as idle", F, "        if let h = holder, h != s.key { return CameraState(state: CameraState.another, holder: holderName) }\n", ""),
    ("inUse without the app's name", F, "        if wanted(id) { return CameraState(state: CameraState.inUse, app: app?.name) }", "        if wanted(id) { return CameraState(state: CameraState.inUse) }"),
    ("no keyframe when wanted anew", F, "            if w { sendDemand(id, keyframe: !(sessions[id]?.wasWanted ?? false), at: now, into: &out) }", "            if w { sendDemand(id, keyframe: false, at: now, into: &out) }"),
    ("a size change asks nothing", F, "        guard keyframe || s.demand != d else { return }", "        guard keyframe else { return }"),
    ("a demand to a device that reads none", F, "        guard s.reads else { return }\n        token += 1", "        token += 1"),
    ("away at the home size", F, "        if s.away, w > Self.awayMaxWidth || h > Self.awayMaxHeight {", "        if false, w > Self.awayMaxWidth || h > Self.awayMaxHeight {"),
    ("away at the home bitrate", F, "        let ceiling = s.away ? min(Self.awayMaxBitrate, Self.homeBitrate(width: w, height: h, fps: fps)) : Self.homeBitrate(width: w, height: h, fps: fps)",
     "        let ceiling = Self.homeBitrate(width: w, height: h, fps: fps)"),
    ("the app's rate past 30", F, "        let fps = min(max(a.fps, CameraCodec.rates.lowerBound), CameraCodec.rates.upperBound)", "        let fps = a.fps"),
    ("a keyframe asked at every failed decode", F, "now - (keyframeAskedAt[key] ?? -.infinity) >= Self.keyframeSpacing {", "now - (keyframeAskedAt[key] ?? -.infinity) >= 0 {"),
    # Epochs, frames and rates.
    ("an old epoch kept when no longer wanted", F, "                if sessions[id]?.wasWanted == true { sessions[id]?.epoch = nil }\n", ""),
    ("frames of any epoch", F, "        guard sessions[id]?.epoch?.epoch == epoch else { return (false, [.count(\"cam.dropped.epoch\")]) }\n", ""),
    ("frames from a session not wanted", F, "        guard wanted(id) else { return (false, [.count(\"cam.dropped.notWanted\")]) }\n", ""),
    ("no frame rate", F, "        guard countWithinRate(id, frames: true, at: now) else { return (false, [.count(\"cam.dropped.rate\")]) }\n", ""),
    ("59 frames a second", F, "ok = s.framesThisSecond <= Self.maxFramesPerSecond", "ok = s.framesThisSecond < Self.maxFramesPerSecond"),
    ("no format rate", F, "        guard countWithinRate(id, frames: false, at: now) else { out.append(.count(\"cam.dropped.rate\")); return }\n", ""),
    # What Sill Camera shows; the bitrates.
    ("the device shown while locked", F, "        let f: Feed = !available ? .unavailable :", "        let f: Feed = !switchOn ? .unavailable :"),
    ("a pause not shown", F, "holder.map { .device(name: name(ofKey: $0), pause: offers[$0]?.pause) } ?? .waiting", "holder.map { .device(name: name(ofKey: $0), pause: nil) } ?? .waiting"),
    ("1080p at the 720p rate", F, "        return min(4_000_000, max(300_000, Int(rate.rounded())))", "        return min(2_500_000, max(300_000, Int(rate.rounded())))"),
    # The TEST ONLY hook.
    ("the hook taken by any host", T, "        guard testHost else { return (nil, \"\\(variable) ignored: only a --synthetic test host takes it, never Sill.app.\") }\n", ""),
    ("odd sides in a script", T, "guard w >= 16, w <= 1920, w % 2 == 0, h >= 16, h <= 1920, h % 2 == 0 else { return nil }", "guard w >= 16, w <= 1920, h >= 16, h <= 1920 else { return nil }"),
    ("the stand-in app never taken", T, "        if raw == \"app\" { return .app(nil) }\n", ""),
    ("the stand-in app's folder read as the frames'", T, "        return kind == \"app:\" ? .app(dir) : .dump(dir)", "        return .dump(dir)"),
    # The log's line on what the app sees (2026-12-22).
    ("a second of a camera that paused", F, "        guard let h = holder, let o = offers[h], o.pause == nil, let id = o.session, wanted(id) else { return nil }", "        guard let h = holder, let o = offers[h], let id = o.session, wanted(id) else { return nil }"),
    ("a second of a camera nobody asked", F, "o.pause == nil, let id = o.session, wanted(id) else { return nil }", "o.pause == nil, let id = o.session else { return nil }"),
    ("the picture never said", W, "            if !pictureSaid, picture >= Self.pictureAfter {", "            if false, picture >= Self.pictureAfter {"),
    ("the picture said each second", W, "                pictureSaid = true\n", ""),
    ("the picture said at its first second", W, "    static let pictureAfter = 2", "    static let pictureAfter = 1"),
    ("words said at their first second", W, "    static let wordsAfter = 3", "    static let wordsAfter = 1"),
    ("words said each second", W, "            stepSaid = found.step\n", ""),
    ("words said once for good", W, "            guard found.step != stepSaid else { return nil }", "            guard stepSaid == nil else { return nil }"),
    ("nothing arriving called undecoded", W, "        if s.arrived == 0 { return (.arrive, \"\") }\n", ""),
    ("nothing decoded called not handed over", W, "        if s.decoded == 0 { return (.decode, \", none decoded\") }\n", ""),
    ("nothing handed over called Sill Camera's", W, "        if s.handed == 0 { return (.hand, \", \\(s.decoded) decoded, none handed to Sill Camera\") }\n", ""),
    ("the last use remembered", W, "        guard let s else {\n            self = CameraWatch()\n            return nil\n        }", "        guard let s else { return nil }"),
    ("one device's line for the next", W, "        if s.device != device {\n            self = CameraWatch()\n            device = s.device\n        }", "        device = s.device"),
    ("the words' count kept over a picture", W, "            words = 0\n            stepSaid = nil\n", "            stepSaid = nil\n"),
    ("the picture's count kept over words", W, "            picture = 0\n            slow = 0\n", "            slow = 0\n"),
    ("seconds with no word of it counted through", W, "            picture = 0\n            words = 0\n            slow = 0\n            return nil\n", "            return nil\n"),
    ("slow never said", W, "            slow = s.arrived * 2 < s.asked ? slow + 1 : 0", "            slow = 0"),
    ("half the rate is slow", W, "s.arrived * 2 < s.asked", "s.arrived * 2 <= s.asked + 2"),
    ("slow said every second", W, "                slowSaidAt = now\n", ""),
    ("one slow second is slow", W, "    static let slowAfter = 5", "    static let slowAfter = 1"),
    ("a script in the order written", T, "        return steps.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\\.element)", "        return steps"),
]
sys.exit(0 if module.mutate("camera-host", M, sys.argv[1]) else 1)
