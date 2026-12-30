import Foundation

// Sill.app's side of Sill Camera (docs/camera-plan.md §6.5, §7, §11, step 8), compiled as one module with Sill Camera's
// own rules (module.txt): CameraExtensionPolicy (what Sill asks macOS for and when, macOS's answers, what Settings ›
// Streaming's camera section says, its words, buttons and log lines, the dry run's script) and CameraSinkPolicy (the
// state Sill writes into Sill Camera, the app its demand names, the sink's two frames with the newest winning). Step by
// step, then 20,000 random lives of each against their invariants: nothing asked while the switch is off, nor ever by a
// Sill.app that may not ask; an activation only when the switch goes on or Try Again; a removal only when asked; Sill's
// feed reaching Sill Camera always shows it working, a switch off never does; what is remembered as installed is what
// macOS last said; the sink's queue never past its two, its frames in order, none a second old from the wait.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias X = CameraExtensionPolicy
typealias S = CameraSinkPolicy

/// SplitMix64: the same lives on every run.
struct Rand: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.upperBound - r.lowerBound + 1)) }
    mutating func chance(_ p: Double) -> Bool { Double(next() % 1_000_000) / 1_000_000 < p }
}

/// Sill.app in /Applications with Sill Camera inside and the install entitlement: it may ask.
func facts(real: Bool = true, apps: Bool = true, inside: Bool = true, entitled: Bool = true, installed: String? = nil,
           build: String = "1700") -> X.Facts {
    X.Facts(real: real, inApplications: apps, extensionInside: inside, entitled: entitled, installedBuild: installed, build: build)
}

func asks(_ effects: [X.Effect]) -> Bool { effects.contains(.activate) }
func removes(_ effects: [X.Effect]) -> Bool { effects.contains(.deactivate) }
func lines(_ effects: [X.Effect]) -> [String] { effects.compactMap { if case .line(let l) = $0 { return l }; return nil } }
func remembered(_ effects: [X.Effect]) -> String?? {
    for e in effects { if case .remember(let b) = e { return .some(b) } }
    return .none
}

// MARK: - Who may ask

do {
    check(X.identifier == "me.saffer.sill.mac.camera" && X.errorDomain == "OSSystemExtensionErrorDomain", "Sill Camera's identifier and the error domain")
    for real in [false, true] { for apps in [false, true] { for inside in [false, true] { for entitled in [false, true] {
        let f = facts(real: real, apps: apps, inside: inside, entitled: entitled)
        let want: CameraExtensionState? = !real ? nil : (!inside || !entitled) ? .unsupportedBuild : !apps ? .needsApplications : nil
        check(X.refusal(f) == want, "refusal(real \(real), Applications \(apps), inside \(inside), entitled \(entitled)) = \(String(describing: X.refusal(f))), not \(String(describing: want))")
    } } } }
}

// MARK: - The switch

do {
    // Off at launch, as by default: nothing at all.
    var m = X.Model(facts: facts())
    check(X.handle(.switchChanged(false), &m).isEmpty && m.request == .none, "off at launch: nothing asked, nothing said")
    check(X.shown(m, sink: .stopped, use: nil) == .off(installed: false), "off, never installed: nothing to say")
    check(X.words(.off(installed: false), macOS: 27) == X.Words(line: nil, attention: false, button: nil, remove: false), "off: the switch and footnote alone")

    // On: a first install.
    var e = X.handle(.switchChanged(true), &m)
    check(e == [.activate, .line("Camera extension: activation requested.")] && m.request == .activating(.install) && m.switchOn,
          "on: one activation, its line (\(e))")
    check(X.shown(m, sink: .looking, use: nil) == .installing, "on, no answer yet, never installed: installing")
    check(X.handle(.switchChanged(true), &m).isEmpty, "on again: nothing more asked")
    check(X.handle(.tryAgain, &m) == [.activate, .line("Camera extension: activation requested.")], "Try Again asks again")

    // The one installed starts; another build is replaced.
    var same = X.Model(facts: facts(installed: "1700"))
    _ = X.handle(.switchChanged(true), &same)
    check(same.request == .activating(.start) && X.shown(same, sink: .looking, use: nil) == .starting, "installed, this build: starting")
    var older = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &older)
    check(older.request == .activating(.start) && X.shown(older, sink: .looking, use: nil) == .starting, "installed, another build: starting, until macOS asks")
    e = X.handle(.replacing(from: "1650", to: "1700"), &older)
    check(e == [.line("Camera extension: replacing build 1650 with 1700.")] && older.request == .activating(.update)
          && X.shown(older, sink: .looking, use: nil) == .updating, "macOS asks to replace: replaced, said, updating")
    var notAsked = X.Model(facts: facts())
    check(X.handle(.replacing(from: "1", to: "2"), &notAsked).isEmpty && notAsked.request == .none, "a replacement outside an activation: nothing")
    check(X.handle(.needsApproval, &notAsked).isEmpty && notAsked.request == .none, "an approval outside an activation: nothing")

    // A Sill.app that may not ask says why, and asks nothing.
    for (f, want) in [(facts(inside: false), CameraExtensionState.unsupportedBuild), (facts(entitled: false), .unsupportedBuild),
                      (facts(apps: false), .needsApplications)] {
        var r = X.Model(facts: f)
        let effects = X.handle(.switchChanged(true), &r)
        check(!asks(effects) && r.request == .none && X.shown(r, sink: .looking, use: nil) == want, "refused: \(want), nothing asked (\(effects))")
        check(lines(effects).first?.hasPrefix("Camera extension: not asked: ") == true, "refused: its line (\(lines(effects)))")
        check(!asks(X.handle(.tryAgain, &r)), "refused: Try Again asks nothing either")
    }
    check(lines(X.handle(.switchChanged(true), &notAsked)) == ["Camera extension: activation requested."], "the real request's line")
    // The dry run asks nobody, and says so.
    var dry = X.Model(facts: facts(real: false, apps: false, inside: false, entitled: false))
    e = X.handle(.switchChanged(true), &dry)
    check(e == [.activate, .line("Camera extension: activation requested (dry run: nothing asked of macOS).")], "the dry run plays an activation, saying so (\(e))")

    // Off again: nothing to cancel, nothing asked, Sill Camera stays.
    e = X.handle(.switchChanged(false), &m)
    check(!asks(e) && !removes(e) && m.request == .none && !m.switchOn, "off: nothing asked, nothing removed (\(e))")
    check(lines(e) == ["Camera extension: Use iPhone and iPad cameras off; Sill Camera is not installed."], "off's line, never installed")
    check(X.handle(.tryAgain, &m).isEmpty, "off: Try Again asks nothing")
}

// MARK: - macOS's answers

