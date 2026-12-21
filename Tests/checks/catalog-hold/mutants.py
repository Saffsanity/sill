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
    ("beside a keyframe on its way", F, "if link.keyframeBusy || late ||", "if late ||"),
    ("behind frames that wait", F, "|| link.waiting > Self.idleBytes || !settled(now: now)", "|| !settled(now: now)"),
    ("the idle mark an eighth", F, "static let idleBytes = 16 * 1024", "static let idleBytes = 2 * 1024"),
    # the rounds
    ("a round while the last is on its way", F, " || !settled(now: now) { return 0 }", " { _ = settled(now: now); return 0 }"),
    ("rounds never grow", F, "quick ? min(size * 2, Self.mostAtOnce) : max(size / 2, 1)", "quick ? 1 : max(size / 2, 1)"),
    ("rounds grow without end", F, "quick ? min(size * 2, Self.mostAtOnce) : max(size / 2, 1)", "quick ? size * 2 : max(size / 2, 1)"),
    ("rounds never shrink", F, "quick ? min(size * 2, Self.mostAtOnce) : max(size / 2, 1)", "min(size * 2, Self.mostAtOnce)"),
    ("rounds shrink to nothing", F, "quick ? min(size * 2, Self.mostAtOnce) : max(size / 2, 1)", "quick ? min(size * 2, Self.mostAtOnce) : size / 2"),
    ("the first round is all of them", F, "    private(set) var size = 1\n", "    private(set) var size = 32\n"),
    ("quick by half a second", F, "static let quickBy: Double = 0.1", "static let quickBy: Double = 0.5"),
    ("the quickest remembered for good", F, "        if times.count > Self.remembered { times.removeFirst() }\n", ""),
    # whose word
    ("a relay's word is the device's", F, "        return took * 1000 >= Double(lowest) / 2\n", "        return true\n"),
    ("TCP never believed", F, "        return took * 1000 >= Double(lowest) / 2\n", "        return false\n"),
    ("a relay on this Mac believed before a report", F, "return !relayed || now - began >= Self.reportsWithin", "return true"),
    ("nobody believed before a report", F, "return !relayed || now - began >= Self.reportsWithin", "return now - began >= Self.reportsWithin"),
    ("the answer timed when it is looked at", F, "        guard var r = round, r.took == nil else { return }\n", "        guard var r = round else { return }\n"),
    # the reports
    ("a late report changes nothing", F, "            late = true\n            return\n", "            return\n"),
    ("late twice as far off", F, "static let lateBy = 250", "static let lateBy = 500"),
    ("a second without an answer is fine", F, "        guard rttMs >= 0, rttMs <= lowest + Self.lateBy else {\n", "        guard rttMs <= lowest + Self.lateBy else {\n"),
    ("late for good", F, "        if late { late = false; round = nil; return }\n", "        if late { return }\n"),
    ("halved at every late report", F, "            if !late { judged(quick: false) }\n", "            judged(quick: false)\n"),
    ("the lowest remembered for good", F, "            if trips.count > Self.reportsRemembered { trips.removeFirst() }\n", ""),
    ("a report judges whatever it speaks of", F, ",\n              now - r.went >= Self.reportAfter + Double(lowest) / 1000 else { return }", " else { return }"),
    ("no report judges a round", F, "              now - r.went >= Self.reportAfter + Double(lowest) / 1000 else { return }\n        judged(quick: true)\n", "              now - r.went >= Self.reportAfter + Double(lowest) / 1000 else { return }\n"),
    ("a fine report ends a round TCP says is on its way", F, "guard let r = round, r.unsaid || r.took.map({ !isTheDevices($0, now: now) }) == true,", "guard let r = round,"),
    # a link that never rests
    ("nothing ever goes on a link that never rests", F, "        if now - waitingSince >= Self.mostWait { return 1 }\n", ""),
    ("…timed from the connection", F, "        if messages.isEmpty { waitingSince = now }\n", ""),
    ("…one at every look from then on", F, "        round = Round(end: end, went: now)\n        waitingSince = now\n", "        round = Round(end: end, went: now)\n"),
    # the line
    ("the line without the thumbnails", F, "the last of \\(icons)\\(thumbnails) went", "the last of \\(icons) went"),
]
WIRING = [
    ("at home they wait too", "        guard client.route.isRemote else { return false }\n        guard !client.evicted else { return true }\n", "        guard !client.evicted else { return true }\n"),
    ("the catalog's icons go at once", "            if let item, holds(item, data, for: client) { return }      // away: the picture first (CatalogHold)\n", ""),
    ("the unlock's icons go at once", "                if let item, holds(item, data, for: client) { continue }            // away: the picture first\n", ""),
    ("a pass of thumbnails goes at once", "                if let item, holds(item, data, for: client) { continue }\n                if message.kind == .parameterSets, !client.route.isRemote {\n", "                if message.kind == .parameterSets, !client.route.isRemote {\n"),
    ("the lock lets what waits go", "                withheld(client.catalog.drop() ? .appIcon : .thumbnail, for: id)\n                continue\n", ""),
    ("the lock drops them, the unlock never told", "withheld(client.catalog.drop() ? .appIcon : .thumbnail, for: id)", "_ = client.catalog.drop()"),
    ("a keyframe on its way unsaid", "keyframeBusy: !client.keyframesInFlight.isEmpty || client.imageBusy", "keyframeBusy: client.imageBusy"),
    ("the picture taken for there", "awaitsPicture: client.awaitingFirstKeyframe,", "awaitsPicture: false,"),
    ("the round not noted", "            client.catalog.went(end: client.handed, now: now)\n", ""),
    ("the look goes on for good", "        if !waits { catalogTimer?.cancel(); catalogTimer = nil }\n", ""),
    ("a relay on this Mac unknown", "CatalogHold(relayed: client.route.origin == .relay, now:", "CatalogHold(relayed: false, now:"),
    ("a new stream's picture not awaited", "                client.catalog.pictureDue(now: ProcessInfo.processInfo.systemUptime)\n", ""),
    ("the reports lost", "                            client.catalog.reported(rttMs: stats.rttMs, now: ProcessInfo.processInfo.systemUptime)\n", ""),
    ("what the connection has not taken counts as there", "return client.handed - client.pendingBytes - Int(tcp.availableSendBuffer)", "return client.handed - Int(tcp.availableSendBuffer)"),
    ("the sound not counted as handed", "        if client.pendingBytes == 0 { client.lastProgressAt = client.lastSentAt }\n        client.handed += Self.wireBytes(data.count)\n", "        if client.pendingBytes == 0 { client.lastProgressAt = client.lastSentAt }\n"),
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
