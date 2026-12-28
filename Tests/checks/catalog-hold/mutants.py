"""Each mutant of CatalogHold.swift, or of its wiring in StreamServer.swift, must fail the check (main.swift). The repository
is never changed (../module.py copies; the server is read from a copy, SILL_CHECK_SERVER). usage: mutants.py ROOT"""
import os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
ROOT = sys.argv[1]
F = "Sources/SillHost/CatalogHold.swift"
SERVER = "Sources/SillHost/StreamServer.swift"
RULE = [
    # what waits, and its order
    ("thumbnails go at once", F, "        case .thumbnail: return ImageBlob.decodeThumbnail(payload).map { .thumbnail($0.windowID) }\n", ""),
    ("the app list waits too", F, "        default: return nil\n        }\n    }\n\n    private var messages", "        case .appList: return .icon(\"\")\n        default: return nil\n        }\n    }\n\n    private var messages"),
    ("a newer one waits beside the older", F, "        if messages.updateValue(message, forKey: item) != nil { return }\n", "        messages[item] = message\n"),
    ("the older one kept", F, "        if messages.updateValue(message, forKey: item) != nil { return }\n", "        if messages[item] != nil { return }\n        messages[item] = message\n"),
    ("the listed apps' icons as they come", F, "        if let i = icons.firstIndex(where: shownApps.contains) { return take(icon: i) }\n", ""),
    ("thumbnails before every other icon", F, "if !thumbnails.isEmpty, icons.isEmpty || !iconsTurn {", "if !thumbnails.isEmpty {"),
    ("thumbnails after every icon", F, "if !thumbnails.isEmpty, icons.isEmpty || !iconsTurn {", "if !thumbnails.isEmpty, icons.isEmpty {"),
    ("a gone window's thumbnail still goes", F, "        thumbnails.removeAll { !there.contains($0) }\n", ""),
    ("the new list's apps ignored", F, "        shownApps = Set(windows.map(\\.app))\n", ""),
    ("a lock drops the icons alone", F, "        defer { messages = [:]; icons = []; thumbnails = [] }\n", "        defer { icons = [] }\n"),
    ("a lock never says an icon was there", F, "        return !icons.isEmpty\n", "        return false\n"),
    ("what went is not counted", F, "        iconsGone += 1\n", ""),
    # the picture first
    ("nothing waits for the picture", F, "        if link.awaitsPicture, now - pictureSince < Self.pictureWait { return 0 }\n", ""),
    ("they wait for a picture for good", F, "        if link.awaitsPicture, now - pictureSince < Self.pictureWait { return 0 }\n", "        if link.awaitsPicture { return 0 }\n"),
    ("a new stream's picture does not come first", F, "mutating func pictureDue(now: Double) { pictureSince = now }", "mutating func pictureDue(now: Double) {}"),
    ("beside a keyframe on its way", F, "let idle = !link.keyframeBusy && link.waiting <= Self.idleBytes", "let idle = link.waiting <= Self.idleBytes"),
    ("behind frames that wait", F, "let idle = !link.keyframeBusy && link.waiting <= Self.idleBytes", "let idle = !link.keyframeBusy"),
    ("the idle mark an eighth", F, "static let idleBytes = 16 * 1024", "static let idleBytes = 2 * 1024"),
    # the strip at once
    ("the strip's as the rest", F, "        if idle || home, strip > 0, iconsGone < Self.stripAtOnce {\n            atOnce = true\n            return min(strip, Self.stripAtOnce - iconsGone)\n        }\n", ""),
    ("all of the strip's, however many", F, "return min(strip, Self.stripAtOnce - iconsGone)", "return strip"),
    ("the strip's beside a keyframe on its way", F, "if idle || home, strip > 0, iconsGone < Self.stripAtOnce {", "if strip > 0, iconsGone < Self.stripAtOnce {"),
    ("the strip's wait behind each other taken for the link's", F, "onTheWay.append((end, now, !atOnce && pace == .paced))", "onTheWay.append((end, now, true))"),
    ("none tells of the link after the strip's", F, "        note(link.reached, now: now)\n        atOnce = false\n", "        note(link.reached, now: now)\n"),
    # how many of the rest at once
    ("no matter how many are on their way", F, "let room = Int(window) - onTheWay.count - unjudged", "let room = Int(window) - unjudged"),
    ("what a relay took makes room", F, "let room = Int(window) - onTheWay.count - unjudged", "let room = Int(window) - onTheWay.count"),
    ("the window all at once", F, "        return max(0, min(room, Int(share), count))\n", "        _ = share\n        return max(0, min(room, count))\n"),
    ("one a look, whatever the link", F, "        return max(0, min(room, Int(share), count))\n", "        _ = share\n        return max(0, min(room, 1, count))\n"),
    ("the window never grows", F, "window = min(window + (growing ? 1 : 0.5), Double(Self.mostAtOnce))", "window = max(window, 1)"),
    ("the window grows without end", F, "window = min(window + (growing ? 1 : 0.5), Double(Self.mostAtOnce))", "window += growing ? 1 : 0.5"),
    ("it doubles after a queue too", F, "        growing = false\n", ""),
    ("the first window is all of them", F, "private(set) var window = 1.0", "private(set) var window = 32.0"),
    ("the window never halves", F, "        window = max(window / 2, 1)\n", ""),
    ("the window halves to nothing", F, "window = max(window / 2, 1)", "window = window / 2"),
    ("halved with each of them", F, "        guard now >= cutUntil else { return }\n", ""),
    ("no rest behind a queue", F, "                restUntil = max(restUntil, now + over)\n", ""),
    ("a rest ten times as long", F, "restUntil = max(restUntil, now + over)", "restUntil = max(restUntil, now + over * 10)"),
    ("a second's queue is next to nothing", F, "static let slack: Double = 0.2", "static let slack: Double = 1"),
    ("the quickest remembered for good", F, "            if times.count > Self.remembered { times.removeFirst() }\n", ""),
    # whose word
    ("a relay's word is the device's", F, "guard reached != nil, took >= (trips.min() ?? 0) / 2 else {", "guard reached != nil else {"),
    ("TCP never believed", F, "took >= (trips.min() ?? 0) / 2 else {", "took >= 1e9 else {"),
    ("TCP that says nothing is believed", F, "guard reached != nil, took >= (trips.min() ?? 0) / 2 else {", "guard took >= (trips.min() ?? 0) / 2 else {"),
    ("the rest before the device's first report", F, "        if trips.isEmpty, now - began < Self.reportsWithin { return 0 }\n", ""),
    ("a device that never reports gets one every 3 s for good", F, "if trips.isEmpty, now - began < Self.reportsWithin { return 0 }", "if trips.isEmpty { return 0 }"),
    ("arrivals noted only when the next may go", F, "        note(link.reached, now: now)\n        atOnce = false\n        guard !isEmpty else { return 0 }\n", "        atOnce = false\n        guard !isEmpty, !link.keyframeBusy else { return 0 }\n        note(link.reached, now: now)\n"),
    # the reports
    ("a late report changes nothing", F, "            late = true\n            return\n", "            return\n"),
    ("late four times as far off", F, "static let lateBy: Double = 0.25", "static let lateBy: Double = 1"),
    ("a second without an answer is fine", F, "guard rttMs >= 0, trip <= lowest + Self.lateBy else {", "guard trip <= lowest + Self.lateBy else {"),
    ("late for good", F, "        if late { late = false; unjudged = 0; return }\n", "        if late { return }\n"),
    ("halved at every late report", F, "            if !late { cut(now: now) }\n", "            cut(now: now)\n"),
    ("the lowest remembered for good", F, "            if trips.count > Self.reportsRemembered { trips.removeFirst() }\n", ""),
    ("a report judges whatever it speaks of", F, "guard unjudged > 0, now - unjudgedSince >= Self.reportAfter + lowest else { return }", "guard unjudged > 0 else { return }"),
    ("no report makes room", F, "        unjudged = 0\n        window = min(window * 2, Double(Self.mostAtOnce))\n", "        window = min(window * 2, Double(Self.mostAtOnce))\n"),
    ("a report never lets more go", F, "        unjudged = 0\n        window = min(window * 2, Double(Self.mostAtOnce))\n", "        unjudged = 0\n"),
    # a link that never rests
    ("nothing ever goes on a link that never rests", F, "        if now - waitingSince >= (strip > 0 ? Self.mostWaitListed : Self.mostWait) { return 1 }\n", ""),
    ("the strip's icons wait as long as the rest", F, "(strip > 0 ? Self.mostWaitListed : Self.mostWait)", "Self.mostWait"),
    ("the rest go as often as the strip's", F, "(strip > 0 ? Self.mostWaitListed : Self.mostWait)", "Self.mostWaitListed"),
    ("…timed from the connection", F, "        if messages.isEmpty { waitingSince = now }\n", ""),
    ("…one at every look from then on", F, "        if pace != .open { onTheWay.append((end, now, !atOnce && pace == .paced)) }\n        waitingSince = now\n", "        if pace != .open { onTheWay.append((end, now, !atOnce && pace == .paced)) }\n"),
    # at home, the link tried first
    ("at home all at once, as it was", F, "pace = home ? .trying : .paced", "pace = home ? .open : .paced"),
    ("at home as away from the start", F, "pace = home ? .trying : .paced", "pace = .paced"),
    ("away tried too", F, "pace = home ? .trying : .paced", "pace = .trying"),
    ("the first sixteen to try it", F, "static let tryFirst = 4", "static let tryFirst = 16"),
    ("never twice as many", F, "                tries *= 2\n", ""),
    ("a second to be there", F, "static let tryBack: Double = 0.125", "static let tryBack: Double = 1"),
    ("good where the rest takes 5 s", F, "static let openWithin: Double = 0.5", "static let openWithin: Double = 5"),
    ("good where it takes a twentieth of a second alone", F, "static let openWithin: Double = 0.5", "static let openWithin: Double = 0.05"),
    ("good by what has gone, not by what waits", F, "let rest = messages.values.reduce(0) { $0 + $1.count }", "let rest = t.bytes"),
    ("weak for good on a link TCP is silent about", F, "guard let reached = link.reached else { return open() }", "guard let reached = link.reached else { return 0 }"),
    ("tried beside a keyframe", F, "guard !link.keyframeBusy, link.waiting <= Self.idleBytes else {\n            guard now", "guard link.waiting <= Self.idleBytes else {\n            guard now"),
    ("tried behind frames that wait", F, "guard !link.keyframeBusy, link.waiting <= Self.idleBytes else {\n            guard now", "guard !link.keyframeBusy else {\n            guard now"),
    ("tried for good beside a keyframe", F, "            guard now - waitingSince >= Self.tryFor else { return 0 }\n", "            return 0\n"),
    ("the strip's wait for a rest on a weak link at home", F, "if idle || home, strip > 0,", "if idle, strip > 0,"),
    ("what went to try it not weighed", F, "        trialBytes += message?.count ?? 0\n", ""),
    # the line
    ("the line counts what waits", F, "the last of \\(hold.iconsGone) icon", "the last of \\(hold.count) icon"),
    ("the line's seconds rounded", F, "went \\(tenths / 10).\\(tenths % 10) s after", "went \\(tenths / 10) s after"),
]
WIRING = [
    ("on a good link at home they wait too", "        guard client.catalog.pace != .open else { return false }\n        guard !client.evicted else { return true }\n", "        guard !client.evicted else { return true }\n"),
    ("at home they go at once", "        guard client.catalog.pace != .open else { return false }\n        guard !client.evicted else { return true }\n", "        guard client.route.isRemote else { return false }\n        guard !client.evicted else { return true }\n"),
    ("a device at home begins as one away", "CatalogHold(now: ProcessInfo.processInfo.systemUptime, home: !client.route.isRemote)", "CatalogHold(now: ProcessInfo.processInfo.systemUptime)"),
    ("a keyframe on its way at home unsaid", " || client.homePacing.keyframesInFlight > 0 || client.imageBusy\n", " || client.imageBusy\n"),
    ("a frame dropped for icons at home", "inflight: client.inflight - client.catalogInflight,", "inflight: client.inflight,"),
    ("one that went never uncounted", "            if held { client.catalogInflight -= 1 }\n", ""),
    ("the look stays quick for good", "        catalogTimer?.schedule(deadline: .now() + every,", "        _ = (deadline: DispatchTime.now() + every,"),
    ("the catalog's icons go at once", "            if let item, holds(item, data, for: client) { return }      // the picture first (CatalogHold)\n", ""),
    ("the unlock's icons go at once", "                if let item, holds(item, data, for: client) { continue }            // the picture first\n", ""),
    ("a pass of thumbnails goes at once", "                if let item, holds(item, data, for: client) { continue }\n                // Nobody sees", "                // Nobody sees"),
    ("the lock lets what waits go", "                withheld(client.catalog.drop() ? .appIcon : .thumbnail, for: id)\n                continue\n", ""),
    ("the lock drops them, the unlock never told", "withheld(client.catalog.drop() ? .appIcon : .thumbnail, for: id)", "_ = client.catalog.drop()"),
    ("a keyframe on its way unsaid", "keyframeBusy: !client.keyframesInFlight.isEmpty || client.homePacing", "keyframeBusy: client.homePacing"),
    ("the picture taken for there", "awaitsPicture: client.awaitingFirstKeyframe,", "awaitsPicture: false,"),
    ("what goes is not noted", "                client.catalog.went(end: client.handed, now: now)\n", ""),
    ("the line waits for the thumbnails too", "if !client.catalog.iconsWait, !client.catalogSaid,", "if client.catalog.isEmpty, !client.catalogSaid,"),
    ("the line on a good link at home too", "client.catalog.iconsGone > 0, client.catalog.pace == .paced {", "client.catalog.iconsGone > 0 {"),
    ("the look goes on for good", "        if !waits { catalogTimer?.cancel(); catalogTimer = nil; return }\n", ""),
    ("a device admitted keeps the hold it was made with", "        client.catalog = CatalogHold(now: ProcessInfo.processInfo.systemUptime, home: !client.route.isRemote)\n", ""),
    ("a new stream's picture not awaited", "                client.catalog.pictureDue(now: ProcessInfo.processInfo.systemUptime)\n", ""),
    ("the reports lost", "                        client.catalog.reported(rttMs: stats.rttMs, now: ProcessInfo.processInfo.systemUptime)\n", ""),
    ("what the connection has not taken counts as there", "return client.handed - client.pendingBytes - Int(tcp.availableSendBuffer)", "return client.handed - Int(tcp.availableSendBuffer)"),
    ("the sound not counted as handed", "        if client.pendingBytes == 0 { client.lastProgressAt = client.lastSentAt }\n        client.handed += Self.wireBytes(data.count)\n", "        if client.pendingBytes == 0 { client.lastProgressAt = client.lastSentAt }\n"),
    ("a Connection Test's padding not counted as handed", "            client.handed += Self.wireBytes(count)\n", ""),
    ("they go beside a Connection Test", "!client.evicted, !client.testHolds else { continue }\n            // Frames go", "!client.evicted else { continue }\n            // Frames go"),
    ("before the keyframe a picture comes back with", "\n                || now - client.pictureBackAt < CatalogHold.pictureWait\n", "\n"),
    ("the list's apps unsaid", "            listed(client.viewsOffConsole ? view : plain, to: [client])\n", ""),
]
ok = module.mutate("catalog-hold", RULE, ROOT)
caught = 0
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "check")
    built, log = module.build("catalog-hold", ROOT, exe)
    if not built: sys.exit(log)
    text = open(os.path.join(ROOT, SERVER)).read()
    for name, old, new in WIRING:
        if text.count(old) != 1:
            print(f"NOT APPLIED {name}: pattern found {text.count(old)} times"); continue
        copy = os.path.join(t, "server.swift")
        open(copy, "w").write(text.replace(old, new))
        os.environ["SILL_CHECK_SERVER"] = copy
        code, out = module.run(exe)
        failed = [l[5:] for l in out.splitlines() if l.startswith("FAIL")]
        caught += code != 0
        print(f"{'caught' if code != 0 else 'MISSED'} {name}: {len(failed)} failing" + (f", e.g. {failed[0][:110]}" if failed else ""))
total = len(RULE) + len(WIRING)
print(f"{(len(RULE) if ok else 0) + caught} of {total} mutants caught")
sys.exit(0 if ok and caught == len(WIRING) else 1)