do {
    var m = X.Model(facts: facts())
    _ = X.handle(.switchChanged(true), &m)
    var e = X.handle(.needsApproval, &m)
    check(e == [.line("Camera extension: waits for approval in System Settings.")] && m.request == .needsApproval, "approval needed: said")
    check(X.shown(m, sink: .looking, use: nil) == .awaitingApproval, "waiting for approval")
    let w15 = X.words(.awaitingApproval, macOS: 27)
    check(w15.line == "Waiting for approval: in System Settings › General › Login Items & Extensions, click ⓘ beside Camera Extensions and turn on Sill Camera."
          && w15.attention && w15.button == .openSettings(.loginItems) && !w15.remove, "macOS 15 and later: Login Items & Extensions (\(w15))")
    check(X.words(.awaitingApproval, macOS: 15) == w15, "macOS 15 itself: the same")
    let w14 = X.words(.awaitingApproval, macOS: 14)
    check(w14.line == "Waiting for approval: in System Settings › Privacy & Security, click Allow for Sill." && w14.button == .openSettings(.privacySecurity),
          "macOS 14: Privacy & Security (\(w14))")

    e = X.handle(.completed, &m)
    check(e == [.remember("1700"), .active, .line("Camera extension: activated (build 1700).")] && m.request == .activated && m.facts.installedBuild == "1700",
          "approved: activated, remembered (\(e))")
    check(X.shown(m, sink: .looking, use: nil) == .starting, "activated, the feed not there yet: starting")
    check(X.shown(m, sink: .feeding, use: nil) == .ready, "the feed reaches Sill Camera: ready")
    check(X.shown(m, sink: .feeding, use: X.Use(app: "FaceTime", device: "iPad")) == .inUse(app: "FaceTime", device: "iPad"), "an app uses it: in use")
    // 2026-12-22: the app sees words though the pictures go in. Said while an app uses it; without one there is nothing to see.
    let unseen = X.shown(m, sink: .unseen, use: X.Use(app: "Photo Booth", device: "iPhone Duo"))
    check(unseen == .noPicture(app: "Photo Booth", device: "iPhone Duo") && X.shown(m, sink: .unseen, use: nil) == .ready, "pictures that no app sees: said (\(unseen))")
    let wu = X.words(unseen, macOS: 27)
    check(wu.line == "Photo Booth shows Sill Camera’s words, not iPhone Duo’s picture, though it comes. Quit Sill and open it again; Show Log… in Sill’s menu says why."
          && wu.attention && wu.button == nil && wu.remove, "its words: \(wu)")
    check(X.words(.noPicture(app: nil, device: "iPad"), macOS: 27).line?.hasPrefix("An app shows") == true && X.words(.noPicture(app: "", device: "iPad"), macOS: 27).line?.hasPrefix("An app shows") == true, "an app Sill Camera cannot name")
    check(X.extensionRow(unseen, macOS: 27) == .allowed && X.failure(.unseen, activated: true) == nil, "allowed in Permissions, and no failure of the feed")
    check(X.shown(m, sink: .refused(nil), use: nil) == .notFed(.unknown), "activated but the feed refused, no reason: said")
    check(X.shown(m, sink: .cameraDenied, use: nil) == .cameraDenied, "camera access denied: said")
    // 2026-11-29: never "Starting…" in silence. Each reason Sill Camera gives, no answer, no device, an older Sill Camera.
    for (reason, why) in [("notSill", X.Why.notSill), ("changed", .changed), ("elsewhere", .elsewhere), ("unchecked", .unchecked), ("busy", .busy), ("later", .unknown)] {
        check(X.shown(m, sink: .refused(reason), use: nil) == .notFed(why), "activated, refused (\(reason)): \(X.shown(m, sink: .refused(reason), use: nil))")
    }
    check(X.shown(m, sink: .noAnswer, use: nil) == .notFed(.noAnswer), "activated, no answer: said")
    check(X.shown(m, sink: .notFound, use: nil) == .notFed(.notFound), "activated, no device: said")
    check(X.shown(m, sink: .oldExtension, use: nil) == .notFed(.old), "activated, an older Sill Camera still running: said")
    check(X.shown(m, sink: .connecting, use: nil) == .starting, "activated, asked and waiting (under the answer's wait): starting")
    var startOnly = X.Model(facts: facts(installed: "1700"))
    _ = X.handle(.switchChanged(true), &startOnly)
    check(X.shown(startOnly, sink: .refused("unchecked"), use: nil) == .notFed(.unchecked) && X.shown(startOnly, sink: .noAnswer, use: nil) == .notFed(.noAnswer),
          "starting the one installed (no answer from macOS yet): a refusal or no answer said too")
    check(X.shown(startOnly, sink: .notFound, use: nil) == .starting && X.shown(startOnly, sink: .oldExtension, use: nil) == .starting,
          "before macOS says it is active: no device, or an older one, is not yet a problem")
    var updating = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &updating)
    _ = X.handle(.replacing(from: "1650", to: "1700"), &updating)
    check(X.shown(updating, sink: .oldExtension, use: nil) == .updating && X.shown(updating, sink: .refused("notSill"), use: nil) == .updating,
          "an update under way: the older Sill Camera's refusal is the update's to end (updating)")
    // Every reason Sill Camera can give is one Sill words as its own, each different.
    let whys = CameraFeedPolicy.Refusal.allCases.map { X.why($0.rawValue) }
    check(!whys.contains(.unknown) && Set(whys.map { "\($0)" }).count == CameraFeedPolicy.Refusal.allCases.count,
          "each of Sill Camera's reasons read as its own (\(whys))")
    check(X.why(nil) == .unknown && X.why("") == .unknown && X.why("NotSill") == .unknown, "no reason, or one this Sill does not know: unknown")

    // Approved after the switch went off: installed all the same, unused.
    var late = X.Model(facts: facts())
    _ = X.handle(.switchChanged(true), &late)
    _ = X.handle(.needsApproval, &late)
    _ = X.handle(.switchChanged(false), &late)
    check(late.request == .none, "off while waiting: the request forgotten (macOS's stays pending until Sill quits)")
    e = X.handle(.completed, &late)
    check(remembered(e) == .some("1700") && late.request == .none && X.shown(late, sink: .stopped, use: nil) == .off(installed: true),
          "approved after off: remembered as installed, the switch still off (\(e))")
    let off = X.words(.off(installed: true), macOS: 27)
    check(off.line == "Sill Camera stays installed while this is off, and apps still list it." && off.remove && !off.attention, "off, installed: said, removable")
    check(lines(X.handle(.switchChanged(true), &late)) == ["Camera extension: activation requested."] && late.request == .activating(.start), "on again: starts it")
    check(lines(X.handle(.switchChanged(false), &late)) == ["Camera extension: Use iPhone and iPad cameras off: Sill stops feeding Sill Camera, which stays installed (Remove Sill Camera… takes it off this Mac)."],
          "off's line, installed: it only stops the feed, and says how to remove it")

    // After a restart.
    var reboot = X.Model(facts: facts())
    _ = X.handle(.switchChanged(true), &reboot)
    e = X.handle(.completesAfterReboot, &reboot)
    check(remembered(e) == .some("1700") && reboot.request == .rebootNeeded && X.shown(reboot, sink: .looking, use: nil) == .needsRestart, "after a restart: said")

    // Failures, by code.
    let cases: [(Int, CameraExtensionState)] = [(2, .unsupportedBuild), (3, .needsApplications), (4, .unsupportedBuild), (10, .forbidden),
                                                (8, .failed("its signature isn’t valid")), (9, .failed("macOS couldn’t validate it")),
                                                (11, .failed("the request was cancelled")), (13, .failed("an administrator has to allow it")),
                                                (1, .failed("macOS gave no reason")), (77, .failed("error 77"))]
    for (code, want) in cases {
        var f = X.Model(facts: facts())
        _ = X.handle(.switchChanged(true), &f)
        let effects = X.handle(.failed(.systemExtension(code)), &f)
        check(f.request == .failed(.systemExtension(code)) && X.shown(f, sink: .looking, use: nil) == want, "code \(code): \(X.shown(f, sink: .looking, use: nil)), not \(want)")
        check(lines(effects) == ["Camera extension: failed: \(X.reason(.systemExtension(code)))."], "code \(code): its line")
        check(asks(X.handle(.tryAgain, &f)), "code \(code): Try Again asks again")
    }
    var other = X.Model(facts: facts())
    _ = X.handle(.switchChanged(true), &other)
    _ = X.handle(.failed(X.Failure(domain: "NSCocoaErrorDomain", code: 4)), &other)
    check(X.shown(other, sink: .looking, use: nil) == .failed("error 4 (NSCocoaErrorDomain)"), "another domain's code 4 is no missing extension")
    var superseded = X.Model(facts: facts())
    _ = X.handle(.switchChanged(true), &superseded)
    check(X.handle(.failed(.systemExtension(12)), &superseded).isEmpty && superseded.request == .activating(.install), "superseded: its own answer follows")
    let failed = X.words(.failed("its signature isn’t valid"), macOS: 27)
    check(failed.line == "Couldn’t install Sill Camera: its signature isn’t valid." && failed.attention && failed.button == .tryAgain, "a failure: why, and Try Again")
    var reasons = Set<String>()
    for code in 1...13 { reasons.insert(X.reason(.systemExtension(code))) }
    check(reasons.count == 13 && !reasons.contains(where: \.isEmpty), "thirteen reasons, each its own")
    check((0...14).allSatisfy { X.shownReason(.systemExtension($0)) == X.reason(.systemExtension($0)) }, "the section says in English what the log says")
}

// MARK: - Removal, and System Settings' switch

do {
    var m = X.Model(facts: facts(installed: "1700"))
    _ = X.handle(.switchChanged(true), &m)
    _ = X.handle(.completed, &m)
    var e = X.handle(.remove, &m)
    check(e == [.deactivate, .line("Camera extension: Remove Sill Camera…: Sill stops feeding it and asks macOS to remove it.")] && !m.switchOn && m.request == .removing,
          "Remove: the switch off, one removal, one line (\(e))")
    // The switch Remove turns off after it (AppModel.removeSillCamera) finds it off: no "stays installed" line follows.
    check(X.handle(.switchChanged(false), &m).isEmpty && m.request == .removing, "Remove, then the switch: nothing more said or asked")
    check(X.shown(m, sink: .stopped, use: nil) == .removing, "removing")
    e = X.handle(.removeCompleted(afterRestart: false), &m)
    check(e == [.remember(nil), .line("Camera extension: removed.")] && m.facts.installedBuild == nil && X.shown(m, sink: .stopped, use: nil) == .removed(afterRestart: false),
          "removed: forgotten (\(e))")
    check(X.words(.removed(afterRestart: false), macOS: 27).line == "Sill Camera was removed.", "removed's words")
    e = X.handle(.switchChanged(true), &m)
    check(m.request == .activating(.install) && asks(e) && lines(e) == ["Camera extension: activation requested."], "on again after removal: a fresh install")
    // macOS finishes the removal only at the next restart (it lists the copy as waiting to uninstall): said, and an
    // activation meanwhile says the old copy stays listed.
    var later = X.Model(facts: facts(installed: "1700"))
    _ = X.handle(.switchChanged(true), &later)
    _ = X.handle(.completed, &later)
    _ = X.handle(.remove, &later)
    e = X.handle(.removeCompleted(afterRestart: true), &later)
    check(e == [.remember(nil), .line("Camera extension: removed once this Mac restarts (until then macOS lists it as waiting to uninstall).")]
          && later.removalAwaitsRestart && X.shown(later, sink: .stopped, use: nil) == .removed(afterRestart: true), "removed once the Mac restarts: said (\(e))")
    let lw = X.words(.removed(afterRestart: true), macOS: 27)
    check(lw.line == "Sill Camera will be removed when this Mac restarts." && !lw.attention && !lw.remove && lw.button == nil, "its words")
    e = X.handle(.switchChanged(true), &later)
    check(asks(e) && later.request == .activating(.install)
          && lines(e) == ["Camera extension: activation requested; the copy removed earlier stays listed by macOS until this Mac restarts."],
          "on again before the restart: a fresh install, beside the copy macOS still lists (\(e))")

    var gone = X.Model(facts: facts(installed: "1700"))
    _ = X.handle(.remove, &gone)
    e = X.handle(.removeFailed(.systemExtension(4)), &gone)
    check(remembered(e) == .some(nil) && gone.request == .removed && lines(e) == ["Camera extension: removed (it was not installed)."], "nothing to remove: as removed")
    var refused = X.Model(facts: facts(installed: "1700"))
    _ = X.handle(.remove, &refused)
    e = X.handle(.removeFailed(.systemExtension(13)), &refused)
    check(remembered(e) == .none && refused.request == .removeFailed(.systemExtension(13)) && refused.facts.installedBuild == "1700"
          && X.shown(refused, sink: .stopped, use: nil) == .removeFailed("an administrator has to allow it"), "a refused removal: said, still installed")
    let rf = X.words(.removeFailed("an administrator has to allow it"), macOS: 27)
    check(rf.line == "Couldn’t remove Sill Camera: an administrator has to allow it." && rf.remove && rf.attention, "a refused removal: Remove again")
    var dryRemove = X.Model(facts: facts(real: false))
    check(lines(X.handle(.remove, &dryRemove)) == ["Camera extension: Remove Sill Camera…: Sill stops feeding it and asks macOS to remove it (dry run: nothing asked of macOS)."],
          "the dry run's removal says so")

    var s = X.Model(facts: facts(installed: "1700"))
    _ = X.handle(.switchChanged(true), &s)
    _ = X.handle(.completed, &s)
    e = X.handle(.enabledInSettings(false), &s)
    check(s.disabledInSettings && e == [.line("Camera extension: turned off in System Settings.")], "turned off in System Settings: said")
    check(X.shown(s, sink: .looking, use: nil) == .disabledInSettings, "turned off there: the section says where")
    check(X.handle(.enabledInSettings(false), &s).isEmpty, "off there again: nothing new")
    let ds = X.words(.disabledInSettings, macOS: 27)
    check(ds.line == "Sill Camera is turned off in System Settings › General › Login Items & Extensions." && ds.button == .openSettings(.loginItems), "its words")
    e = X.handle(.enabledInSettings(true), &s)
    check(!s.disabledInSettings && e == [.line("Camera extension: turned on in System Settings."), .lookAgain], "turned on there again: said, and looked for at once (\(e))")
    check(X.handle(.enabledInSettings(true), &s) == [.lookAgain], "on, its off never heard: looked for all the same, nothing said twice")
    // macOS says off and on too while it replaces one (2026-12-24, 00:00:29): the new one is not there yet, and a look then
    // would read the cameras too early (§21.1).
    var r = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &r)
    _ = X.handle(.replacing(from: "1650", to: "1700"), &r)
    check(X.handle(.enabledInSettings(false), &r) == [.line("Camera extension: turned off in System Settings.")]
          && X.handle(.enabledInSettings(true), &r) == [.line("Camera extension: turned on in System Settings.")], "off and on inside a replacement: no look")
    check(X.handle(.completed, &r).contains(.active) && r.request == .activated && !r.disabledInSettings, "then active: the wait begins")
    _ = X.handle(.switchChanged(false), &r)
    _ = X.handle(.enabledInSettings(false), &r)
    check(!X.handle(.enabledInSettings(true), &r).contains(.lookAgain), "on in System Settings while Sill's switch is off: no look")
}

