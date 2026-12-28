"""Mutants of SillDisplayRole.swift (the roles' identities, compiled with the check) and of the wiring the check reads as
text (SillDisplays.swift, VirtualStage.swift, StreamCoordinator.swift): each changes one file in one place and must make
the check fail. The role file's mutants are compiled from a copy; the wiring's change the source in place and are put
back after, whatever happens. A mutant that does not compile is caught.
usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
ROLE = "Sources/SillHost/SillDisplayRole.swift"
MANAGER = "Sources/SillHost/SillDisplays.swift"
STAGE = "Sources/SillHost/VirtualStage.swift"
COORD = "Sources/SillHost/StreamCoordinator.swift"
CATALOG = "Sources/SillHost/WindowCatalog.swift"
SCREEN = "Sources/SillHost/PrivacyScreen.swift"
CURTAIN = "Sources/SillHost/PrivacyCurtain.swift"
MUTANTS = [
    # The roles' identities (macOS remembers a display by them; DesktopDisplays.role reads them)
    (ROLE, "R1 the stage's display with the Desktop's product", "case .stage: return DesktopDisplays.stageProduct",
     "case .stage: return DesktopDisplays.desktopProduct"),
    (ROLE, "R2 the Desktop's display with the stage's product", "case .desktop: return DesktopDisplays.desktopProduct",
     "case .desktop: return DesktopDisplays.stageProduct"),
    (ROLE, "R3 the Desktop's serial the stage's", "case .desktop: return 2", "case .desktop: return 1"),
    (ROLE, "R4 the stage's serial changed (a new display to macOS)", "case .stage: return 1", "case .stage: return 3"),
    (ROLE, "R5 the Desktop's display named as the stage's", 'case .desktop: return "Sill Desktop"', 'case .desktop: return "Sill"'),
    (ROLE, "R6 the Desktop's marker word one the next launch does not read", "    case desktop\n", '    case desktop = "headless"\n'),
    (ROLE, "R8 one made beside another with the role's own serial (macOS makes none)", "{ serial + 100 * UInt32(max(0, beside)) + (hdr ? 10_000 : 0) }", "{ serial + (hdr ? 10_000 : 0) }"),
    (ROLE, "R9 one of a role beside two others with the other role's serial", "{ serial + 100 * UInt32(max(0, beside)) + (hdr ? 10_000 : 0) }", "{ serial + UInt32(max(0, beside)) + (hdr ? 10_000 : 0) }"),
    (ROLE, "R10 an HDR display with the ordinary one's serial", " + (hdr ? 10_000 : 0) }", " }"),
    (MANAGER, "W1d an HDR display made as an ordinary one", "backing: backing, hdr: hdr)\n        } catch {", "backing: backing)\n        } catch {"),
    (MANAGER, "W1e made again beside another without HDR", "beside: count, hdr: d.hdr, kind: SillDisplayRole.hdrKind(d.serialNum))", "beside: count, kind: SillDisplayRole.hdrKind(d.serialNum))"),
    (ROLE, "R7 another vendor", "var vendor: UInt32 { DesktopDisplays.sillVendor }", "var vendor: UInt32 { 0x5112 }"),
    # SillDisplays
    (MANAGER, "W1 made without the role's identity", "vendorID: role.vendor, productID: role.product, serialNum: role.serial(beside: beside, hdr: kind ?? hdr), otherModes: otherModes,",
     "vendorID: 0x5111, productID: 0x0001, serialNum: 1, otherModes: otherModes,"),
    (MANAGER, "W1b made without the modes asked for", "serialNum: role.serial(beside: beside, hdr: kind ?? hdr), otherModes: otherModes,", "serialNum: role.serial(beside: beside, hdr: kind ?? hdr),"),
    (MANAGER, "W1c made without the backing asked for", "otherModes: otherModes,\n                                   backing: backing, hdr: hdr)",
     "otherModes: otherModes, hdr: hdr)"),
    (MANAGER, "W2 a make that throws keeps the guard's marker", "            makeGuard?.over(announced)\n            throw error\n",
     "            throw error\n"),
    (MANAGER, "W3 the count back as soon as a display is up (#380)", "            try? await Task.sleep(for: .seconds(DisplayMakeGuard.settle))\n", ""),
    (MANAGER, "W3b the count back though that display has gone", "            guard let self, self.makes[role] == make else { return }\n", "            guard let self else { return }\n"),
    (MANAGER, "W3c the marker kept once the display went", "        if let make = makes.removeValue(forKey: role) { makeGuard?.over(make) }\n", ""),
    (MANAGER, "W3d the marker kept once macOS took the display", "        dropSharers(role)\n        goes(role)\n        handler()\n", "        dropSharers(role)\n        handler()\n"),
    (MANAGER, "W3e no line in the file before the private calls (#380)", "        HostLog.shared.flush()\n        noteScreens()\n", "        noteScreens()\n"),
    (MANAGER, "W3f a make the watch does not look at closely", "        MainWork.began(\"making a display of Sill's\")\n        MainWatch.shared.closely()\n", "        MainWork.began(\"making a display of Sill's\")\n"),
    (MANAGER, "W3g a removal it does not look at closely", "            MainWork.began(\"removing a display of Sill's\")\n            MainWatch.shared.closely()\n", "            MainWork.began(\"removing a display of Sill's\")\n"),
    # A number of its own (DisplayNumbers, #357)
    (MANAGER, "N1 the one that shares goes before the next is up", "            sharers[role, default: []].append(d)\n            (d, count) = (next, count + 1)\n",
     "            d.destroy()\n            (d, count) = (next, count + 1)\n"),
    (MANAGER, "N2 one more on a Mac locked meanwhile", "DisplayNumbers.again(after: count), mayMake() else {", "DisplayNumbers.again(after: count) else {"),
    (MANAGER, "N3 one more of the same serial", "backing: d.backing, beside: count, hdr: d.hdr, kind:", "backing: d.backing, hdr: d.hdr, kind:"),
    (MANAGER, "N4 the ones that share left as the display is removed", "        dropLeaving(role)\n        dropSharers(role)\n        guard let d = made.removeValue(forKey: role) else {", "        dropLeaving(role)\n        guard let d = made.removeValue(forKey: role) else {"),
    (STAGE, "N5 a display that shares used again", ", displays.sharing(.stage) == nil, d.hdr == hdr,\n", ", d.hdr == hdr,\n"),
    (STAGE, "N6 streamed though it shares", "        if let other = up.shares {\n            (gaveUpBeside", "        if false, let other = up.shares {\n            (gaveUpBeside"),
    (STAGE, "N7 made again beside the same displays", "        if !tries { throw Failure.sharesNumber(gaveUpWith) }\n", ""),
    (COORD, "N8 the numbers never looked at", "            self.numbersChanged()                   // the displays' numbers, once they are quiet (DisplayNumbers)\n", ""),
    (COORD, "N9 looked at while a dock's monitors still come", "scheduleNumbersLook(in: DisplayNumbers.settles + 0.05)", "scheduleNumbersLook(in: 0)"),
    (COORD, "N10 the Virtual Desktop's rule never told", "        s.shares = virtualDesktopShares\n", ""),
    (COORD, "N11 the Virtual Desktop shown though it shares", "        if up.shares != nil {\n", "        if false {\n"),
    (MANAGER, "N12 the Mac's screens not read before a removal", "            return nil\n        }\n        noteScreens()\n", "            return nil\n        }\n"),
    (MANAGER, "X1 a second display of one identity", "kind: !SillDisplayRole.hdrKind(old.serialNum))", "kind: hdr)"),
    (MANAGER, "X2 the new one of another size", "try make(role, widthPt: size.width, heightPt: size.height, scale: old.scale", "try make(role, widthPt: old.heightPt, heightPt: old.widthPt, scale: old.scale"),
    (MANAGER, "X3 two stops of Sill's at once", "        if leaving[role] != nil { catalog.setAside.insert(d.displayID) }\n", ""),
    (MANAGER, "X4 the old one still the stop", "        catalog.setAside.insert(old.display.displayID)\n", ""),
    (MANAGER, "X5 the new one gone, and the old one forgotten with it", "        if leaving[role] != nil { putBack(role); return }\n", ""),
    (MANAGER, "X6 the old one's own end not heard once it is back", "        generations[role] = old.generation\n", ""),
    (MANAGER, "X7 the old one left as the Virtual Desktop goes", "        dropLeaving(role)\n        dropSharers(role)\n", "        dropSharers(role)\n"),
    (CATALOG, "X8 the one set aside a stop", " && !setAside.contains(id))", ")"),
    (COORD, "X9 the windows' going seen by the devices", "        if held { owed = source; await capture.stop(); await syntheticCapture.stop() }\n", ""),
    (COORD, "X10 the old one gone before the Desktop is on the new one", "        if held { owed = nil; await startAgainAfterSwap(source) }\n        let ms = Int((CFAbsoluteTimeGetCurrent() - now) * 1000)\n        guard headlessDisplay === d, !shuttingDown else { return }\n        await displays.oldGoes(.desktop)\n",
     "        await displays.oldGoes(.desktop)\n        if held { owed = nil; await startAgainAfterSwap(source) }\n        let ms = Int((CFAbsoluteTimeGetCurrent() - now) * 1000)\n        guard headlessDisplay === d, !shuttingDown else { return }\n"),
    (COORD, "X10b the new one taken for made at the old one's rate", "        if let hz = virtualDesktopNow?.hz { virtualDesktopNow?.madeHz = hz }", "        "),
    (COORD, "X11 a new one that is no use left there", "            displays.putBack(.desktop)\n", ""),
    (COORD, "X12 the old one gone from under its windows", "            !StageRelease.leftStage(listed: WindowSizer.liveBounds(of: id), home: item.entry.put, stage: from)\n", "            false\n"),
    (COORD, "X14 the picture left standing where the new display went early", "                if let left { await self.startAgainAfterSwap(left) }\n", ""),
    (ROLE, "X14 a serial's kind by another line", "serial >= 10_000", "serial >= 10_100"),
    (COORD, "X15 in place tried again and again", "                colorInPlaceFailed = true\n", ""),
    (COORD, "X16 in place at a mode it was not asked for", "d.heightPt == size.heightPt, d.hasRequestedMode else", "d.heightPt == size.heightPt else"),
    (COORD, "X17 a screen macOS does not list taken for told", "HDRPolicy.isHDR(room: $0) == hdr } ?? false)", "HDRPolicy.isHDR(room: $0) == hdr } ?? true)"),
    (COORD, "X18 another made whatever the rule says after in place failed", "                guard case .swap = desktopLife.look(seen, at: now) else { return }\n", ""),
    (COORD, "X19 changed in place and the picture left standing", "                if held { owed = nil; await startAgainAfterSwap(source) }\n", ""),
    (COORD, "X20 never in place", "        s.inPlace = s.remakes && colorInPlace\n", ""),
    (COORD, "X13 the rule's swap dropped", "            Task { @MainActor in await self.swapVirtualDesktop() }\n", "            break\n"),
    (STAGE, "N13 the guess of 24 points back", "VirtualDisplaySize.menuRoom(macOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)", "CGFloat(24)"),
    (STAGE, "N14 the room for the bar shrinks to the bar", "                menuInset = max(room, measured)\n", "                menuInset = measured\n"),
    (MANAGER, "W4 every marker says stage", "makeGuard?.willMake(role.rawValue)", "makeGuard?.willMake(\"stage\")"),
    (MANAGER, "W5 the catalog not told of the stage's display", "        if role == .stage { catalog.stageDisplayIDs.insert(d.displayID) }\n", ""),
    (MANAGER, "W6 removed without being destroyed (gone only when its object goes)", "        d.destroy()\n        lookAtScreens(after: .went)\n        goes(role)\n",
     "        lookAtScreens(after: .went)\n        goes(role)\n"),
    (MANAGER, "W7 an old display's termination taken for the new one's",
     "guard gen == generations[role], made[role] != nil, let handler = onLost[role] else { return }",
     "guard made[role] != nil, let handler = onLost[role] else { return }"),
    # The stage
    (STAGE, "W8 the stage makes its display itself again", "made = try displays.make(.stage, widthPt:",
     "made = try VirtualDisplay(name: \"Sill\", widthPt:"),
    (STAGE, "W9 the stage's marker after its old display goes", "        if mayMake, !guarded, tries { displays.willMake(.stage) }\n        destroyDisplay()\n",
     "        destroyDisplay()\n        if mayMake, !guarded, tries { displays.willMake(.stage) }\n"),
    (STAGE, "W10 the stage tells the catalog itself", "        creationFailures = 0\n        let created = Self.ms(since: t0)\n",
     "        creationFailures = 0\n        catalog.stageDisplayIDs.insert(made.displayID)\n        let created = Self.ms(since: t0)\n"),
    (STAGE, "W11 the stage's removal not through SillDisplays", "if let id = displays.remove(.stage) {", "if let id = display?.displayID {"),
    (STAGE, "W12 the stage never hears its display lost", "        displays.onLost[.stage] = { [weak self] in self?.displayLost() }\n", ""),
    (STAGE, "W13 the stage ignores the guard", "guarded = displays.guardHolds", "guarded = false"),
    (STAGE, "W14 the stage's display waited for without the guard", "let up = await displays.waitUntilUp(made, as: .stage, timeout: 3, mayMake: { mayMakeDisplay?() ?? true })",
     "let up = SillDisplays.Up(display: made, online: await made.waitUntilOnline(timeout: 3), shares: nil)"),
    # The Desktop's display (the coordinator)
    (COORD, "H1 a Mac with no screen: never HDR", "refreshHz: Double(hz), hdr: hdr)\n            } catch {\n                if hdr { await makeHeadless", "refreshHz: Double(hz))\n            } catch {\n                if hdr { await makeHeadless"),
    (COORD, "H2 left with no display", "        hdrDisplayRefused = true\n        await ensureHeadlessDisplayIfNeeded()\n", "        hdrDisplayRefused = true\n"),
    (COORD, "H3 tried in HDR for ever", "        hdrDisplayRefused = true\n        await ensureHeadlessDisplayIfNeeded()\n", "        await ensureHeadlessDisplayIfNeeded()\n"),
    (COORD, "H4 one that never came up not made again", "                if hdr { await makeHeadlessWithoutHDR(\"the display never came up\"); return }\n", ""),
    (COORD, "H5 nothing said while it waits", "!saidNoScreenHDR, let line = HDRPolicy.noScreenLine(hdrSeen()) {", "false, let line = HDRPolicy.noScreenLine(hdrSeen()) {"),
    (COORD, "H6 HDR decided before the hellos are in", "            let hdr = HDRPolicy.displayHDR(hdrSeen(making: true))\n            saidNoScreenHDR = false\n", "            let hdr = HDRPolicy.displayHDR(hdrSeen())\n            saidNoScreenHDR = false\n"),
    (COORD, "W15 the coordinator makes the Desktop's display itself again", "                made = try displays.make(.desktop, widthPt:",
     "                made = try VirtualDisplay(name: \"Sill Desktop\", widthPt:"),
    (COORD, "W16 the Desktop's marker not written", "            displays.willMake(.desktop)\n            if testHeadlessFile != nil {",
     "            if testHeadlessFile != nil {"),
    (COORD, "W17 the Desktop's display waited for without the guard", "let d = await displays.waitUntilUp(made, as: .desktop, timeout: 3).display",
     "let d = made; _ = await d.waitUntilOnline(timeout: 3)"),
    (COORD, "W18 a test host makes its display (no longer only said)", "                displays.say(.desktop)\n",
     "                displays.willMake(.desktop)\n"),
    (COORD, "W19 Quit leaves the Desktop's display", "        displays.removeAll()             // the Desktop's display", "        // the Desktop's display"),
    (COORD, "W20 the coordinator registers its own callback again", "        displays.watchReconfiguration { [weak self] in\n",
     "        CGDisplayRegisterReconfigurationCallback({ _, _, _ in }, nil)\n        displays.watchReconfiguration { [weak self] in\n"),
    (COORD, "W21 the coordinator keeps a display of its own", "private var headlessDisplay: VirtualDisplay? { displays.display(.desktop) }",
     "private var headlessDisplay: VirtualDisplay?"),
    (MANAGER, "W22 a said display not taken as up for the guard", "        makes[role] = announced\n        livesWith(role, make: announced)\n",
     "        makes[role] = announced\n"),
    (MANAGER, "W23 remove keeps a said display", "        said.remove(role)\n        listedBy[role] = nil\n", "        listedBy[role] = nil\n"),
    (MANAGER, "W24 removeAll misses the Desktop's display", "for role in SillDisplayRole.allCases { remove(role) }",
     "for role in [SillDisplayRole.stage] { remove(role) }"),
    (MANAGER, "W25 a change's beginning taken for a change", "guard !flags.contains(.beginConfigurationFlag), let context else { return }",
     "guard let context else { return }"),
    (MANAGER, "W26 registered at every call", "        guard onReconfigured == nil else { return }\n", ""),
    # The darkening (PR #400, rule 13): Sill.app's display watch hears macOS's changes through SillDisplays' callback.
    (CURTAIN, "W46 the darkening's display watch registers its own callback again", "        Self.current = self\n        if observer == nil {\n",
     "        Self.current = self\n        _ = CGDisplayRegisterReconfigurationCallback({ _, _, _ in }, nil)\n        if observer == nil {\n"),
    (COORD, "W47 the darkening never hears SillDisplays' changes", "            self.darken.displaysReconfigured()\n", ""),
    (COORD, "W48 the darkening hears them after the coordinator's look and wait",
     "            self.darken.displaysReconfigured()\n            MainWork.began(\"a change of this Mac's displays\")\n            self.lookAtDisplays(changed: true)\n"
     "            self.lookAtWaitingStage()               // the last screen went (StageWait)\n"
     "            self.numbersChanged()                   // the displays' numbers, once they are quiet (DisplayNumbers)\n"
     "            self.arrangeMain()                      // put back before the never-main rule reads the main display\n"
     "            self.lookAtVirtualDesktop()             // its role, the never-main rule (VirtualDesktopLife)\n"
     "            self.releaseHeadlessDisplayIfDone()\n            self.lookAtLid()\n"
     "            await self.followDesktopDisplay(look: true)\n",
     "            MainWork.began(\"a change of this Mac's displays\")\n            self.lookAtDisplays(changed: true)\n"
     "            self.lookAtWaitingStage()               // the last screen went (StageWait)\n"
     "            self.numbersChanged()                   // the displays' numbers, once they are quiet (DisplayNumbers)\n"
     "            self.arrangeMain()                      // put back before the never-main rule reads the main display\n"
     "            self.lookAtVirtualDesktop()             // its role, the never-main rule (VirtualDesktopLife)\n"
     "            self.releaseHeadlessDisplayIfDone()\n            self.lookAtLid()\n"
     "            await self.followDesktopDisplay(look: true)\n"
     "            self.darken.displaysReconfigured()\n"),
    (SCREEN, "W49 PrivacyScreen drops the change", "    func displaysReconfigured() {\n        displays?.reconfigured()\n    }\n",
     "    func displaysReconfigured() {\n    }\n"),
    # The Virtual Desktop (phase 2b's commit 8): the Desktop's role's display, through SillDisplays
    (COORD, "W27 the coordinator makes the Virtual Desktop itself", "            made = try displays.make(.desktop, widthPt: asked.widthPt, heightPt: asked.heightPt, scale: asked.scale, refreshHz: Double(hz),",
     "            made = try VirtualDisplay(name: \"Sill Desktop\", widthPt: asked.widthPt, heightPt: asked.heightPt, scale: asked.scale, refreshHz: Double(hz),"),
    (COORD, "W28 the Virtual Desktop's marker not written", "        displays.willMake(.desktop)\n        let t0 = CFAbsoluteTimeGetCurrent()\n",
     "        let t0 = CFAbsoluteTimeGetCurrent()\n"),
    (MANAGER, "U1 one whose number another's had is forgotten", "            if other.what == .sills { numberHad.insert(other.id) }\n", ""),
    (MANAGER, "U2 any display macOS reads no mode of", "guard let d = made[role], d.displayID != 0, numberHad.contains(d.displayID) else { return false }", "guard let d = made[role], d.displayID != 0 else { return false }"),
    (COORD, "U3 the rule never hears of it", "        s.unread = virtualDesktopUnread\n", ""),
    (COORD, "U4 heard of while the displays still change", "MainWork.uptime() - displaysChangedAt >= DisplayNumbers.settles && displays.unread(.desktop) }", "displays.unread(.desktop) }"),
    (COORD, "U5 every size that did not land is learnt", "        if learns { phoneRefused.insert(VirtualDesktopSize.id(size)) }\n", "        phoneRefused.insert(VirtualDesktopSize.id(size))\n"),
    (COORD, "U6 a size followed to is not one it has had", "            virtualDesktopNow?.size = size\n            virtualDesktopHad.insert(VirtualDesktopSize.id(size))\n", "            virtualDesktopNow?.size = size\n"),
    (COORD, "U7 a make's size refused for good, had or not", "        if !learns { phoneRefused.remove(VirtualDesktopSize.id(asked)) }\n", ""),
    (COORD, "U8 a size that never lands asked at every turn", "        virtualDesktopHad.remove(VirtualDesktopSize.id(size))           // asked once more: not landing again teaches it\n", ""),
    (COORD, "W29 the Virtual Desktop waited for without the guard", "let up = await displays.waitUntilUp(made, as: .desktop, timeout: 3, mayMake: { !lockReading.locked })",
     "let up = SillDisplays.Up(display: made, online: await made.waitUntilOnline(timeout: 3), shares: nil)"),
    (COORD, "W30 the Virtual Desktop never waited to be listed", "        _ = await displays.waitUntilListed(newDisplay, as: .desktop, timeout: 3)\n", ""),
    (COORD, "W30b the Virtual Desktop made without its backing", "refreshHz: Double(hz),\n                                     backing: (backing.wide, backing.high), hdr: hdr)",
     "refreshHz: Double(hz))"),
    (COORD, "W30c its size changed in place twice", "                    answered = (try? d.applyModes([mode(s)], refreshHz: Double(rate))) ?? false\n",
     "                    _ = try? d.applyModes([mode(s)], refreshHz: Double(rate))\n                    answered = (try? d.applyModes([mode(s)], refreshHz: Double(rate))) ?? false\n"),
    (COORD, "W30d its rate changed in place twice",
     "                    answered = (try? d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], refreshHz: Double(rate))) ?? false\n",
     "                    _ = try? d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], refreshHz: Double(rate))\n"
     "                    answered = (try? d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], refreshHz: Double(rate))) ?? false\n"),
    (COORD, "W30e its rate changed at the size turned", "d.applyModes([VirtualDisplay.ModeSize(width: s.widthPt, height: s.heightPt)], refreshHz: Double(rate))",
     "d.applyModes([VirtualDisplay.ModeSize(width: s.heightPt, height: s.widthPt)], refreshHz: Double(rate))"),
    (COORD, "W31 a test host makes the Virtual Desktop", "            displays.say(.desktop)\n            desktopLife.made(.virtualDesktop, at: now)\n",
     "            displays.willMake(.desktop)\n            desktopLife.made(.virtualDesktop, at: now)\n"),
    (COORD, "W32 its windows moved after it went",
     "        let moved = !movesWindows ? (moved: 0, of: 0, to: \"\") : moveVirtualDesktopWindowsOut(waitsForFullScreen: true)\n        displays.remove(.desktop)\n",
     "        displays.remove(.desktop)\n        let moved = !movesWindows ? (moved: 0, of: 0, to: \"\") : moveVirtualDesktopWindowsOut(waitsForFullScreen: true)\n"),
    # The Mac's own screen the main display beside it (#576, #535)
    (COORD, "W50 the main place not given back at the make", "        if desktopLife.handsBackAtMake(virtualDesktopSeen(shown: true)) {\n", "        if false {\n"),
    (COORD, "W51 the screens read once it is made", "        screensBefore = MainDisplay.before(now: placesNow(), kept: screensBefore)     // where the Mac's screens go back to\n", ""),
    (COORD, "W52 the windows back to where it came up", "bringVirtualDesktopWindowsBack(to: newDisplay.bounds)", "bringVirtualDesktopWindowsBack(to: b)"),
    (COORD, "W53 the rule never told it is the main display", "CGMainDisplayID() == $0.displayID } ?? false\n        }\n        return s", "false } ?? false\n        }\n        return s"),
    (COORD, "W54 the rule's hand-back dropped", "            Task { @MainActor in await self.handMainBack() }\n", ""),
    (COORD, "W55 given back on an older look", "        guard desktopLife.look(virtualDesktopSeen(), at: CFAbsoluteTimeGetCurrent()) == .handBack else { return }\n", ""),
    (COORD, "W56 the rule never told macOS did not take it", "        desktopLife.handedBack(took: took)\n", ""),
    (COORD, "W57 the headless release takes it from under a device", "            if await self.headlessStaysAsVirtualDesktop() { return }\n", ""),
    (COORD, "W58 first among the Desktop's displays as the Virtual Desktop", "{ hasHeadlessDisplay && desktopLife.role != .virtualDesktop }\n", "{ hasHeadlessDisplay }\n"),
    (COORD, "W59 a mirror taken out of its set", "        for (id, o) in origins where CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay {\n", "        for (id, o) in origins {\n"),
    (COORD, "W60 a guess kept by macOS", "code = Self.configureOrigins(plan.origins, remember: plan.remember)", "code = Self.configureOrigins(plan.origins, remember: true)"),
    (COORD, "W61 a test host moves this Mac's displays",
     "        if testVirtualDesktop {\n            took = testMainDisplay?.handBack(remember: plan.remember) ?? false\n        } else {\n", "        do {\n"),
    (COORD, "W62 the dark lifted while the displays move", "        case .remove, .handBack: return true\n", "        case .remove: return true\n"),
    (COORD, "W33 Quit leaves its windows on it", "        if desktopLife.role == .virtualDesktop { _ = moveVirtualDesktopWindowsOut(waitsForFullScreen: false) }\n", ""),
    (COORD, "W34 Quit waits for a full-screen window", "moveVirtualDesktopWindowsOut(waitsForFullScreen: false) }",
     "moveVirtualDesktopWindowsOut(waitsForFullScreen: true) }"),
    (COORD, "W35 macOS's removal of the Desktop's display unheard", "        displays.onLost[.desktop] = { [weak self] in self?.desktopDisplayLost() }\n", ""),
    # Rule A (2026-11-24): its size is the device's space, the viewport's panel
    (COORD, "W36 the space read as the room", "private static func space(_ v: Viewport) -> CGSize { CGSize(width: v.width, height: v.height) }",
     "private static func space(_ v: Viewport) -> CGSize { CGSize(width: v.room?.width ?? v.width, height: v.room?.height ?? v.height) }"),
    (COORD, "W37 the make sized by the room", "        VirtualDesktopSize.device(space: Self.space(v), screen: Self.screen(v), refused: phoneRefused)",
     "        VirtualDesktopSize.device(space: v.room.map { CGSize(width: $0.width, height: $0.height) } ?? Self.space(v), screen: Self.screen(v), refused: phoneRefused)"),
    (COORD, "W38 made with its own pixels alone", "let backing = VirtualDesktopSize.backing(made: asked, follows: follows)",
     "let backing = VirtualDesktopSize.backing(made: asked, follows: false)"),
    (COORD, "W39 followed while it does not show", "guard VirtualDesktopSize.choice(config.virtualDesktopSize) == .device, virtualDesktopShown,",
     "guard VirtualDesktopSize.choice(config.virtualDesktopSize) == .device,"),
    (COORD, "W40 a tap told from a turn by this viewport alone", "VirtualDesktopSize.cause(roomBefore: before?.room",
     "VirtualDesktopSize.cause(roomBefore: v.room"),
    # An iPhone, pixel for pixel (run 6, 2026-11-25)
    (COORD, "W41 the device's screen never read", "        VirtualDesktopSize.device(space: Self.space(v), screen: Self.screen(v), refused: phoneRefused)",
     "        VirtualDesktopSize.device(space: Self.space(v), screen: nil, refused: phoneRefused)"),
    (COORD, "W42 a size macOS did not keep asked again", "        VirtualDesktopSize.device(space: Self.space(v), screen: Self.screen(v), refused: phoneRefused)",
     "        VirtualDesktopSize.device(space: Self.space(v), screen: Self.screen(v), refused: [])"),
    (COORD, "W43 the follow sized as before", "              let size = deviceSize(v) else { return }\n        let cause",
     "              let size = VirtualDesktopSize.device(space: Self.space(v)) else { return }\n        let cause"),
    (COORD, "W44 a make that came up elsewhere kept", "        if await notKeptAtMake(asked, came: came, works: works) { return }\n", ""),
    (COORD, "W45 a follow that did not land left letterboxed", "            phoneSizeNotKept(size, failure: failure, learns: VirtualDesktopSize.saysNotKept(size, outcome: outcome, had: virtualDesktopHad), why: why, at: now)\n            // A Mac's display",
     "            // A Mac's display"),
]
caught = 0
originals = {}
try:
    for path, name, old, new in MUTANTS:
        full = os.path.join(WT, path)
        orig = originals.setdefault(path, open(full).read())
        if orig.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
        with tempfile.TemporaryDirectory() as t:
            exe = os.path.join(t, "c")
            try:
                if path == ROLE:
                    mf = os.path.join(t, "SillDisplayRole.swift"); open(mf, "w").write(orig.replace(old, new, 1))
                    subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, mf], capture_output=True, text=True)
                else:
                    open(full, "w").write(orig.replace(old, new, 1))
                    subprocess.run([os.path.join(HERE, "build.sh"), WT, exe], capture_output=True, text=True)
                if not os.path.exists(exe):
                    print(f"{name}: did not compile (caught)"); caught += 1; continue
                r = subprocess.run([exe, WT], capture_output=True, text=True, timeout=300)
            finally:
                if path != ROLE: open(full, "w").write(orig)
        if r.returncode != 0:
            caught += 1
            failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            print(f"{name}: caught ({failed[0][:110] if failed else f'exit {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
finally:
    for path, text in originals.items():
        open(os.path.join(WT, path), "w").write(text)
print(f"{caught} of {len(MUTANTS)} mutants caught")
sys.exit(0 if caught == len(MUTANTS) else 1)
