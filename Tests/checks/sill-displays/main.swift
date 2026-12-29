import Foundation

// Every display Sill makes goes through one manager, SillDisplays (docs/virtual-desktop-plan.md §9 as revised
// 2026-11-18, phase 2b): the roles' identities, which macOS remembers a display by and DesktopDisplays.role tells Sill's
// two displays apart by (pure: Sources/SillHost/SillDisplayRole.swift, compiled with StreamProtocol's
// DesktopDisplays.swift and DisplayMakeGuard.swift), and the wiring, read as text in the repository given as the first
// argument: no display made anywhere else in the host (but its own self test's), each role's display made, waited for,
// listed, lost and removed there, the guard's marker around each make, the stage's IDs given to the catalog. Nothing here
// makes a display or looks up a private class.

var checks = 0
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if ok { return }
    failures += 1
    print("FAIL: \(what())")
}

// MARK: The roles and their identities (macOS remembers a display by them: they never change)

let stage = SillDisplayRole.stage, desktop = SillDisplayRole.desktop
check(SillDisplayRole.allCases == [.stage, .desktop], "two roles, the stage's and the Desktop's: \(SillDisplayRole.allCases)")
check(stage.name == "Sill" && stage.vendor == 0x5111 && stage.product == 0x0001 && stage.serial == 1,
      "the stage's display is milestone 3's \"Sill\", vendor 0x5111, product 0x0001, serial 1: \(stage.name) \(stage.vendor) \(stage.product) \(stage.serial)")
check(desktop.name == "Sill Desktop" && desktop.vendor == 0x5111 && desktop.product == 0x0002 && desktop.serial == 2,
      "the Desktop's is #200's \"Sill Desktop\", vendor 0x5111, product 0x0002, serial 2: \(desktop.name) \(desktop.vendor) \(desktop.product) \(desktop.serial)")
check(stage.vendor == DesktopDisplays.sillVendor && stage.product == DesktopDisplays.stageProduct
      && desktop.product == DesktopDisplays.desktopProduct, "the roles take DesktopDisplays' numbers")
// What the Desktop's stops make of each (DesktopDisplays.role): the stage's display is never a stop, the Desktop's is Sill's.
check(DesktopDisplays.role(vendor: stage.vendor, product: stage.product, madeByStage: false) == .stage, "the stage's display reads as the stage's")
check(DesktopDisplays.role(vendor: desktop.vendor, product: desktop.product, madeByStage: false) == .sillDesktop,
      "the Desktop's display reads as Sill's Desktop display")
check(DesktopDisplays.role(vendor: desktop.vendor, product: desktop.product, madeByStage: true) == .sillDesktop,
      "the Desktop's display is never taken for the stage's, even at an ID the stage once had")
check(Set(SillDisplayRole.allCases.map { "\($0.vendor)/\($0.product)/\($0.serial)" }).count == 2, "no two roles share an identity")
// One made beside another of its role for a number of its own (DisplayNumbers, #357): another serial each, since macOS makes no
// second display of one identity; vendor and product, which say the role, stay.
check(stage.serial(beside: 0) == stage.serial && desktop.serial(beside: 0) == desktop.serial, "the first has the role's own serial")
check(Set(SillDisplayRole.allCases.flatMap { r in (0..<3).map { r.serial(beside: $0) } }).count == 6, "three of each role, six serials")
check(desktop.serial(beside: 0, hdr: true) != desktop.serial && Set((0..<3).flatMap { [desktop.serial(beside: $0), desktop.serial(beside: $0, hdr: true)] }).count == 6,
      "an HDR display is another one to macOS, whatever stands beside it")
// The guard's marker names the role, and the next launch reads it (DisplayMakeGuard.parse, launchLine).
let when = Date(timeIntervalSince1970: 1_800_000_000)
for role in SillDisplayRole.allCases {
    let marker = DisplayMakeGuard.marker(role: role.rawValue, at: when)
    check(DisplayMakeGuard.parse(marker)?.role == role.rawValue, "the guard's marker for the \(role) role reads back: \(marker)")
}
check(DisplayMakeGuard.launchLine(marker: DisplayMakeGuard.marker(role: stage.rawValue, at: when), stops: 1)?.contains("its window display") == true,
      "a stage marker reads as its window display at the next launch")
check(DisplayMakeGuard.launchLine(marker: DisplayMakeGuard.marker(role: desktop.rawValue, at: when), stops: 1)?.contains("its Desktop display") == true,
      "a Desktop marker reads as its Desktop display")