// MARK: - Kept, or replaced (2026-12-24, docs/camera-plan.md §25)

let stampA = String(repeating: "0a", count: 32), stampB = String(repeating: "0b", count: 32)
do {
    func installed(_ stamp: String?, enabled: Bool = true, awaiting: Bool = false, uninstalling: Bool = false) -> X.Installed {
        X.Installed(build: "3105", stamp: stamp, enabled: enabled, awaitingApproval: awaiting, uninstalling: uninstalling)
    }
    check(X.isStamp(stampA) && X.isStamp(String(repeating: "9f", count: 32)), "a SHA-256 in lowercase")
    for bad in [nil, "", "3197", String(stampA.dropLast()), stampA + "0", stampA.uppercased(), String(stampA.dropLast()) + "g", String(stampA.dropLast()) + " "] {
        check(!X.isStamp(bad), "no stamp: \(bad ?? "nil")")
        check(!X.keeps(installed(bad), own: bad, mustReplace: false), "two of “\(bad ?? "nil")” are not the same Sill Camera: replaced")
    }
    check(X.keeps(installed(stampA), own: stampA, mustReplace: false), "built from the same: kept")
    check(!X.keeps(installed(stampB), own: stampA, mustReplace: false), "built from something else: replaced")
    check(!X.keeps(installed(nil), own: stampA, mustReplace: false), "none in the installed one (every build before): replaced")
    check(!X.keeps(installed(stampA), own: nil, mustReplace: false), "none in this Sill's: replaced")
    check(X.keeps(installed(stampA, enabled: false), own: stampA, mustReplace: false), "turned off in System Settings: kept, off")
    check(!X.keeps(installed(stampA, awaiting: true), own: stampA, mustReplace: false), "never approved: replaced, so its approval is asked again")
    check(!X.keeps(installed(stampA, uninstalling: true), own: stampA, mustReplace: false), "on its way out: replaced")
    check(!X.keeps(installed(stampA), own: stampA, mustReplace: true), "kept once and it did not start: replaced")

    // The installed one's stamp, from macOS's own copies.
    func copy(_ folder: String, _ build: String?, _ stamp: String?, version: String = "0.7.1", id: String = X.identifier) -> X.Bundled {
        X.Bundled(path: folder + "/me.saffer.sill.mac.camera.systemextension", identifier: id, build: build, version: version, stamp: stamp)
    }
    let sys = "/Library/SystemExtensions/"
    let copies = [copy(sys + "A", "3058", stampB), copy(sys + "B", "3105", stampA), copy(sys + "C", "3030", nil)]
    check(X.systemFolder == sys, "macOS's folder of the extensions it runs")
    check(X.stamp(of: "3105", version: "0.7.1", among: copies) == stampA && X.stamp(of: "3058", version: "0.7.1", among: copies) == stampB, "by its build")
    check(X.stamp(of: "3030", version: "0.7.1", among: copies) == nil && X.stamp(of: "1", version: "0.7.1", among: copies) == nil
          && X.stamp(of: "3105", version: "0.7.1", among: []) == nil, "none there, or none in it")
    check(X.stamp(of: "3105", version: "0.7.2", among: copies) == nil, "the same build of another version is another")
    check(X.stamp(of: "3105", version: "0.7.1", among: [copy("/Applications/Sill.app/Contents/Library/SystemExtensions", "3105", stampA)]) == nil,
          "the app's own copy never answers for the installed one")
    check(X.stamp(of: "3105", version: "0.7.1", among: [copy(sys + "B", "3105", stampA, id: "io.example.camera")]) == nil, "nor another app's")
    check(X.stamp(of: "3105", version: "0.7.1", among: [copy(sys + "B", "3105", "3105")]) == nil, "nor a build number for a stamp")
    check(X.stamp(of: "3105", version: "0.7.1", among: copies + [copy(sys + "D", "3105", stampA)]) == stampA, "two copies of one build, the same")
    check(X.stamp(of: "3105", version: "0.7.1", among: copies + [copy(sys + "D", "3105", stampB)]) == nil
          && X.stamp(of: "3105", version: "0.7.1", among: copies + [copy(sys + "D", "3105", nil)]) == nil, "two of one build that differ: not known, so replaced")

    // Kept: macOS answers the request as cancelled, and Sill Camera is active as one that was there.
    var m = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &m)
    check(X.handle(.keeping(build: "1650", enabled: true), &m).isEmpty && X.shown(m, sink: .looking, use: nil) == .starting, "kept: starting, no word of an update")
    var e = X.handle(.failed(.systemExtension(11)), &m)
    check(e == [.remember("1650"), .active, .line("Camera extension: unchanged since build 1650, kept.")] && m.request == .activated && m.kept && m.keeping == nil
          && m.facts.installedBuild == "1650" && !m.disabledInSettings, "cancelled, as asked: active, no failure (\(e))")
    check(X.shown(m, sink: .feeding, use: nil) == .ready && X.shown(m, sink: .notFound, use: nil) == .notFed(.notFound), "then as any other that is active")
    // macOS cancelling a request Sill did not have cancelled is a failure, as it was.
    var plain = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &plain)
    _ = X.handle(.failed(.systemExtension(11)), &plain)
    check(plain.request == .failed(.systemExtension(11)) && !plain.kept, "cancelled unasked: a failure")
    // Another failure after keeping is one, and leaves nothing behind for the next request.
    var other = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &other)
    _ = X.handle(.keeping(build: "1650", enabled: true), &other)
    _ = X.handle(.failed(.systemExtension(10)), &other)
    check(other.request == .failed(.systemExtension(10)) && other.keeping == nil && !other.kept, "another failure stays one")
    // Completed all the same: what runs is still the one that was kept.
    var done = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &done)
    _ = X.handle(.keeping(build: "1650", enabled: true), &done)
    check(remembered(X.handle(.completed, &done)) == .some("1650") && done.kept, "completed after keeping: the kept build remembered")
    // Turned off in System Settings: kept, off, said; on again: looked for.
    var off = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &off)
    _ = X.handle(.keeping(build: "1650", enabled: false), &off)
    e = X.handle(.failed(.systemExtension(11)), &off)
    check(lines(e) == ["Camera extension: unchanged since build 1650, kept (turned off in System Settings)."] && X.shown(off, sink: .notFound, use: nil) == .disabledInSettings,
          "kept, its switch off: said so, in Settings too (\(e))")
    check(X.handle(.enabledInSettings(true), &off).contains(.lookAgain) && X.shown(off, sink: .looking, use: nil) == .starting, "its switch on: looked for at once")
    // The switch off, or Remove, before macOS answered.
    var late = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &late)
    _ = X.handle(.keeping(build: "1650", enabled: true), &late)
    _ = X.handle(.switchChanged(false), &late)
    e = X.handle(.failed(.systemExtension(11)), &late)
    check(late.request == .none && remembered(e) == .some("1650") && X.shown(late, sink: .stopped, use: nil) == .off(installed: true), "kept after the switch went off: installed, off")
    var going = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &going)
    _ = X.handle(.keeping(build: "1650", enabled: true), &going)
    _ = X.handle(.remove, &going)
    _ = X.handle(.failed(.systemExtension(11)), &going)
    check(going.request == .removing && !going.kept, "Remove before the answer: still being removed")
    var nobody = X.Model(facts: facts(installed: "1650"))
    check(X.handle(.keeping(build: "1650", enabled: true), &nobody).isEmpty && nobody.keeping == nil, "kept outside an activation: nothing")

    // Kept, and it never starts: this Sill's takes its place, once.
    check(X.handle(.notStarting, &off).isEmpty == false, "one kept that is on now and does not start: replaced")
    e = X.handle(.notStarting, &m)
    check(e == [.line("Camera extension: the one kept (build 1650) doesn't start; Sill puts its own in its place."), .activate, .line("Camera extension: activation requested.")]
          && m.mustReplace && m.request == .activating(.start), "kept and not started: asked again (\(e))")
    check(X.handle(.notStarting, &m).isEmpty, "said again while that request runs: nothing")
    _ = X.handle(.replacing(from: "1650", to: "1700"), &m)
    _ = X.handle(.completed, &m)
    check(m.request == .activated && !m.kept && m.facts.installedBuild == "1700" && X.handle(.notStarting, &m).isEmpty, "replaced, and still not started: never again")
    var fresh = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &fresh)
    _ = X.handle(.replacing(from: "1650", to: "1700"), &fresh)
    _ = X.handle(.completed, &fresh)
    check(X.handle(.notStarting, &fresh).isEmpty && fresh.request == .activated, "one just replaced: nothing Sill can ask makes macOS start it")
    var disabled = X.Model(facts: facts(installed: "1650"))
    _ = X.handle(.switchChanged(true), &disabled)
    _ = X.handle(.keeping(build: "1650", enabled: false), &disabled)
    _ = X.handle(.failed(.systemExtension(11)), &disabled)
    check(X.handle(.notStarting, &disabled).isEmpty, "turned off by the person: not there by choice, never replaced for it")
}

// MARK: - macOS did not start it (2026-12-24)

