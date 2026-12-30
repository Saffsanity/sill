// LaunchedApp (Sources/SillHost/LaunchedApp.swift): see run.sh. argument: StreamCoordinator.swift, read as text.
import Foundation

var fails = 0, passes = 0
func check(_ ok: Bool, _ what: String) {
    if ok { passes += 1 } else { fails += 1; print("FAIL \(what)") }
}

// MARK: Its rules

var a = LaunchedApp("com.a", at: 100)
check(a.look(listed: false, switching: false, now: 100.5) == .waits && !a.looksAgain(now: 100.5), "no window yet: waited for, by the list's changes alone")
check(a.look(listed: true, switching: false, now: 129.9) == .streams, "its window within 30 s streams")
check(a.look(listed: true, switching: false, now: 130) == .over, "its window after 30 s does not")
check(a.look(listed: false, switching: false, now: 130) == .over, "no window in 30 s: waited for no more")
check(a.look(listed: true, switching: true, now: 130) == .over, "over, whatever the picture does")
check(!a.looksAgain(now: 129.9) && a.looksAgain(now: 130), "the poll looks once its 30 s are over")
check(a.look(listed: true, switching: true, now: 101) == .later && a.looksAgain(now: 101), "a window that shows during a change is looked at again")
check(a.look(listed: true, switching: false, now: 103) == .streams, "and streams once the change is over")
check(a.look(listed: true, switching: true, now: 104) == .later && a.look(listed: false, switching: false, now: 105) == .waits, "one that went again meanwhile: waited for")
check(LaunchedApp.seconds == 30, "as long as an app waited for on the Desktop")

let b = LaunchedApp("com.b", at: 100)
check(b.ends(picked: 101, desktop: false, streams: true) && b.ends(picked: 101, desktop: false, streams: false), "a window picked after it ends it")
check(b.ends(picked: 100, desktop: false, streams: true), "at the same moment too")
check(b.ends(picked: 101, desktop: true, streams: true), "the Desktop picked while something streams ends it")
check(!b.ends(picked: 101, desktop: true, streams: false), "the Desktop asked for while nothing streams, as a device does by itself, does not")
check(!b.ends(picked: 99, desktop: false, streams: true) && !b.ends(picked: 99, desktop: true, streams: true), "a pick made before it, which waited its turn, does not")
check(LaunchedApp.expiredLine(app: "Pages") == "Open: Pages showed no window within 30 s; one it opens later is not streamed by itself.", "the line")

// MARK: The sequences a person sees, by a stand-in for the coordinator; `old`: as it was until 2026-12-30

struct Mac {
    let old: Bool
    var now = 0.0, streams: String?, switching = false, listed: [String] = []
    var app: LaunchedApp?, was: String?, kept: (String, Double)?
    init(old: Bool) { self.old = old }

    mutating func open(_ id: String) { app = LaunchedApp(id, at: now); was = id }
    mutating func pick(_ s: String, asked: Double? = nil) {
        let at = asked ?? now
        if app?.ends(picked: at, desktop: s == "Desktop", streams: streams != nil) == true { app = nil }
        if switching { kept = (s, at); return }
        streams = s
    }
    mutating func lastLeaves() { streams = nil; app = nil }
    /// A change of the window list, or the poll (every 2 s) that finds none.
    mutating func looks(changed: Bool) {
        if old {
            guard changed, let w = was, listed.contains(w) else { return }
            was = nil
            if !switching { streams = w }
            return
        }
        guard let wish = app, changed || wish.looksAgain(now: now) else { return }
        switch app?.look(listed: listed.contains(wish.bundleID), switching: switching, now: now) {
        case .streams?: app = nil; streams = wish.bundleID
        case .over?: app = nil
        default: break
        }
    }
    mutating func shows(_ id: String) { listed.append(id); looks(changed: true) }
    mutating func pass(_ seconds: Double) { let end = now + seconds; while now < end { now += 2; looks(changed: false) } }
    mutating func changeEnds() {
        switching = false
        if let (s, at) = kept { kept = nil; pick(s, asked: at) }
    }
}
/// The end a person wants, from the rule now; the rule as it was gives another where `wasWrong`.
func play(_ what: String, wants: String?, wasWrong: Bool, _ steps: (inout Mac) -> Void) {
    var new = Mac(old: false), old = Mac(old: true)
    steps(&new); steps(&old)
    check(new.streams == wants, "\(what): shows \(new.streams ?? "nothing"), wanted \(wants ?? "nothing")")
    check((old.streams != wants) == wasWrong, "\(what): the old rule showed \(old.streams ?? "nothing")")
}
play("an app opened, its window two seconds later", wants: "Pages", wasWrong: false) { m in
    m.streams = "Safari"; m.open("Pages"); m.pass(2); m.shows("Pages")
}
play("a slow app opened, another window tapped while it starts", wants: "Notes", wasWrong: true) { m in
    m.streams = "Safari"; m.open("Xcode"); m.pass(4); m.pick("Notes"); m.pass(4); m.shows("Xcode")
}
play("a menu bar app opened, which shows a window an hour later", wants: "Safari", wasWrong: true) { m in
    m.streams = "Safari"; m.open("MenuApp"); m.pass(3600); m.shows("MenuApp")
}
play("an app opened, the device gone, another one come", wants: "Desktop", wasWrong: true) { m in
    m.streams = "Safari"; m.open("Pages"); m.lastLeaves(); m.pass(4); m.pick("Desktop"); m.shows("Pages")
}
play("an app opened as a connection begins, the device's own ask for the Desktop after it", wants: "Pages", wasWrong: false) { m in
    m.open("Pages"); m.pick("Desktop"); m.pass(2); m.shows("Pages")
}
play("a window that shows while the picture is changing", wants: "Pages", wasWrong: true) { m in
    m.streams = "Safari"; m.open("Pages"); m.pass(2); m.switching = true; m.shows("Pages"); m.changeEnds(); m.pass(2)
}
play("a window tapped during a restart, then an app opened: the later wish", wants: "Pages", wasWrong: false) { m in
    m.streams = "Safari"; m.switching = true; m.pick("Notes"); m.now += 1; m.open("Pages"); m.now += 1; m.changeEnds(); m.pass(2); m.shows("Pages")
}
play("an app opened, then a window tapped during a restart: the later wish", wants: "Notes", wasWrong: true) { m in
    m.streams = "Safari"; m.open("Pages"); m.pass(2); m.switching = true; m.pick("Notes"); m.changeEnds(); m.pass(2); m.shows("Pages")
}