// MARK: The wiring, read as text

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
func source(_ path: String) -> String { (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "" }
let hostFolder = root.appendingPathComponent("Sources/SillHost")
let hostFiles = ((try? FileManager.default.contentsOfDirectory(atPath: hostFolder.path)) ?? []).filter { $0.hasSuffix(".swift") }.sorted()
check(hostFiles.contains("SillDisplays.swift") && hostFiles.count > 50, "the host's sources read (\(hostFiles.count) in \(hostFolder.path))")
let manager = source("Sources/SillHost/SillDisplays.swift")
let stageSource = source("Sources/SillHost/VirtualStage.swift")
let coordinator = source("Sources/SillHost/StreamCoordinator.swift")
func occurrences(_ text: String, _ s: String) -> Int { s.components(separatedBy: text).count - 1 }

// A display is made in one place: SillDisplays.make, and the self test's own (--virtual-display-selftest, a person's).
// A make is VirtualDisplay's initializer, `VirtualDisplay(name:` (its first label).
var makers: [String] = []
for f in hostFiles where f != "VirtualDisplay.swift" {
    let n = occurrences("VirtualDisplay(name:", source("Sources/SillHost/\(f)"))
    if n > 0 { makers.append("\(f) \(n)") }
}
check(makers == ["SillDisplays.swift 1", "VirtualDisplaySelfTest.swift 1"],
      "a display made only in SillDisplays.make and the self test: \(makers)")
check(manager.contains("d = try VirtualDisplay(name: role.name, widthPt: widthPt, heightPt: heightPt, scale: scale, refreshHz: refreshHz,\n"
                       + "                                   vendorID: role.vendor, productID: role.product, serialNum: role.serial(beside: beside, hdr: kind ?? hdr), otherModes: otherModes,\n"
                       + "                                   backing: backing, hdr: hdr)"),
      "SillDisplays.make makes each display with its role's identity, and the modes and backing it is asked for")
// The guard for #380 around every make: the marker written with the make's number, and taken back by that make's own end
// alone (DisplayMakeGuard.Store): it threw, it never came up, its display went, or Sill has lived with it.
check(manager.contains("        } catch {\n            makeGuard?.over(announced)\n            throw error\n        }"),
      "a make that throws takes the guard's marker back as a make that failed")
check(manager.contains("func willMake(_ role: SillDisplayRole) {\n        announced = makeGuard?.willMake(role.rawValue) ?? 0"), "willMake writes the marker with the role's word, and keeps the make's number")
check(occurrences("makes[role] = announced\n", manager) == 2, "a display made, or said, has the number announced for it")
check(manager.contains("        if d.bounds.width > 0 { livesWith(role, make: make) } else { makeGuard?.over(make) }"), "one that never came up is over; one that did is no proof yet (#380)")
check(manager.contains("try? await Task.sleep(for: .seconds(DisplayMakeGuard.settle))\n            guard let self, self.makes[role] == make else { return }\n"
                       + "            self.makeGuard?.lived(make, seconds: DisplayMakeGuard.settle)"),
      "the count goes back only once Sill has lived with that very display")
check(manager.contains("        if let make = makes.removeValue(forKey: role) { makeGuard?.over(make) }") && occurrences("        goes(role)\n", manager) == 4,
      "a display that went, removed by Sill or by macOS, is over too")
check(manager.contains("        print(\"Displays: making Sill's display for ") && manager.contains("        HostLog.shared.flush()\n        noteScreens()\n        do {\n            d = try VirtualDisplay("),
      "each make says so, in the file, just before the private calls (#380)")
check(occurrences("MainWatch.shared.closely()\n", manager) == 4 && manager.contains("        MainWork.began(\"making a display of Sill's\")\n        MainWatch.shared.closely()\n")
      && manager.contains("            MainWork.began(\"removing a display of Sill's\")\n            MainWatch.shared.closely()\n"),
      "the main thread's watch is close from each make and removal on (#380: a hang in one is said before a person gives up)")
// A number of its own (DisplayNumbers, #357): every display is waited for by the one function that sees to it, the one that
// shares kept until the next is up; and what another display's number asks for later.
check(occurrences("await displays.waitUntilUp(", stageSource) == 1 && occurrences("await displays.waitUntilUp(", coordinator) == 3
      && !stageSource.contains(".waitUntilOnline(") && !coordinator.contains(".waitUntilOnline("), "every display is waited for where its number is looked at")
check(manager.contains("        while let other = await sharingOnceNumbered(d, as: role) {\n            if other.what == .sills { numberHad.insert(other.id) }\n            guard DisplayNumbers.again(after: count), mayMake() else {"),
      "one more is made while it shares, as often as the rule says, and never on a Mac locked meanwhile")
check(manager.contains("backing: d.backing, beside: count, hdr: d.hdr, kind: SillDisplayRole.hdrKind(d.serialNum)) else {"), "at the same size, rate and backing, HDR as it was, with a serial of its own, of its own kind")
check(SillDisplayRole.allCases.allSatisfy { r in (0..<9).allSatisfy { !SillDisplayRole.hdrKind(r.serial(beside: $0)) && SillDisplayRole.hdrKind(r.serial(beside: $0, hdr: true)) } }, "a serial says its kind, however many are beside it")
check(manager.contains("            sharers[role, default: []].append(d)\n            (d, count) = (next, count + 1)\n") && !manager.contains("            d.destroy()\n            (d, count)"),
      "the one that shares stays until the next is up: the number goes by how many are there")
check(manager.contains("        dropSharers(role)\n        guard let d = made.removeValue(forKey: role) else {") && manager.contains("        dropSharers(role)\n        goes(role)\n        handler()"),
      "and goes with the role's display, whatever takes that")
check(stageSource.contains("Int(d.refreshHz) == refreshHz, displays.sharing(.stage) == nil,"), "the stage uses no display again that shares a number")
check(stageSource.contains("        if let other = up.shares {\n            (gaveUpBeside, gaveUpWith) = (others, other.words)\n            destroyDisplay()\n            throw Failure.sharesNumber(other.words)\n        }\n        gaveUpBeside = nil"),
      "with none to be had the window streams where it is, until the displays change")
check(stageSource.contains("        if mayMake, !guarded, tries { displays.willMake(.stage) }") && stageSource.contains("        if !tries { throw Failure.sharesNumber(gaveUpWith) }"),
      "none made beside the displays it gave up beside")
check(coordinator.contains("        if up.shares != nil {\n") && coordinator.contains("            if !lockReading.locked { virtualDesktopFailed(DisplayNumbers.summary) }\n            return\n"),
      "the Virtual Desktop is not shown with another display's number")
check(coordinator.contains("            self.numbersChanged() ") && coordinator.contains("        scheduleNumbersLook(in: DisplayNumbers.settles + 0.05)\n"),
      "each change of the displays has the numbers looked at once they are quiet")
check(coordinator.contains("        guard Self.isWindow(active), stage.isStaged, let d = stage.display, let other = displays.sharing(.stage) else { return }\n"
                           + "        print(DisplayNumbers.cameLine(mine: d.displayID, other: other))"), "a streamed window's display is made again")
check(coordinator.contains("        s.shares = virtualDesktopShares\n")
      && coordinator.contains("MainWork.uptime() - displaysChangedAt >= DisplayNumbers.settles && displays.sharing(.desktop) != nil"), "and the Virtual Desktop's rule hears of its own")
// One of Sill's whose number another of its own had for that moment, and which macOS reads no mode of since (DisplayNumbers).
check(manager.contains("        guard let d = made[role], d.displayID != 0, numberHad.contains(d.displayID) else { return false }\n        return d.reading == nil\n"),
      "only one whose number was another's, and only while macOS reads no mode of it")
check(coordinator.contains("        s.unread = virtualDesktopUnread\n")
      && coordinator.contains("MainWork.uptime() - displaysChangedAt >= DisplayNumbers.settles && displays.unread(.desktop) }"), "and the Virtual Desktop's rule hears of it once the displays are quiet")
// A follow in place that did not land teaches a size by the rule alone, and a display that goes for it teaches none.
check(coordinator.contains("phoneSizeNotKept(size, failure: failure, learns: VirtualDesktopSize.saysNotKept(size, outcome: outcome, had: virtualDesktopHad), why: why, at: now)")
      && occurrences("phoneSizeNotKept(size", coordinator) == 1 && coordinator.contains("        if learns { phoneRefused.insert(VirtualDesktopSize.id(size)) }\n")
      && occurrences("virtualDesktopHad.insert(VirtualDesktopSize.id(size))", coordinator) == 2, "the rule is asked, with the sizes this Mac has had, made and followed")
// …and a make that did not come up at one the same: the size that works for that make, and the size again later, unless it is learnt. One
// that did not land is no longer among those this Mac has had, so the second time running teaches it.
check(coordinator.contains("        let learns = VirtualDesktopSize.saysNotKept(asked, had: virtualDesktopHad)\n        virtualDesktopHad.remove(VirtualDesktopSize.id(asked))\n        phoneRefused.insert(VirtualDesktopSize.id(asked)) ")
      && coordinator.contains("        await makeVirtualDesktop(at: CFAbsoluteTimeGetCurrent())\n        if !learns { phoneRefused.remove(VirtualDesktopSize.id(asked)) }\n        return true\n")
      && occurrences("virtualDesktopHad.remove(VirtualDesktopSize.id(", coordinator) == 2, "a make's lesson goes by the rule too, and a size has one more try")
// What each change did to the Mac's own screens (DisplayFacts, #333): read before it, looked at after it.
check(occurrences("        noteScreens()\n", manager) == 3 && occurrences("lookAtScreens(after: .came)", manager) == 1 && occurrences("lookAtScreens(after: .went)", manager) == 2,
      "the Mac's screens are read before each make and removal, and looked at after it")
// Another display in the Virtual Desktop's place (VirtualDesktopLife's swap, Color changed; Noah, 2026-12-25): made beside the old one,
// which stays the Desktop's stop until its windows went over, and goes last; the main display never in between.
check(manager.contains("guard let old = made[role], leaving[role] == nil else {\n            makeGuard?.over(announced)"), "made beside one only")
check(manager.contains("            return try make(role, widthPt: size.width, heightPt: size.height, scale: old.scale, refreshHz: old.refreshHz,\n"
                       + "                            backing: old.backing, hdr: hdr, kind: !SillDisplayRole.hdrKind(old.serialNum))\n        } catch {\n            leaving[role] = nil\n            throw error"),
      "just like the old one but for HDR, its serial of the other kind (macOS makes no second display of one identity, and one changed in place keeps its own); one that is not made leaves the role as it was")
check(manager.contains("        if leaving[role] != nil { catalog.setAside.insert(d.displayID) }\n")
      && manager.contains("        catalog.setAside.remove(d.displayID)\n        catalog.setAside.insert(old.display.displayID)\n")
      && source("Sources/SillHost/WindowCatalog.swift").contains("online: CGDisplayIsOnline(id) > 0 && !setAside.contains(id))"),
      "of the two, one is the Desktop's stop: the old one until it is turned over, then the new one")
check(manager.contains("        if leaving[role] != nil { putBack(role); return }\n") && manager.contains("        catalog.setAside.remove(old.display.displayID)\n        made[role] = old.display\n        generations[role] = old.generation\n        makes[role] = old.make\n"),
      "a new one macOS takes, or that is no use, goes, and the old one is the role's again, its termination and its guard's number with it")
check(manager.contains("        dropLeaving(role)\n        dropSharers(role)\n        guard let d = made.removeValue(forKey: role) else {"), "Quit and every removal take both")
let swap = coordinator.components(separatedBy: "    private func swapVirtualDesktop() async {\n").last?.components(separatedBy: "\n    }\n").first ?? ""
/// Where each of these is in the swap, one after the other.
func inOrder(_ steps: [String]) -> Bool {
    var rest = swap[...]
    for s in steps { guard let r = rest.range(of: s) else { return false }; rest = rest[r.upperBound...] }
    return true
}
check(inOrder(["switch desktopLife.look(virtualDesktopSeen(), at: now) {", "case .swap(let why): inPlace = false;", "if held { owed = source; await capture.stop(); await syntheticCapture.stop() }",
               "displays.willMake(.desktop)", "new = try displays.makeInPlace(.desktop, size: VirtualDisplay.ModeSize(width: size.widthPt, height: size.heightPt), hdr: hdr)", "await displays.waitUntilUp(new, as: .desktop", "await displays.waitUntilListed(d, as: .desktop",
               "VirtualDesktopLife.swapEnd(like: size", "displays.putBack(.desktop)", "await moveVirtualDesktopWindows(from: old, to: d)", "displays.turnOver(.desktop)",
               "if let hz = virtualDesktopNow?.hz { virtualDesktopNow?.madeHz = hz }",
               "await catalog.refreshWindows()", "if held { owed = nil; await startAgainAfterSwap(source) }", "await displays.oldGoes(.desktop)"]),
      "the picture held, the new one made and waited for, windows over, the stop turned over, the Desktop started on it, and only then the old one gone")
check(!swap.contains("takeVirtualDesktopAway") && !swap.contains("chooseDesktopDisplay") && !swap.contains("sillsAsVirtualDesktop") && swap.components(separatedBy: "virtualDesktopResizing = true").count == 2,
      "the Desktop is sent to no other display for it, and its display follower waits")
check(swap.contains("                if let left { await self.startAgainAfterSwap(left) }\n") && swap.components(separatedBy: "owed = nil; await startAgainAfterSwap(source)").count == 4,
      "however it ends, no picture is left standing still")
check(coordinator.contains("        case .swap, .inPlace:\n            Task { @MainActor in await self.swapVirtualDesktop() }\n"), "the rule's swap is done, and its change in place")
// Color changed in place (VirtualDesktopColor): on the display there is, before any other is thought of.
check(inOrder(["case .inPlace(let why): inPlace = true;", "if held { owed = source; await capture.stop(); await syntheticCapture.stop() }", "        if inPlace {\n",
               "let outcome = await driveColor(&machine, on: old)", "guard let outcome, headlessDisplay === old, !shuttingDown else { return }",
               "colorInPlaceFailed = true", "seen.remakes = true\n                guard case .swap = desktopLife.look(seen, at: now) else { return }",
               "desktopLife.changedInPlace(at:", "await displays.waitUntilListed(old, as: .desktop, timeout: 1.5, points: (width: size.widthPt, height: size.heightPt))",
               "if held { owed = nil; await startAgainAfterSwap(source) }", "lookAtDisplays(changed: true)\n                return\n", "displays.willMake(.desktop)"]),
      "the picture held, the display changed as it is and listed at its size again, the Desktop started on it; only where that failed is another made, by the rule")
check(coordinator.contains("        s.inPlace = s.remakes && colorInPlace\n") && coordinator.contains("        guard !colorInPlaceFailed, let size = sillDesktopSize else { return false }\n")
      && occurrences("colorInPlaceFailed = ", coordinator) == 2 && coordinator.contains("d.heightPt == size.heightPt, d.hasRequestedMode else { return false }"),
      "in place at the mode it was asked for only, and never again in a run once it failed")
check(coordinator.contains("answered = (try? d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], hdr: hdr)) ?? false")
      && coordinator.contains("return (r, VirtualStage.room(of: d.displayID).map { HDRPolicy.isHDR(room: $0) == hdr } ?? false)"), "told: what macOS tells Sill's own process, a display it lists no screen for not being it")
check(coordinator.contains("!StageRelease.leftStage(listed: WindowSizer.liveBounds(of: id), home: item.entry.put, stage: from)"), "the old one waits until its windows are off it, as the stage's display does")
// The menu bar's room (VirtualDisplaySize.menuRoom): one size at every make, made again only for a taller bar.
check(stageSource.contains("private var menuInset = VirtualDisplaySize.menuRoom(macOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)")
      && stageSource.contains("                menuInset = max(room, measured)\n                if CGFloat(d.heightPt) - menuInset < env.height {"),
      "the room for the menu bar is the rule's, and only ever grows")
// The catalog knows the stage's displays, gone or not (DesktopDisplays.role's madeByStage).
check(occurrences("stageDisplayIDs.insert(", manager) == 1 && manager.contains("if role == .stage { catalog.stageDisplayIDs.insert(d.displayID) }"),
      "the stage's display is given to the catalog as it is made, in SillDisplays alone")
check(hostFiles.filter { $0 != "SillDisplays.swift" && source("Sources/SillHost/\($0)").contains("stageDisplayIDs.insert(") }.isEmpty,
      "no other file gives the catalog a stage display")
// Removal: the display destroyed at once, and an old display's termination ignored.
check(occurrences("        noteScreens()\n        let id = d.displayID\n        removed[id] = MainWork.uptime()\n        d.destroy()\n        lookAtScreens(after: .went)\n", manager) == 2,
      "remove destroys the display at once, and so does the one that takes one of two")
check(manager.contains("guard gen == generations[role], made[role] != nil, let handler = onLost[role] else { return }"),
      "a lost callback counts only for the role's newest display, and only for a role that handles it")
check(manager.contains("d.onTerminated = { [weak self] in Task { @MainActor [weak self] in self?.lost(role, generation: gen) } }"),
      "every display's termination hops to the main actor")

// The stage (VirtualStage): its display through SillDisplays, as it was made before (the marker before the old one goes).
check(!stageSource.contains("VirtualDisplay(name:"), "the stage makes no display itself")
check(stageSource.contains("if mayMake, !guarded, tries { displays.willMake(.stage) }\n        destroyDisplay()\n"),
      "the stage's marker is written before its old display goes (#380's stops came right after \"Removed virtual display N\")")
check(stageSource.contains("made = try displays.make(.stage, widthPt: Int(env.width), heightPt: Int(env.height + menuInset), scale: 2,"),
      "the stage's display is made by SillDisplays")
check(stageSource.contains("let up = await displays.waitUntilUp(made, as: .stage, timeout: 3, mayMake: { mayMakeDisplay?() ?? true })"), "and waited for there")
check(stageSource.contains("guard await displays.waitUntilListed(d, as: .stage, timeout: 3) != nil else {"), "and listed there")
check(stageSource.contains("if let id = displays.remove(.stage) {\n            print(\"Removed virtual display \\(id)\""),
      "and removed there, with its line as before")
check(stageSource.contains("displays.onLost[.stage] = { [weak self] in self?.displayLost() }"), "the stage hears its display lost")
check(stageSource.contains("guarded = displays.guardHolds"), "the stage reads the guard there")

// The Desktop's display (a Mac with no working screen's, PR #200; the coordinator decides when): through SillDisplays too.
check(coordinator.contains("                made = try displays.make(.desktop, widthPt: asked.widthPt, heightPt: asked.heightPt, scale: asked.scale,"),
      "the Desktop's display is made by SillDisplays")
check(coordinator.contains("            displays.willMake(.desktop)\n            if testHeadlessFile != nil {"),
      "its marker is written just before it is made, or said to be")
check(coordinator.contains("let d = await displays.waitUntilUp(made, as: .desktop, timeout: 3).display"), "it is waited for there")
check(occurrences("displays.say(.desktop)", coordinator) == 3 && swap.contains("guard let old else {\n            // TEST ONLY: said, never made (SillDisplays.say)") && coordinator.contains("            if testHeadlessFile != nil {\n")
      && coordinator.contains("        if testVirtualDesktop {\n            // TEST ONLY: said, never made (SillDisplays.say)"),
      "a test host's is only said to be made (SILL_TEST_HEADLESS, SILL_TEST_VIRTUAL_DESKTOP), each in its hook's branch")
check(coordinator.contains("let said = testHeadlessMade && headlessDisplay == nil\n        displays.remove(.desktop)"),
      "it is removed there, a said one with it")
// A Mac with no screen (Noah, 2026-12-25): Sill's display for it by the same rule, once, as it is made.
let noScreen = coordinator.components(separatedBy: "    private func ensureHeadlessDisplayIfNeeded() async {\n").last?.components(separatedBy: "\n    }\n").first ?? ""
func comesBefore(_ a: String, _ b: String) -> Bool {
    guard let x = noScreen.range(of: a), let y = noScreen.range(of: b) else { return false }
    return x.upperBound <= y.lowerBound
}
check(comesBefore("guard await headlessDisplaySettled() else { return }", "let hdr = HDRPolicy.displayHDR(hdrSeen(making: true))")
      && comesBefore("let hdr = HDRPolicy.displayHDR(hdrSeen(making: true))", "displays.willMake(.desktop)") && noScreen.contains("refreshHz: Double(hz), hdr: hdr)"),
      "a Mac with no screen: its display by the Virtual Desktop's rule, once the devices said their hellos and the displays settled")
check(noScreen.components(separatedBy: "if hdr { await makeHeadlessWithoutHDR(").count == 3 && comesBefore("if hdr { await makeHeadlessWithoutHDR(\"\\(error)\"); return }", "could not create virtual display")
      && coordinator.contains("        hdrDisplayRefused = true\n        await ensureHeadlessDisplayIfNeeded()\n"), "one that can't be made HDR is made ordinary: such a Mac never goes without")
check(coordinator.contains("if desktopLife.role == .headless, displayGuard?.holds == true, !colorInPlace, !connections.isEmpty, !saidNoScreenHDR, let line = HDRPolicy.noScreenLine(hdrSeen()) {"), "and one made before Color was HDR is said to wait only while the guard has Sill make none, once")
// The Virtual Desktop (phase 2b's commit 8): the same role's display, made, waited for, listed and removed there.
check(coordinator.contains("made = try displays.make(.desktop, widthPt: asked.widthPt, heightPt: asked.heightPt, scale: asked.scale, refreshHz: Double(hz),"),
      "the Virtual Desktop is made by SillDisplays, as the Desktop's display")
check(coordinator.contains("refreshHz: Double(hz),\n                                     backing: (backing.wide, backing.high), hdr: hdr)")
      && coordinator.contains("let backing = VirtualDesktopSize.backing(made: asked, follows: follows)"),
      "the Virtual Desktop is made with the backing its follow in place needs (VirtualDesktopSize.backing)")
// Rule A (Noah, 2026-11-24): its size is the space the device's picture has, the viewport's panel, as the stage fits a
// window to it; never the room (Full Screen's whether the controls show or not), which only tells a turn from a tap.
check(coordinator.contains("private static func space(_ v: Viewport) -> CGSize { CGSize(width: v.width, height: v.height) }"),
      "the space is a viewport's panel")
let sized = coordinator.components(separatedBy: "VirtualDesktopSize.device(space: ").dropFirst().map { String($0.prefix(30)) }
check(sized.count == 3 && sized.allSatisfy { $0.hasPrefix("vp.map(Self.space))") || $0.hasPrefix("Self.space(v)") },
      "every size the coordinator asks of a device is its space, never its room (\(sized))")
// An iPhone (Noah, 2026-11-24): its Virtual Desktop pixel for pixel, from the screen its viewport names; a size macOS did
// not keep this run asked as the size that works, at a make (made again at once) and in place (followed next).
check(coordinator.contains("VirtualDesktopSize.device(space: Self.space(v), screen: Self.screen(v), refused: phoneRefused)"),
      "Match the device reads the device's screen and the sizes macOS did not keep")
check(occurrences("deviceSize(v)", coordinator) == 3 && coordinator.contains("return (vp.flatMap(deviceSize) ?? VirtualDesktopSize.fallback, hz)"),
      "every size the Virtual Desktop takes from a device goes through it (the make, the follow, another device, shown again)")
check(coordinator.contains("        let came = VirtualDesktopSize.Size(widthPt: Int(b.width), heightPt: Int(b.height), scale: newDisplay.currentScale)\n"
                           + "        if await notKeptAtMake(asked, came: came, works: works) { return }\n"),
      "a make that came up elsewhere than an iPhone's size asked is made again at the size that works")
check(coordinator.contains("had: virtualDesktopHad), why: why, at: now)\n            // A Mac's display") && coordinator.contains("        desktopFollow?.saw(works, cause: why, at: now)\n    }\n"),
      "a follow in place to an iPhone's size that did not land follows the size that works next, where the display stays")
check(occurrences("VirtualDesktopSize.cause(roomBefore: before?.room", coordinator) == 1,
      "the room tells a turn from a tap, from the device's viewport before and this one")
check(coordinator.contains("guard VirtualDesktopSize.choice(config.virtualDesktopSize) == .device, virtualDesktopShown,"),
      "its device's space is followed only while it shows (a window's arrangement never resizes it)")
// Its size changes in place only in the coordinator's follow (driveInPlace), through VirtualDisplay's applyModes and
// switchToListed, and its rate (Noah, 2026-12-20) only in the rate's follow (followVirtualDesktopRateInPlace), through
// applyModes with the size the machine has: never elsewhere in the host.
check(hostFiles.filter { $0 != "VirtualDisplay.swift" && $0 != "StreamCoordinator.swift"
                         && (source("Sources/SillHost/\($0)").contains(".applyModes(") || source("Sources/SillHost/\($0)").contains(".switchToListed(")) }.isEmpty
      && occurrences(".applyModes(", coordinator) == 3 && occurrences(".switchToListed(", coordinator) == 1
      && coordinator.contains("answered = (try? d.applyModes([mode(s)], refreshHz: Double(rate))) ?? false")
      && coordinator.contains("answered = (try? d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], refreshHz: Double(rate))) ?? false"),
      "a display changes in place only in the coordinator's two follows (its size, its rate) and its change of Color")
check(coordinator.contains("        displays.willMake(.desktop)\n        let t0 = CFAbsoluteTimeGetCurrent()\n        if testVirtualDesktop {"),
      "its marker is written just before it is made, or said to be")
check(coordinator.contains("let up = await displays.waitUntilUp(made, as: .desktop, timeout: 3, mayMake: { !lockReading.locked })\n        let newDisplay = up.display\n"), "it is waited for there")
check(coordinator.contains("_ = await displays.waitUntilListed(newDisplay, as: .desktop, timeout: 3)"), "and listed there")
check(coordinator.contains("            displays.say(.desktop)\n            desktopLife.made(.virtualDesktop, at: now)\n"),
      "a test host's is only said to be made")
check(coordinator.contains("moveVirtualDesktopWindowsOut(waitsForFullScreen: true)\n        displays.remove(.desktop)\n"),
      "it is removed there, its windows moved off it first")
// The Mac's own screen the main display beside it (MainDisplay; #576, #535): the screens read before the make, the main
// place given back once it is up, before the Desktop's capture and its windows; later when its rule says so; and in place
// of the headless release while a device shows it. One configuration, a mirror left in its set, kept by macOS only for
// the plan that says so; the rule told of each. A test host moves nothing.
if let make = coordinator.range(of: "    private func makeVirtualDesktop(at now: Double) async {") {
    let rest = coordinator[make.upperBound...]
    let body = String(rest[..<(rest.range(of: "\n    }\n")?.lowerBound ?? rest.endIndex)])      // the whole function
    let read = body.range(of: "screensBefore = MainDisplay.before(now: placesNow(), kept: screensBefore)")
    let made = body.range(of: "made = try displays.make(.desktop,")
    let gives = body.range(of: "        if desktopLife.handsBackAtMake(virtualDesktopSeen(shown: true)) {\n            if let line = await giveMainBack() { print(line) }\n"
                                + "            guard headlessDisplay === newDisplay, !shuttingDown else { return }\n")
    let back = body.range(of: "bringVirtualDesktopWindowsBack(to: newDisplay.bounds)")
    check(read != nil && made != nil && read!.lowerBound < made!.lowerBound, "the Mac's screens read before the make")
    check(made != nil && gives != nil && back != nil && made!.lowerBound < gives!.lowerBound && gives!.lowerBound < back!.lowerBound,
          "the main place given back once it is made, before its windows come back, to where it is then")
} else { check(false, "makeVirtualDesktop not found") }
check(coordinator.contains("s.isMain = headlessDisplay.map { $0.displayID != 0 && CGMainDisplayID() == $0.displayID && !ScreenMirror.holds(screensNow(), sills: $0.displayID) } ?? false"),
      "the rule sees which display is the main one, but where the Mac's screens mirror it (ScreenMirror)")
check(coordinator.contains("        case .handBack:\n            virtualDesktopWaited = nil\n            Task { @MainActor in await self.handMainBack() }\n")
      && coordinator.contains("guard desktopLife.look(virtualDesktopSeen(), at: CFAbsoluteTimeGetCurrent()) == .handBack else { return }\n        virtualDesktopChanging = true "),
      "the main place given back later when the rule says so, and still does")
check(occurrences("await giveMainBack()", coordinator) == 7 && occurrences("desktopLife.handedBack(took: ", coordinator) == 2,
      "every time through one function, which tells the rule whether macOS took it")
check(coordinator.contains("            if await self.headlessStaysAsVirtualDesktop() { return }\n")
      && coordinator.contains("guard desktopLife.staysInstead(virtualDesktopSeen()) else { return false }")
      && coordinator.range(of: "if await self.headlessStaysAsVirtualDesktop() { return }")!.lowerBound < coordinator.range(of: "guard self.releaseStillDue() else { return }")!.lowerBound,
      "the headless release asks first whether a device shows it as its Virtual Desktop")
check(occurrences("self.catalog.keepsSills = self.sillsFirst", coordinator) == 2 && !coordinator.contains("keepsSills = self.hasHeadlessDisplay")
      && coordinator.contains("private var sillsFirst: Bool { hasHeadlessDisplay && desktopLife.role != .virtualDesktop }"),
      "kept as the Virtual Desktop, it comes after the screens, never first among the Desktop's displays")
check(coordinator.contains("code = Self.configureOrigins(plan.origins, remember: plan.remember)")
      && coordinator.contains("for (id, o) in origins where CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay {")
      && occurrences("CGCompleteDisplayConfiguration(", coordinator) == 2 && coordinator.contains("return CGCompleteDisplayConfiguration(config, .forAppOnly).rawValue") && occurrences("remember: plan.remember)", coordinator) == 2,
      "one configuration, a mirror left out, kept by macOS only where the plan says so; ScreenMirror's for this run of Sill only")
// The Virtual Desktop on this Mac's screens too (ScreenMirror, #212).
check(occurrences("endMirror()", coordinator) == 5 && occurrences("await followMirror()", coordinator) == 1 && occurrences("await self.followMirror()", coordinator) == 1,
      "mirrored at a make and at a look; ended by the switch, before its windows go, when macOS took it, and at Quit")
check(coordinator.contains("        endMirror()                     // the Mac's screens their own first: the Desktop and the windows go to one of them\n        catalog.sillsAsVirtualDesktop = false\n"),
      "ended before the Desktop leaves the display")
check(coordinator.contains("        guard !lockReading.locked, !displayWatch.asleep else { return .none }\n"), "never asked for while locked or asleep, when macOS refuses it")
check(coordinator.contains("        if testVirtualDesktop {\n            took = testMainDisplay?.handBack(remember: plan.remember) ?? false\n        } else {\n            code = Self.configureOrigins("),
      "a test host moves no display")
check(coordinator.contains("        case .remove, .handBack: return true\n"), "the darkening waits for it, as for a removal")
check(coordinator.contains("displays.onLost[.desktop] = { [weak self] in self?.desktopDisplayLost() }"),
      "the coordinator hears the Desktop's display lost (either role)")
check(coordinator.contains("private var headlessDisplay: VirtualDisplay? { displays.display(.desktop) }")
      && coordinator.contains("private var hasHeadlessDisplay: Bool { displays.exists(.desktop) }"),
      "the coordinator keeps no display of its own: it reads SillDisplays'")
if let quit = coordinator.range(of: "package func shutdownForExit() {") {
    // The whole function, to its closing brace, as stage-release reads it: 1,000 characters cut it short once #533's
    // lid lines and #537's stage refresh were both in it (2026-12-16).
    let rest = coordinator[quit.upperBound...]
    let body = String(rest[..<(rest.range(of: "\n    }\n")?.lowerBound ?? rest.endIndex)])
    let release = body.range(of: "stage.release()"), all = body.range(of: "displays.removeAll()")
    let out = body.range(of: "if desktopLife.role == .virtualDesktop { _ = moveVirtualDesktopWindowsOut(waitsForFullScreen: false) }")
    check(release != nil && all != nil && release!.lowerBound < all!.lowerBound,
          "Quit sends the stage's window home and removes its display, then every display Sill made")
    check(out != nil && all != nil && out!.lowerBound < all!.lowerBound,
          "Quit moves the Virtual Desktop's windows to the main display before its display goes, and waits for no full screen")
} else { check(false, "shutdownForExit not found") }
check(manager.contains("func removeAll() {\n        for role in SillDisplayRole.allCases { remove(role) }"), "removeAll removes every role's display")
check(manager.contains("        said.insert(role)\n        makes[role] = announced\n        livesWith(role, make: announced)\n"),
      "a said display counts as one that came up for a test host's guard, which lives with it as with one made")
check(manager.contains("        said.remove(role)\n        listedBy[role] = nil\n"), "remove forgets a said display too")
// macOS's reconfiguration callback: one, registered in SillDisplays alone, never twice, its beginning left out.
check(hostFiles.filter { $0 != "SillDisplays.swift" && source("Sources/SillHost/\($0)").contains("CGDisplayRegisterReconfigurationCallback(") }.isEmpty
      && occurrences("CGDisplayRegisterReconfigurationCallback(", manager) == 1,
      "the reconfiguration callback is registered in SillDisplays alone")
check(manager.contains("guard onReconfigured == nil else { return }"), "and only once")
check(manager.contains("guard !flags.contains(.beginConfigurationFlag), let context else { return }"), "a change's beginning is no change")
check(coordinator.contains("displays.watchReconfiguration { [weak self] in"), "the coordinator hears the changes through it")
// The darkening (PR #400; docs/privacy-mode-plan.md, part 2, rule 13): Sill.app's display watch while darkening is on
// (PrivacyCurtain.swift's DisplayChanges) registers no callback of its own (the rule above reads every host file) and
// hears macOS's changes through this one: the coordinator's handler hands each to PrivacyScreen first, before any look
// or wait of its own, so the black follows the screens at once, and PrivacyScreen hands it to its watch (Sill.app's
// alone: every other host has none, as before).
let privacyScreen = source("Sources/SillHost/PrivacyScreen.swift")
check(coordinator.contains("displays.watchReconfiguration { [weak self] in\n            guard let self else { return }\n"
                           + "            self.darken.displaysReconfigured()\n"),
      "the coordinator hands each change to the darkening first")
check(privacyScreen.contains("    func displaysReconfigured() {\n        displays?.reconfigured()\n    }\n"),
      "and the darkening to Sill.app's display watch")

print("sill-displays: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