do {
    for (listed, elapsed, want) in [(false, 0.0, S.Missing.no), (false, 9.9, .no), (false, 9.95, .say), (false, 10, .say), (false, 29.9, .say), (false, 30, .notStarting), (false, 4_000, .notStarting),
                                    (true, 40, .no), (nil, 40, .no)] as [(Bool?, Double, S.Missing)] {
        check(S.missing(listed: listed, elapsed: elapsed) == want, "listed \(String(describing: listed)) after \(elapsed) s: \(S.missing(listed: listed, elapsed: elapsed)), not \(want)")
    }
    let w = X.words(.notFed(.notFound), macOS: 27)
    check(w.button == .openSettings(.loginItems) && w.attention && w.remove && X.words(.notFed(.notFound), macOS: 15) == w, "with the button to its switch, macOS 15 and later")
    let w14 = X.words(.notFed(.notFound), macOS: 14)
    check(w14.line == "Sill Camera didn’t start. Quit Sill and open it again. If it still doesn’t start, restart this Mac." && w14.button == nil && w14.attention && w14.remove,
          "macOS 14 has no switch for it (\(w14))")
    let restart = w.line?.range(of: "restart this Mac"), toggle = w.line?.range(of: "off and on again")
    check(restart != nil && toggle != nil && toggle!.upperBound < restart!.lowerBound, "the switch first, a restart only after it")
    check(X.extensionRow(.notFed(.notFound), macOS: 27) == .button("Open System Settings…", warning: true, pane: .loginItems)
          && X.extensionRow(.notFed(.notFound), macOS: 14) == .words("Didn’t start"), "its row in Permissions: not Allowed, the button to its switch")
    check(X.extensionExplanation(.notFed(.notFound), macOS: 27) == "It’s allowed but didn’t start. Click ⓘ beside Camera Extensions, then turn Sill Camera off and on again.", "the row says what to do there")
    check(X.extensionExplanation(.notFed(.notFound), macOS: 14) == X.RowCopy.extensionExplanation && X.extensionExplanation(.ready, macOS: 27) == X.RowCopy.extensionExplanation
          && X.extensionExplanation(.disabledInSettings, macOS: 27) == X.RowCopy.extensionExplanation, "in every other state, what it is for")
    check(X.menuNotice(.notFed(.notFound))?.title == "Sill Camera Didn’t Start" && X.menuNotice(.notFed(.notFound))?.subtitle == "Settings › Streaming says how to start it.", "the menu's line")
    for s in [CameraExtensionState.off(installed: true), .starting, .updating, .disabledInSettings, .awaitingApproval, .ready, .notFed(.stale), .notFed(.noAnswer), .notFed(.old), .failed("x")] {
        check(X.menuNotice(s) == nil, "\(s): nothing in the menu")
    }
}

// MARK: - What shows, whatever the request

do {
    let requests: [X.Request] = [.none, .activating(.install), .activating(.start), .activating(.update), .needsApproval, .activated, .rebootNeeded,
                                 .failed(.systemExtension(8)), .failed(.systemExtension(3)), .removing, .removed, .removeFailed(.systemExtension(13))]
    let sinks: [X.Sink] = [.stopped, .looking, .notFound, .stale, .oldExtension, .connecting, .feeding, .unseen, .refused(nil), .refused("notSill"), .refused("busy"),
                           .noAnswer, .cameraDenied]
    for f in [facts(), facts(apps: false), facts(inside: false), facts(real: false)] {
        for r in requests { for sink in sinks { for disabled in [false, true] { for on in [false, true] {
            var m = X.Model(facts: f)
            m.switchOn = on; m.request = r; m.disabledInSettings = disabled
            let shown = X.shown(m, sink: sink, use: nil)
            let used = X.shown(m, sink: sink, use: X.Use(app: "Zoom", device: "iPhone"))
            if !on {
                let offStates: Bool
                switch shown { case .off, .removing, .removed, .removeFailed: offStates = true; default: offStates = false }
                check(offStates, "off shows nothing working: \(shown) (\(r), \(sink))")
            } else if sink == .feeding {
                check(shown == .ready && used == .inUse(app: "Zoom", device: "iPhone"), "Sill's feed reaches Sill Camera: it works, whatever was asked (\(r), \(shown))")
            } else if sink == .unseen {
                check(shown == .ready && used == .noPicture(app: "Zoom", device: "iPhone"), "fed, and the app sees none of it: said, whatever was asked (\(r), \(used))")
            } else {
                check(shown != .ready, "no feed, never ready (\(r), \(sink))")
                if case .inUse = shown { check(false, "no feed, never in use (\(r), \(sink))") }
                if sink == .cameraDenied { check(shown == .cameraDenied, "camera access denied wins over the request (\(r))") }
                else if disabled { check(shown == .disabledInSettings, "turned off in System Settings wins over the request (\(r), \(sink))") }
                else if let refusal = X.refusal(f) { check(shown == refusal, "a refused Sill shows why, whatever the request (\(r))") }
                else if [X.Request.none, .activating(.start), .activated].contains(r) {
                    // Installed and asked to start: a feed that went wrong is said, never "Starting…" in silence.
                    let wrong: Bool
                    switch sink {
                    case .refused, .noAnswer, .stale: wrong = true
                    case .notFound, .oldExtension: wrong = r == .activated
                    default: wrong = false
                    }
                    if wrong { if case .notFed = shown {} else { check(false, "a feed gone wrong said as \(shown) (\(r), \(sink))") } }
                    else { check(shown == .starting, "nothing wrong yet: starting (\(r), \(sink), \(shown))") }
                }
                check(X.words(shown, macOS: 27).line?.isEmpty == false, "on: always a line (\(shown))")
            }
        } } } }
    }
}

// MARK: - The words

// The first look (2026-12-21): Sill reads CoreMediaIO's list only once a fresh program lists Sill Camera, because a
// program never lists a camera extension that registered after its first read; and a list that lacks it while a fresh
// program has it is said as stale, at any request.
do {
    check(S.firstLook(listed: true, elapsed: 0) == .look && S.firstLook(listed: true, elapsed: 500) == .look, "listed to a fresh program: look now")
    for (elapsed, wait) in [(0.0, 1.0), (14.9, 1.0), (15.0, 10.0), (119.9, 10.0), (120.0, 60.0), (86_400.0, 60.0)] {
        check(S.firstLook(listed: false, elapsed: elapsed) == .wait(wait), "not listed after \(elapsed) s: never look, ask again in \(wait) s (\(S.firstLook(listed: false, elapsed: elapsed)))")
    }
    check(S.firstLook(listed: nil, elapsed: 0) == .wait(1) && S.firstLook(listed: nil, elapsed: 2.5) == .wait(0.5), "cannot ask: wait out the fallback")
    check(S.firstLook(listed: nil, elapsed: 2.95) == .wait(0.1), "the fallback's last wait is not zero")
    check(S.firstLook(listed: nil, elapsed: 3) == .look && S.firstLook(listed: nil, elapsed: 60) == .look, "cannot ask: look after the fallback")
    check(S.listWait > S.deviceWait && S.listFallback < S.deviceWait, "the quick asks outlast the wait that says \"hasn't shown up\"")
    let uid = "E839B629-E61D-49BE-A432-1A5D122456D0"
    func profile(_ ids: [String]) -> Data {
        let cameras = ids.map { "{\"_name\":\"x\",\"spcamera_model-id\":\"m\",\"spcamera_unique-id\":\"\($0)\"}" }.joined(separator: ",")
        return Data("{\"SPCameraDataType\":[\(cameras)]}".utf8)
    }
    check(S.listed(profile: profile(["0x2111000046d082d", uid]), uid: uid) == true, "listed among the Mac's cameras")
    check(S.listed(profile: profile(["0x2111000046d082d"]), uid: uid) == false && S.listed(profile: profile([]), uid: uid) == false, "other cameras, or none: not listed")
    check(S.listed(profile: profile([uid.lowercased()]), uid: uid) == false, "the unique ID exactly")
    check(S.listed(profile: Data("{\"SPCameraDataType\":[{\"_name\":\"\(uid)\"}]}".utf8), uid: uid) == false, "by its unique ID, not its name")
    check(S.listed(profile: Data(), uid: uid) == nil && S.listed(profile: Data("{}".utf8), uid: uid) == nil
          && S.listed(profile: Data("{\"SPCameraDataType\":3}".utf8), uid: uid) == nil && S.listed(profile: Data("[]".utf8), uid: uid) == nil,
          "anything else is no answer")
    check((0...17).filter { S.asksWhetherStale(looks: $0) } == [1, 2, 4, 8, 16], "a missing Sill Camera: a fresh program asked at the 1st, 2nd, 4th, 8th, 16th look")
    for activated in [false, true] { check(X.failure(.stale, activated: activated) == .stale, "a stale list is said, activated or not") }
    var m = X.Model(facts: facts())
    m.switchOn = true
    for r in [X.Request.none, .activating(.start), .activated] {
        m.request = r
        check(X.shown(m, sink: .stale, use: nil) == .notFed(.stale), "a stale list shows its own words (\(r))")
    }
}