// MARK: The coordinator goes by it

let text = (try? String(contentsOfFile: CommandLine.arguments.dropFirst().first ?? "", encoding: .utf8)) ?? ""
/// The text of a function or a closure: from its first line to the line that ends it, at its own indent.
func part(_ first: String) -> String {
    guard let from = text.range(of: first) else { check(false, "found: \(first)"); return "" }
    let start = text[..<from.lowerBound].lastIndex(of: "\n").map(text.index(after:)) ?? text.startIndex
    let indent = String(text[start...].prefix { $0 == " " })
    guard let to = text[from.upperBound...].range(of: "\n" + indent + "}") else { check(false, "ends: \(first)"); return "" }
    return String(text[from.lowerBound..<to.lowerBound])
}
let pick = part("private func handlePick(")
let ends = "if pendingLaunch?.ends(picked: asked, desktop: source == .desktop, streams: active != .none) == true { pendingLaunch = nil }"
check(pick.range(of: ends).map { a in pick.range(of: "if switching {").map { a.upperBound < $0.lowerBound } ?? false } ?? false, "a pick ends it, one that has to wait too")
check(pick.contains("pickArrivedWhileSwitching = source; pickArrivedWhy = why; pickArrivedAt = asked"), "a pick that waits keeps when it was made")
check(pick.contains("await handlePick(source, why: why, asked: asked, caller: caller)"), "so does one of a window coming out of the Dock")
check(text.contains("await self.handlePick(pick, why: pickWhy, asked: pickAt)"), "and is judged by that when its turn comes")
check(part("server.onClientCountChanged = {").contains("if count == 0 { self.pendingLaunch = nil }"), "the last device's leaving ends it")
check(part("private func lockChanged() async {").contains("pendingLaunch = nil"), "the lock ends it")
let launch = part("private func launchAsBefore(")
check(launch.contains("pendingLaunch = LaunchedApp(bundleID, at: CFAbsoluteTimeGetCurrent())"), "a launch begins it")
check(launch.contains("if self?.pendingLaunch?.bundleID == bundleID { self?.pendingLaunch = nil }"), "a launch that failed ends it")
let look = part("private func launchedLooked(")
check(look.contains("look(listed: w != nil, switching: switching, now: CFAbsoluteTimeGetCurrent())"), "a look asks the rule, a change under way included")
check(look.components(separatedBy: "pendingLaunch = nil").count == 3 && look.contains("case .waits?, .later?, nil:\n            return false"), "a window kept for later leaves it")
check(look.components(separatedBy: "why: .launched)").count == 2 && text.components(separatedBy: "why: .launched)").count == 2, "nothing else picks an opened app's window")
check(part("private func windowsChanged(").contains("if await launchedLooked(infos) { return }"), "a change of the list looks")
let polled = part("private func catalogPolled() {")
check(polled.contains("if let app = pendingLaunch, app.looksAgain(now: CFAbsoluteTimeGetCurrent()) {\n            Task { @MainActor in _ = await self.launchedLooked(self.catalog.infos) }"), "the poll looks where the rule says")

print(fails == 0 ? "launched-app: all \(passes) checks passed" : "launched-app: \(fails) of \(passes + fails) checks FAILED")
exit(fails == 0 ? 0 : 1)