do {
    let whys: [X.Why] = [.notSill, .changed, .elsewhere, .unchecked, .busy, .unknown, .noAnswer, .notFound, .old, .stale]
    let all: [CameraExtensionState] = [.off(installed: false), .off(installed: true), .installing, .starting, .updating, .awaitingApproval,
                                       .needsApplications, .disabledInSettings, .forbidden, .unsupportedBuild, .needsRestart, .cameraDenied]
        + whys.map { CameraExtensionState.notFed($0) }
        + [.ready, .inUse(app: "FaceTime", device: "iPad"), .inUse(app: nil, device: "iPhone"), .failed("x"),
           .removing, .removed(afterRestart: false), .removed(afterRestart: true), .removeFailed("x")]
    let attention: Set<String> = ["awaitingApproval", "needsApplications", "disabledInSettings", "forbidden", "unsupportedBuild", "needsRestart",
                                  "cameraDenied", "notFed", "failed", "removeFailed"]
    let removable: Set<String> = ["off(installed: true)", "disabledInSettings", "cameraDenied", "notFed", "ready", "inUse", "removeFailed"]
    for s in all {
        let w = X.words(s, macOS: 27)
        let name = "\(s)".components(separatedBy: "(").first ?? "\(s)"
        let full = "\(s)" == "off(installed: true)" ? "off(installed: true)" : name
        check(w.attention == attention.contains(name), "\(s): attention \(w.attention)")
        check(w.remove == removable.contains(full), "\(s): Remove Sill Camera… \(w.remove)")
        if let line = w.line { check(line.hasSuffix(".") || line.hasSuffix("…"), "\(s): a sentence (\(line))") }
    }
    let exact: [(CameraExtensionState, String)] = [
        (.installing, "Installing Sill Camera…"), (.starting, "Starting Sill Camera…"), (.updating, "Updating Sill Camera to this version of Sill…"),
        (.needsApplications, "Move Sill to the Applications folder, open it from there, and turn this on again."),
        (.forbidden, "This Mac’s administrator doesn’t allow camera extensions from other developers."),
        (.unsupportedBuild, "This build of Sill can’t install Sill Camera."), (.needsRestart, "Restart this Mac to finish installing Sill Camera."),
        (.ready, "Ready. Apps on this Mac can choose “Sill Camera”."), (.inUse(app: "FaceTime", device: "iPad"), "In use by FaceTime, with iPad’s camera."),
        (.inUse(app: nil, device: "iPhone"), "In use by an app, with iPhone’s camera."), (.inUse(app: "", device: "iPhone"), "In use by an app, with iPhone’s camera."),
        (.removing, "Removing Sill Camera…"),
        (.notFed(.notSill), "Sill Camera didn’t take Sill’s pictures: it doesn’t recognize this copy of Sill. Download Sill again from getsill.app."),
        (.notFed(.changed), "Sill was replaced while it was open, so Sill Camera doesn’t recognize it. Quit Sill and open it again."),
        (.notFed(.elsewhere), "Sill Camera takes pictures only from Sill in the Applications folder. Move Sill there, open it from there, and turn this on again."),
        (.notFed(.unchecked), "Sill Camera couldn’t check that this is Sill, so it didn’t take its pictures. Turn this off and on to try again."),
        (.notFed(.busy), "Another Sill is feeding Sill Camera, perhaps another user’s on this Mac. Quit it, then turn this off and on."),
        (.notFed(.unknown), "Sill Camera is installed but didn’t take Sill’s pictures. Turn this off and on to try again."),
        (.notFed(.noAnswer), "Sill Camera isn’t answering. Quit Sill and open it again; if it still doesn’t answer, restart this Mac."),
        (.notFed(.notFound), "Sill Camera didn’t start. In System Settings › General › Login Items & Extensions, click ⓘ beside Camera Extensions, then turn Sill Camera off and on again. If it still doesn’t start, restart this Mac."),
        (.notFed(.old), "An older Sill Camera is still running. Restart this Mac to finish updating it."),
        (.notFed(.stale), "Sill Camera started after Sill did, so Sill can’t see it yet. Quit Sill and open it again."),
        (.removed(afterRestart: false), "Sill Camera was removed."), (.removed(afterRestart: true), "Sill Camera will be removed when this Mac restarts."),
    ]
    let notFedLines = whys.compactMap { X.words(.notFed($0), macOS: 27).line }
    check(Set(notFedLines).count == whys.count, "each reason its own line")
    for (s, line) in exact { check(X.words(s, macOS: 27).line == line, "\(s): “\(X.words(s, macOS: 27).line ?? "nil")”") }
    check(X.words(.cameraDenied, macOS: 27).button == .openSettings(.camera), "camera access: Privacy & Security › Camera")
    check(X.Copy.toggle == "Use iPhone and iPad cameras" && X.Copy.header == "Camera and Microphone (beta)" && X.Copy.remove == "Remove Sill Camera…"
          && X.Copy.openSettings == "Open System Settings…" && X.Copy.tryAgain == "Try Again", "the section's names")
    check(X.Copy.footnote.hasPrefix("Apps on this Mac, such as FaceTime and Zoom, can choose “Sill Camera”") && X.Copy.footnote.contains("administrator"), "the footnote")
    check(X.Copy.cardTitle(app: "FaceTime") == "Camera: FaceTime" && X.Copy.cardTitle(app: "") == "Camera: In Use" && X.Copy.cardTitle(app: nil) == "Camera: In Use",
          "the card's camera line")
    check(X.Copy.cardDetail(device: "iPad") == "iPad’s camera", "the card's second line")
}

// MARK: - Settings › Permissions: Sill Camera's row and Camera's (AGENT-RULES rule 16)

do {
    let allStates: [CameraExtensionState] = [.off(installed: false), .off(installed: true), .installing, .starting, .updating,
        .awaitingApproval, .needsApplications, .disabledInSettings, .forbidden, .unsupportedBuild, .needsRestart, .cameraDenied,
        .notFed(.notSill), .notFed(.changed), .notFed(.elsewhere), .notFed(.unchecked), .notFed(.busy), .notFed(.unknown), .notFed(.noAnswer),
        .notFed(.notFound), .notFed(.old), .notFed(.stale), .ready, .inUse(app: "FaceTime", device: "iPad"), .inUse(app: nil, device: "iPad"),
        .failed("x"), .removing, .removed(afterRestart: false), .removed(afterRestart: true), .removeFailed("x")]
    for s in [CameraExtensionState.ready, .inUse(app: "FaceTime", device: "iPad"), .inUse(app: nil, device: "iPad"), .cameraDenied]
        + [X.Why.notSill, .changed, .elsewhere, .unchecked, .busy, .unknown, .noAnswer, .old, .stale].map({ CameraExtensionState.notFed($0) }) {
        check(X.extensionRow(s, macOS: 27) == .allowed && X.extensionRow(s, macOS: 14) == .allowed,
              "\(s): Sill Camera runs, so the row says Allowed (whether it takes Sill's pictures is Streaming's line)")
    }
    check(X.extensionRow(.awaitingApproval, macOS: 27) == .button("Open System Settings…", warning: true, pane: .loginItems)
          && X.extensionRow(.awaitingApproval, macOS: 15) == .button("Open System Settings…", warning: true, pane: .loginItems),
          "awaiting approval on macOS 15 and later: the triangle and Login Items & Extensions")
    check(X.extensionRow(.awaitingApproval, macOS: 14) == .button("Open System Settings…", warning: true, pane: .privacySecurity),
          "awaiting approval on macOS 14: Privacy & Security")
    check(X.extensionRow(.disabledInSettings, macOS: 27) == .button("Open System Settings…", warning: true, pane: .loginItems)
          && X.extensionRow(.disabledInSettings, macOS: 14) == .button("Open System Settings…", warning: true, pane: .loginItems),
          "turned off in System Settings: its switch's pane")
    check(X.extensionRow(.off(installed: false), macOS: 27) == .words("Not installed") && X.extensionRow(.off(installed: true), macOS: 27) == .words("Installed"),
          "off: installed or not, plain words")
    for s in [CameraExtensionState.needsApplications, .unsupportedBuild, .failed("x"), .removed(afterRestart: false), .removed(afterRestart: true)] {
        check(X.extensionRow(s, macOS: 27) == .words("Not installed"), "\(s): not installed")
    }
    check(X.extensionRow(.installing, macOS: 27) == .words("Installing…") && X.extensionRow(.updating, macOS: 27) == .words("Installing…")
          && X.extensionRow(.starting, macOS: 27) == .words("Starting…") && X.extensionRow(.removing, macOS: 27) == .words("Removing…")
          && X.extensionRow(.needsRestart, macOS: 27) == .words("Restart this Mac to finish")
          && X.extensionRow(.forbidden, macOS: 27) == .words("Not allowed on this Mac")
          && X.extensionRow(.removeFailed("x"), macOS: 27) == .words("Installed"), "the waits and the rest: plain words, no button")
    for s in allStates {
        if case .button(_, _, let pane) = X.extensionRow(s, macOS: 27) {
            check(X.words(s, macOS: 27).button == .openSettings(pane), "\(s): the row's button goes where Streaming's line sends the person")
        }
    }
    check(X.cameraRow(.allowed) == .allowed, "Camera allowed")
    check(X.cameraRow(.denied) == .button("Open System Settings…", warning: true, pane: .camera), "Camera refused: the triangle and Privacy & Security › Camera")
    check(X.cameraRow(.notAsked) == .words("Not asked yet"), "Camera not asked yet: plain words, no button (Sill isn't listed until macOS asks)")
    check(X.words(.cameraDenied, macOS: 27).button == .openSettings(.camera), "Streaming's camera-denied line goes to the same pane as the row")
    let copy = [X.RowCopy.extensionTitle, X.RowCopy.extensionExplanation, X.RowCopy.cameraTitle, X.RowCopy.cameraExplanation, X.RowCopy.openSettings]
    check(copy.allSatisfy { !$0.contains("'") && !$0.contains("...") }, "the rows' words: typographic apostrophes, the ellipsis character")
    check(X.RowCopy.extensionTitle == "Sill Camera" && X.RowCopy.extensionExplanation.contains("Use iPhone and iPad cameras")
          && X.RowCopy.extensionExplanation.contains(X.Copy.toggle), "Sill Camera's row names the switch as Streaming says it")
    check(X.RowCopy.cameraExplanation.contains("never uses this Mac’s own camera"), "Camera's row says Sill never uses this Mac's own camera")
}

// MARK: - The dry run's script

do {
    let s = X.dryRunScript("3 complete; 1 approval; 2 replace:1650>1700")
    check(s?.map(\.at) == [1, 2, 3] && s?.map(\.event) == [.needsApproval, .replacing(from: "1650", to: "1700"), .completed], "read and sorted: \(String(describing: s))")
    check(X.dryRunScript("0 fail:8")?.first?.event == .failed(.systemExtension(8)), "fail:8")
    check(X.dryRunScript("1 removefail:13")?.first?.event == .removeFailed(.systemExtension(13)), "removefail:13")
    check(X.dryRunScript("1 disabled;2 enabled;3 removed;4 reboot;5 removedreboot")?.map(\.event)
          == [.enabledInSettings(false), .enabledInSettings(true), .removeCompleted(afterRestart: false), .completesAfterReboot, .removeCompleted(afterRestart: true)],
          "the other answers")
    check(X.dryRunScript("1 keep:1650; 2 fail:11")?.map(\.event) == [.keeping(build: "1650", enabled: true), .failed(.systemExtension(11))], "keep:1650")
    for bad in ["1 keep:", "1 keep:12345678901234567", "", "1", "x complete", "1 approve", "1 fail:0", "1 fail:100", "1 fail:x", "-1 complete", "601 complete", "1 replace:>2", "1 replace:1>",
                "1 replace:12345678901234567>1", "1 complete extra"] {
        check(X.dryRunScript(bad) == nil, "refused: “\(bad)”")
    }
    check(X.dryRunScript(Array(repeating: "1 complete", count: 16).joined(separator: ";"))?.count == 16, "sixteen steps")
    check(X.dryRunScript(Array(repeating: "1 complete", count: 17).joined(separator: ";")) == nil, "seventeen refused")
    check(X.dryRunScript("2 approval; 2 complete")?.map(\.event) == [.needsApproval, .completed], "one time: written order")
}

// MARK: - How a picture goes into the app's frame (2026-12-22, CameraFitPolicy)

do {
    typealias F = CameraFitPolicy
    let wide = (width: 1920, height: 1080), small = (width: 1280, height: 720)
    // Upright, from any device in any pose: cropped to fill, or whole with the switch off.
    for (w, h) in [(1080, 1920), (720, 1280), (1440, 1920), (1079, 1080)] {
        for into in [wide, small] {
            check(F.fit(width: w, height: h, into: into, fillsUpright: true) == .fill, "\(w)×\(h) upright: fills \(into)")
            check(F.fit(width: w, height: h, into: into, fillsUpright: false) == .bars, "\(w)×\(h) with the switch off: whole")
        }
    }
    // Sideways, square, or an upright frame: never cropped, whatever the switch says.
    for (w, h) in [(1920, 1080), (1280, 720), (1920, 1440), (1080, 1080)] {
        for on in [true, false] { check(F.fit(width: w, height: h, into: wide, fillsUpright: on) == .bars, "\(w)×\(h): whole") }
    }
    check(F.fit(width: 1080, height: 1920, into: (1080, 1920), fillsUpright: true) == .bars, "a tall picture into a tall frame: whole")
    func words(_ w: Int, _ h: Int, _ on: Bool) -> String { F.words(width: w, height: h, into: wide, fillsUpright: on) }
    check(words(1080, 1920, true) == "1080×1920 cropped to fill 1920×1080", "the log's words, upright: \(words(1080, 1920, true))")
    check(words(1080, 1920, false) == "1080×1920 whole in 1920×1080, black around it", "with the switch off: \(words(1080, 1920, false))")
    check(words(1920, 1080, true) == "1920×1080" && words(1280, 720, true) == "1280×720 scaled to 1920×1080", "sideways: \(words(1920, 1080, true)), \(words(1280, 720, true))")
    check(words(1920, 1440, true) == "1920×1440 whole in 1920×1080, black around it", "another shape: \(words(1920, 1440, true))")
    check(X.Copy.cropToggle == "Crop an upright picture to fill the frame" && X.Copy.cropFootnote.contains("Continuity Camera"), "the switch")
}

// MARK: - The sink: what it writes, the app it names, its frames

do {
    check(S.state(.unavailable) == "{\"show\":\"unavailable\"}" && S.state(.waiting) == "{\"show\":\"waiting\"}", "nothing of anyone, and waiting")
    check(S.show(.device(name: "iPad", pause: nil)) == .device(name: "iPad", paused: false), "a live device")
    check(S.show(.device(name: "iPad", pause: "background")) == .device(name: "iPad", paused: true, why: "background"), "a pause, and why")
    check(CameraFeedPolicy.decode(S.state(.device(name: "iPad\n(x)", pause: "busy"))) == .device(name: "iPad (x)", paused: true, why: "busy"), "round trip, cleaned")
    check(S.lastPart("com.apple.FaceTime") == "FaceTime" && S.lastPart("Zoom") == "Zoom", "an identifier's last part")

    let named: [Int32: String] = [10: "FaceTime", 11: "zoom.us", 12: "Google Chrome", 13: "FaceTime"]
    let name = { (pid: Int32) in named[pid] }
    func app(_ id: String?, _ pid: Int32) -> CameraFeedPolicy.App { CameraFeedPolicy.App(id: id, pid: pid) }
    check(S.appNames([app("com.apple.FaceTime", 10)], name: name) == "FaceTime", "one app")
    check(S.appNames([app("com.apple.FaceTime", 10), app("us.zoom.xos", 11)], name: name) == "FaceTime and zoom.us", "two")
    check(S.appNames([app("a", 10), app("b", 11), app("c", 12)], name: name) == "FaceTime and 2 more", "three")
    check(S.appNames([app("a", 10), app("b", 13)], name: name) == "FaceTime", "the same app twice, once")
    check(S.appNames([app("com.example.Gone", 99)], name: name) == "Gone", "not running: its identifier's last part")
    check(S.appNames([app(nil, 99)], name: name) == nil && S.appNames([], name: name) == nil, "nobody to name")
    check(S.appNames([app("x", 50)], name: { _ in "Ann\u{202E}\u{0007}\nApp" }) == "Ann App", "cleaned of control and format characters")
    let long = S.appNames([app("x", 51)], name: { _ in String(repeating: "W", count: 60) })
    check(long?.count == CameraFeedPolicy.nameCap, "at most \(CameraFeedPolicy.nameCap) characters (\(long?.count ?? 0))")
    let two = S.appNames([app("x", 52), app("y", 53)], name: { $0 == 52 ? String(repeating: "A", count: 30) : "Zoom" })
    check(two == String(repeating: "A", count: 30) + " and Zoom", "two names that fit: whole (\(two ?? ""))")
    let twoLong = S.appNames([app("x", 52), app("y", 53)], name: { $0 == 52 ? String(repeating: "A", count: 30) : String(repeating: "B", count: 30) })
    check(twoLong == String(repeating: "A", count: 30) + " and " + String(repeating: "B", count: 5), "two long names capped at 40 (\(twoLong ?? ""))")
    let threeLong = S.appNames([app("x", 52), app("y", 53), app("z", 54)], name: { _ in nil }) // all three gone: their identifiers
    check(threeLong == "x and 2 more", "gone apps by identifier, then counted (\(threeLong ?? ""))")

    func demand(_ running: Bool, _ w: Int, _ h: Int, _ fps: Int, _ apps: [CameraFeedPolicy.App]) -> String {
        CameraFeedPolicy.encode(CameraFeedPolicy.Demand(running: running, width: w, height: h, fps: fps, apps: apps))
    }
    check(S.use(demand(true, 1280, 720, 30, [app("com.apple.FaceTime", 10)]), name: name) == S.Use(name: "FaceTime", width: 1280, height: 720, fps: 30),
          "the app, its size and rate")
    check(S.use(demand(true, 1920, 1080, 15, []), name: name) == S.Use(name: nil, width: 1920, height: 1080, fps: 15), "running, nobody named")
    check(S.use(demand(false, 1280, 720, 30, []), name: name) == nil, "not running: no use")
    check(S.use(nil, name: name) == nil && S.use("{", name: name) == nil && S.use(demand(true, 640, 480, 30, []), name: name) == nil,
          "nothing, not JSON, a size Sill Camera never offers: no use")

    // The answer (2026-11-29): taken only when Sill Camera names this Sill's pid; refused with its reason when it names
    // this pid as refused; an older Sill Camera (`v` under 3, or none) is never fed; anything else is no answer yet.
    func v2(feeder: Int32? = nil, refused: CameraFeedPolicy.Refused? = nil, v: Int? = 3, told: Bool? = nil) -> String {
        CameraFeedPolicy.encode(CameraFeedPolicy.Demand(running: false, width: 1280, height: 720, fps: 30, apps: [], feeder: feeder, refused: refused, v: v, told: told))
    }
    check(S.answer(v2(feeder: 500), me: 500) == .taken, "it names this Sill as its feeder: taken")
    check(S.answer(v2(feeder: 501), me: 500) == .nothing, "another Sill feeds it: not this one's answer")
    check(S.answer(v2(refused: .init(pid: 500, reason: "unchecked")), me: 500) == .refused("unchecked"), "it names this Sill as refused: refused, with why")
    check(S.answer(v2(refused: .init(pid: 9, reason: "notSill")), me: 500) == .nothing, "another client refused: nothing about this Sill")
    check(S.answer(v2(feeder: 500, refused: .init(pid: 500, reason: "busy")), me: 500) == .taken, "fed and once refused: fed wins")
    check(S.answer(v2(), me: 500) == .nothing && S.answer(nil, me: 500) == .nothing && S.answer("{", me: 500) == .nothing, "nothing yet, or no demand")
    check(S.answer(demand(false, 1280, 720, 30, []), me: 500) == .old && S.answer(v2(v: nil), me: 500) == .old,
          "a demand with no `v` (an older Sill Camera, 1799's): old, never fed")
    check(S.answer(v2(feeder: 500, v: 2), me: 500) == .old && S.answer(v2(v: 2), me: 500) == .old && S.answer(v2(v: 0), me: 500) == .old,
          "`v` 2 (its words from any program, none through the feed): old, even where it takes the feed")
    check(S.answer(v2(feeder: 500, v: 4), me: 500) == .taken, "a later Sill Camera: read as this one")
    // Fed for five seconds and none of Sill's words there: said, for this Sill's feed alone.
    check(S.unheard(v2(feeder: 500), me: 500, since: 10, at: 15) && !S.unheard(v2(feeder: 500), me: 500, since: 10, at: 14.9),
          "Sill's words have not come in the time an answer may take")
    check(!S.unheard(v2(feeder: 500, told: true), me: 500, since: 10, at: 99) && !S.unheard(v2(feeder: 501), me: 500, since: 10, at: 99)
          && !S.unheard(v2(), me: 500, since: 10, at: 99) && !S.unheard(nil, me: 500, since: 10, at: 99) && !S.unheard("{", me: 500, since: 10, at: 99),
          "they have; another Sill feeds it; nobody does; nothing read")
    // Taken, then lost (the review of 2026-12-21): macOS stopped the feed by itself, so Sill Camera names nobody, or another
    // Sill. A demand that could not be read is no such word.
    check(S.lost(v2(), me: 500) && S.lost(v2(feeder: 501), me: 500) && S.lost(v2(refused: .init(pid: 500, reason: "changed")), me: 500),
          "no feeder, another, or this one refused: lost")
    check(!S.lost(v2(feeder: 500), me: 500) && !S.lost(v2(feeder: 500, refused: .init(pid: 9, reason: "busy"), told: true), me: 500), "still this Sill: not lost")
    check(!S.lost(nil, me: 500) && !S.lost("", me: 500) && !S.lost("{", me: 500), "nothing read: not lost")
    check((1...8).map { S.feedsAgain(times: $0) } == [1, 2, 4, 8, 16, 32, 60, 60] && S.feedsAgain(times: 0) == 1 && S.feedsAgain(times: .max) == 60 && S.keptFeed == 60,
          "fed again a second later, then ever later, a minute at most")
    // CameraSink does so (its CoreMediaIO cannot run here): judged before anything else is read from the demand, the feed
    // ended on both sides, Settings and the devices told, and Sill Camera looked for again.
    let sink = (try? String(contentsOfFile: "Sources/SillMenuBar/CameraSink.swift", encoding: .utf8)) ?? ""
    check(sink.components(separatedBy: "        lastDemand = text\n        if status == .feeding, CameraSinkPolicy.lost(text, me: Self.me) {\n            lostFeed()\n            return\n        }\n").count == 2,
          "the sink: a feed that is lost is seen at the next word")
    check(sink.contains("        stopFeeding()\n        lookingSince = Self.now\n        setStatus(.looking)\n        scheduleRelook(after: wait)\n"), "…and asked for again")
    // The older Sill Camera's own demand, as it wrote it: no feeder, no refusal, no `v`.
    check(S.answer("{\"apps\":[],\"fps\":30,\"height\":720,\"running\":false,\"width\":1280}", me: 500) == .old, "1799's demand: old")
    // A later reason, unknown here, still reads (the reason is a string on the wire).
    check(S.answer(v2(refused: .init(pid: 500, reason: "later")), me: 500) == .refused("later"), "a later reason still read")
    for r in CameraFeedPolicy.Refusal.allCases {
        check(!S.refusalWords(r.rawValue).isEmpty && S.refusalWords(r.rawValue) != S.refusalWords(nil), "\(r): its words (\(S.refusalWords(r.rawValue)))")
    }
    check(Set(CameraFeedPolicy.Refusal.allCases.map { S.refusalWords($0.rawValue) }).count == CameraFeedPolicy.Refusal.allCases.count, "each reason its own words")
    check(S.refusalWords(nil) == "it gave no reason" && S.refusalWords("lat\ner\"x") == "it said \"later\"x\"", "no reason; an unknown one, cleaned (\(S.refusalWords("lat\ner\"x")))")
    check(S.answerWait == 5 && S.deviceWait == 10, "the waits: an answer within 5 s, the device within 10 s")

    // 2026-12-22: an app holds the camera's control for a moment, and macOS refuses every other write (-50): the pass goes again.
    var tries = 1
    while let wait = S.passAgain(after: -50, tries: tries) { check(wait == 0.05, "50 ms apart"); tries += 1; if tries > 99 { break } }
    check(tries == 12, "twelve tries in all, 0.55 s: longer than any hold seen (\(tries))")
    check(S.passAgain(after: 0, tries: 1) == nil && S.passAgain(after: -67050, tries: 1) == nil && S.passAgain(after: -50, tries: 12) == nil, "it went, or failed otherwise: once")
    check(Double(S.passTries) * 0.05 < S.callWait, "well inside the call's own bound")
    // Not checked for want of a pass: asked again a few times; any other refusal stands.
    check((0..<5).allSatisfy { S.asksAgain(refusedFor: "unchecked", tries: $0) == 5 } && S.asksAgain(refusedFor: "unchecked", tries: 5) == nil, "unchecked: five times, 5 s apart")
    for reason in ["notSill", "changed", "elsewhere", "busy", "later", nil] as [String?] {
        check(S.asksAgain(refusedFor: reason, tries: 0) == nil, "\(reason ?? "no reason"): not asked again")
    }
    // Why the app sees none of the pictures, in the log's words.
    check(S.whyWords(nil) == nil, "no reason said: none")
    check(S.whyWords("size") == "they aren't of the size the app takes" && S.whyWords("format") == "they aren't in the format apps take"
          && S.whyWords("notLive") == "Sill's word that this camera is live hasn't reached it", "Sill Camera's reasons")
    check(S.whyWords("status -12743") == "macOS made no picture of them for apps (-12743)", "a status (\(S.whyWords("status -12743") ?? "nil"))")
    check(S.whyWords("later") == "it says \"later\"" && S.whyWords("status x") == "it says \"status x\"", "a later reason, as it came")
    check(S.unseenAfter == 3, "three seconds of words before Settings says so")

    var q = S.Slots()
    check(q.arrive(count: 0, capacity: 2, at: 0) == .enqueue && q.pendingSince == nil, "room: in")
    check(q.arrive(count: 1, capacity: 2, at: 0.03) == .enqueue, "room for a second")
    check(q.arrive(count: 2, capacity: 2, at: 0.06) == .hold && q.pendingSince == 0.06, "full: waits")
    check(q.arrive(count: 2, capacity: 2, at: 0.09) == .replace && q.pendingSince == 0.09, "full again: the newest waits in its place")
    check(!q.freed(count: 2, capacity: 2, at: 0.1) && q.pendingSince == 0.09, "still full: it waits on")
    check(q.freed(count: 1, capacity: 2, at: 0.12) && q.pendingSince == nil, "room: it goes")
    check(!q.freed(count: 0, capacity: 2, at: 0.13), "nothing waiting: nothing goes")
    _ = q.arrive(count: 2, capacity: 2, at: 1)
    check(!q.freed(count: 1, capacity: 2, at: 2.0) && q.pendingSince == nil, "a second old by then: dropped")
    _ = q.arrive(count: 2, capacity: 2, at: 3)
    check(q.arrive(count: 1, capacity: 2, at: 3.01) == .enqueue && q.pendingSince == nil, "room before it went: the newer goes, the older is dropped")
    _ = q.arrive(count: 2, capacity: 2, at: 4)
    q.clear()
    check(q.pendingSince == nil && !q.freed(count: 0, capacity: 2, at: 4.01), "cleared")
    // A queue made for ten holds two all the same.
    var ten = S.Slots()
    check(ten.arrive(count: 1, capacity: 10, at: 0) == .enqueue && ten.arrive(count: 2, capacity: 10, at: 0.03) == .hold, "a queue for ten: the third waits")
    check(!ten.freed(count: 2, capacity: 10, at: 0.04) && ten.freed(count: 1, capacity: 10, at: 0.05), "…until one of the two is taken")
    check(ten.arrive(count: 0, capacity: 0, at: 1) == .enqueue && ten.arrive(count: 1, capacity: 1, at: 1.1) == .hold, "one for none or one: one")
    var fresh = S.Slots()
    check(fresh.arrive(count: 0, capacity: 0, at: 0) == .enqueue, "a queue that says no capacity yet: one goes in")
}

// MARK: - The sink: this account off the Mac's screen (2026-12-21, docs/camera-plan.md §22)

do {
    check(S.backSettle == 3 && S.suspendedPoll == 2 && S.leftCheck == 4, "3 s after a return, every 2 s while suspended, a check 4 s after a leaving")
    var screen = S.Screen()
    check(screen.here && screen.backAt == nil && screen.ask(at: 0) == .now, "on the screen until told otherwise: Sill asks at once")
    check(!screen.saw(here: true, at: 5) && screen.ask(at: 5) == .now, "told it is where it was: nothing changed, nothing to wait for")
    check(screen.saw(here: false, at: 10), "it left")
    check(!screen.here && screen.ask(at: 10) == .whenBack && screen.ask(at: 100_000) == .whenBack, "away: nothing is asked, however long")
    check(!screen.saw(here: false, at: 20), "told again: no change")
    check(screen.saw(here: true, at: 30) && screen.backAt == 30, "it is back")
    check(screen.ask(at: 30) == .wait(3) && screen.ask(at: 32) == .wait(1), "Sill waits out the return's three seconds: \(screen.ask(at: 30)), \(screen.ask(at: 32))")
    check(screen.ask(at: 33) == .now && screen.ask(at: 5_000) == .now, "then asks")
    check(!screen.saw(here: true, at: 31) && screen.backAt == 30, "the return's time is its first word")
    // Away again within the settle: no feed starts, and the next return counts afresh.
    check(screen.saw(here: false, at: 31) && screen.ask(at: 33) == .whenBack && screen.backAt == nil, "away again inside the settle")
    check(screen.saw(here: true, at: 40) && screen.ask(at: 41) == .wait(2), "the next return's own three seconds")
}

// MARK: - The sink: the bound on every call

do {
    typealias C = S.Call
    check(S.callWait == 5 && S.callWait == S.answerWait, "a call has five seconds")
    check(C.allCases.count == 6 && Set(C.allCases.map(\.rawValue)).count == 6, "each call has its own words")
    check(C.allCases.filter(\.waitsItsTurn) == [.stop], "only a stop waits behind a stuck call")
    var c = S.Calls()
    check(C.allCases.allSatisfy { c.takes($0) } && c.late(at: 100) == nil && c.dueIn(at: 100) == nil && c.ended(at: 100) == nil, "none runs: all taken, none late")
    // In time.
    c.began(.read, at: 10)
    check(c.running == .read && c.dueIn(at: 12) == 3 && c.late(at: 14.9) == nil && !c.stuck, "runs, not late yet: due in 3 s")
    check(c.ended(at: 14.95) == nil && c.running == nil, "came back in time: nothing to say")
    // The stop of 2026-12-21, as a call of Sill's own would have shown it.
    c.began(.stop, at: 20)
    let late = c.late(at: 25)
    check(late?.call == .stop && late?.seconds == 5, "five seconds: late, which and how long: \(String(describing: late))")
    check(c.stuck && c.late(at: 30) == nil && c.dueIn(at: 30) == nil, "said once")
    check(C.allCases.filter { c.takes($0) } == [.stop], "stuck: nothing is queued behind it but a stop")
    let back = c.ended(at: 47.5)
    check(back?.call == .stop && back?.seconds == 27.5, "it came back: which, after how long: \(String(describing: back))")
    check(!c.stuck && c.running == nil && C.allCases.allSatisfy { c.takes($0) }, "everything is taken again")
    // A call that waited behind another is timed from when it began.
    c.began(.look, at: 50)
    _ = c.ended(at: 54)
    c.began(.devices, at: 54)
    check(c.late(at: 58.9) == nil && c.dueIn(at: 58) == 1 && c.late(at: 59)?.call == .devices, "timed from its own beginning")
    // Overdue and not looked at yet: due now, never below zero.
    c = S.Calls()
    c.began(.check, at: 0)
    check(c.dueIn(at: 9) == 0, "overdue: due now")
}

// MARK: - The sink: the lines of both

do {
    check(S.leftLine == "Camera: this account is no longer on the Mac's screen; Sill stops feeding Sill Camera until it is back.", S.leftLine)
    check(S.backLine == "Camera: this account is back on the Mac's screen; Sill feeds Sill Camera again in 3 s.", S.backLine)
    check(S.suspendedLine == "Camera: macOS still counts this account as switched away; Sill feeds Sill Camera once it does not.", S.suspendedLine)
    check(S.lateLine(.read, seconds: 5.6, onScreen: true) == "Camera: CoreMediaIO has not come back from reading what Sill Camera asks for in 5 s; Sill asks it nothing more until it does. If Sill Camera stays silent, quit Sill and open it again.",
          S.lateLine(.read, seconds: 5.6, onScreen: true))
    check(S.lateLine(.check, seconds: 5, onScreen: false) == "Camera: CoreMediaIO has not come back from a check that it still answers in 5 s; Sill asks it nothing more until it does. Sill may stop answering devices once this account is back on the Mac's screen: quit Sill and open it again.",
          S.lateLine(.check, seconds: 5, onScreen: false))
    check(S.cameBackLine(.stop, seconds: 27.9) == "Camera: CoreMediaIO came back from stopping Sill's feed after 27 s.", S.cameBackLine(.stop, seconds: 27.9))
    for l in [S.leftLine, S.backLine, S.suspendedLine] + S.Call.allCases.flatMap({ [S.lateLine($0, seconds: 5, onScreen: true), S.lateLine($0, seconds: 5, onScreen: false), S.cameBackLine($0, seconds: 9)] }) {
        check(l.hasPrefix("Camera: ") && l.hasSuffix(".") && !l.contains("\n") && !l.contains("’"), "a log line like the others: \(l)")
    }
}

// MARK: - Random lives: the sink through user switches and stuck calls

do {
    // A model of CameraSink's rule: a feed may start only when `ask` says now, so none starts or runs while the account is
    // away; a call goes in only when `takes` says so, one runs at a time, and each stuck one is said once and ends once.
    var rng = Rand(state: 0x5C_4EE2)
    var lives = 0, switches = 0, starts = 0, stuckOnes = 0, refusedCalls = 0
    outer: for life in 0..<20_000 {
        var screen = S.Screen(), calls = S.Calls(), now = 0.0, here = true, back = -100.0, feeding = false
        var running: (call: S.Call, since: Double)?, said = false, stops = 0
        for _ in 0..<rng.int(5...60) {
            now += Double(rng.int(1...40)) / 10
            switch rng.int(0...5) {
            case 0:
                let to = rng.chance(0.5)
                if screen.saw(here: to, at: now) != (to != here) { check(false, "life \(life): a change of the screen misread"); break outer }
                if to != here { switches += 1; if to { back = now } else { feeding = false } }
                here = to
            case 1:
                switch screen.ask(at: now) {
                case .now:
                    if !here || now - back < S.backSettle { check(false, "life \(life): asked \(here ? "inside the settle" : "while away")"); break outer }
                    feeding = true; starts += 1
                case .wait(let s):
                    if !here || s <= 0 || abs(now + s - (back + S.backSettle)) > 0.0001 { check(false, "life \(life): waits \(s) at \(now), back at \(back)"); break outer }
                case .whenBack:
                    if here { check(false, "life \(life): waits for a return while here"); break outer }
                }
            case 2:
                let call = S.Call.allCases[rng.int(0...S.Call.allCases.count - 1)]
                let takes = calls.takes(call)
                if takes != (!said || call == .stop) { check(false, "life \(life): \(call) \(takes ? "taken" : "refused") with \(said ? "a" : "no") stuck call"); break outer }
                if !takes { refusedCalls += 1 } else if running != nil { stops += call == .stop ? 1 : 0 } else { calls.began(call, at: now); running = (call, now) }
            case 3:
                let r = calls.ended(at: now)
                if (r != nil) != said || r.map({ $0.call != running!.call || abs($0.seconds - (now - running!.since)) > 0.0001 }) == true {
                    check(false, "life \(life): an end misread: \(String(describing: r))"); break outer
                }
                running = nil; said = false
            default:
                let l = calls.late(at: now)
                let due = running.map { !said && now - $0.since >= S.callWait } ?? false
                if (l != nil) != due { check(false, "life \(life): \(String(describing: l)) at \(now) for \(String(describing: running))"); break outer }
                if l != nil { said = true; stuckOnes += 1 }
            }
            if feeding, !here { check(false, "life \(life): fed while away"); break outer }
            if calls.stuck != said || calls.running != running?.call { check(false, "life \(life): the calls' state"); break outer }
        }
        lives += 1
    }
    check(lives == 20_000 && switches > 50_000 && starts > 20_000 && stuckOnes > 5_000 && refusedCalls > 5_000,
          "every life ran (\(lives)), reaching every part: \(switches) switches, \(starts) starts, \(stuckOnes) stuck, \(refusedCalls) refused")
    print("screen and call lives: \(switches) switches of the screen, \(starts) starts, \(stuckOnes) stuck calls, \(refusedCalls) refused behind one")
}

// MARK: - Random lives: the request

do {
    var rng = Rand(state: 0xCA4E_2A00)
    var lives = 0, asked = 0, removed = 0, feeding = 0, keptOnes = 0, cured = 0
    outer: for life in 0..<20_000 {
        let f = facts(real: rng.chance(0.7), apps: rng.chance(0.85), inside: rng.chance(0.9), entitled: rng.chance(0.9),
                      installed: rng.chance(0.3) ? (rng.chance(0.5) ? "1700" : "1650") : nil)
        var m = X.Model(facts: f)
        var lastRemembered: String?? = .none
        var cures = 0
        for _ in 0..<rng.int(1...30) {
            let before = m
            var event: X.Event
            switch rng.int(0...15) {
            case 13: event = .keeping(build: "1650", enabled: rng.chance(0.8))
            case 14: event = .notStarting
            case 15: event = .failed(.systemExtension(11))
            case 0, 1: event = .switchChanged(rng.chance(0.6))
            case 2: event = .tryAgain
            case 3: event = .remove
            case 4: event = .replacing(from: "1650", to: "1700")
            case 5: event = .needsApproval
            case 6: event = .completed
            case 7: event = .completesAfterReboot
            case 8: event = .failed(.systemExtension(rng.int(1...13)))
            case 9: event = .removeCompleted(afterRestart: rng.chance(0.5))
            case 10: event = .removeFailed(.systemExtension(rng.chance(0.5) ? 4 : rng.int(1...13)))
            default: event = .enabledInSettings(rng.chance(0.5))
            }
            // macOS's answer to a request Sill had it cancel, more often than chance would bring it.
            if before.keeping != nil, rng.chance(0.6) { event = .failed(.systemExtension(11)) }
            let effects = X.handle(event, &m)
            if asks(effects) {
                asked += 1
                let allowed: Bool
                switch event {
                case .switchChanged(true): allowed = !before.switchOn
                case .tryAgain: allowed = before.switchOn
                case .notStarting: allowed = before.switchOn && before.request == .activated && before.kept && !before.disabledInSettings && cures == 0; cures += 1; cured += 1
                default: allowed = false
                }
                if !allowed || X.refusal(f) != nil || !m.switchOn { check(false, "life \(life): asked on \(event) (before \(before), refusal \(String(describing: X.refusal(f))))"); break outer }
            }
            if removes(effects) {
                removed += 1
                if event != .remove || m.switchOn { check(false, "life \(life): a removal on \(event)"); break outer }
            }
            if let r = remembered(effects) {
                lastRemembered = r
                let ok: Bool
                switch event {
                case .completed: ok = r == (before.keeping?.build ?? f.build)
                case .completesAfterReboot: ok = r == f.build
                case .failed(.systemExtension(11)): ok = before.keeping != nil && r == before.keeping!.build; keptOnes += 1
                case .removeCompleted: ok = r == nil
                case .removeFailed(let failure): ok = failure == .systemExtension(4) && r == nil
                default: ok = false
                }
                if !ok { check(false, "life \(life): remembered \(String(describing: r)) on \(event)"); break outer }
            }
            if effects.contains(.lookAgain), !(event == .enabledInSettings(true) && m.request == .activated && m.switchOn) { check(false, "life \(life): looked again on \(event) (\(before))"); break outer }
            if effects.contains(.active) != (event == .completed || (event == .failed(.systemExtension(11)) && before.keeping != nil)) { check(false, "life \(life): active on \(event)"); break outer }
            if case .switchChanged(false) = event, asks(effects) || removes(effects) { check(false, "life \(life): off asked macOS for something"); break outer }
            for sink in [X.Sink.looking, .feeding, .refused(nil), .noAnswer] {
                let shown = X.shown(m, sink: sink, use: nil)
                if m.switchOn, sink == .feeding {
                    feeding += 1
                    if shown != .ready { check(false, "life \(life): fed but \(shown)"); break outer }
                }
                if !m.switchOn {
                    switch shown { case .off, .removing, .removed, .removeFailed: break
                    default: check(false, "life \(life): off but \(shown)"); break outer }
                }
            }
        }
        if case .some(let r) = lastRemembered, m.facts.installedBuild != r { check(false, "life \(life): installed \(String(describing: m.facts.installedBuild)), remembered \(String(describing: r))"); break }
        lives += 1
    }
    check(lives == 20_000 && asked > 5_000 && removed > 5_000 && feeding > 20_000 && keptOnes > 500 && cured > 20, "every life ran (\(lives)), reaching every part: \(asked) asks, \(removed) removals, \(feeding) fed")
    print("request lives: \(asked) asks, \(removed) removals, \(feeding) fed states judged, \(keptOnes) kept, \(cured) kept ones replaced after all")
}

// MARK: - Random lives: the sink's frames

do {
    var rng = Rand(state: 0x51_4B00)
    var lives = 0, inQueue = 0, dropped = 0, late = 0
    outer: for life in 0..<20_000 {
        var slots = S.Slots()
        var queue: [Double] = []           // Sill Camera's queue: each frame's arrival time
        var pending: Double?               // the frame waiting, by its arrival time
        var lastIn = -Double.infinity      // the newest frame that went in
        var now = 0.0
        let capacity = 2
        for _ in 0..<rng.int(5...80) {
            // Mostly a frame's time, sometimes a stall of up to a second and a half (Sill Camera's side busy, or no
            // app reading it), so a frame can wait past its second.
            now += Double(rng.chance(0.1) ? rng.int(400...1500) : rng.int(1...400)) / 1000
            let step = rng.int(0...99)
            if step < 50 {
                // A decoded frame arrives.
                switch slots.arrive(count: queue.count, capacity: capacity, at: now) {
                case .enqueue:
                    if queue.count >= capacity { check(false, "life \(life): in past the queue's two"); break outer }
                    if pending != nil { dropped += 1 }
                    pending = nil
                    queue.append(now); lastIn = now; inQueue += 1
                case .hold:
                    if pending != nil || queue.count < capacity { check(false, "life \(life): held with room or another waiting"); break outer }
                    pending = now
                case .replace:
                    if pending == nil || queue.count < capacity { check(false, "life \(life): replaced nothing"); break outer }
                    dropped += 1; pending = now
                }
            } else if step < 80, !queue.isEmpty {
                // Sill Camera takes one.
                queue.removeFirst()
                let goes = slots.freed(count: queue.count, capacity: capacity, at: now)
                if goes {
                    guard let p = pending else { check(false, "life \(life): something went in from an empty wait"); break outer }
                    if now - p >= CameraFeedPolicy.frameLifetime { check(false, "life \(life): a frame \(now - p) s old went in"); break outer }
                    if p < lastIn { check(false, "life \(life): an older frame went in after a newer one"); break outer }
                    queue.append(p); lastIn = p; pending = nil; inQueue += 1
                } else if let p = pending, slots.pendingSince == nil {
                    if now - p < CameraFeedPolicy.frameLifetime { check(false, "life \(life): a fresh frame dropped from the wait"); break outer }
                    late += 1; pending = nil
                }
            }
            if slots.pendingSince != pending { check(false, "life \(life): the wait is \(String(describing: slots.pendingSince)), the model's \(String(describing: pending))"); break outer }
            if queue.count > capacity { check(false, "life \(life): \(queue.count) in the queue"); break outer }
        }
        lives += 1
    }
    check(lives == 20_000 && inQueue > 100_000 && dropped > 10_000 && late > 100, "every life ran (\(lives)), reaching every part: \(inQueue) in, \(dropped) dropped for a newer, \(late) too old by then")
    print("sink lives: \(inQueue) frames in, \(dropped) dropped for a newer one, \(late) too old by the time there was room")
}

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
