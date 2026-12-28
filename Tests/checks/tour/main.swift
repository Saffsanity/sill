import Foundation
import CoreGraphics
// H2 of docs/first-run-walkthrough-plan.md: TourPolicy (iOSClient/TourPolicy.swift) on its own. The
// basics' steps and targets per layout, What's New owed apart from them, what is owed, the rule of the
// automatic tour at every boundary, memory and the tour's version (0.7: "The tour, sleeker, for 0.7"),
// runs, a rotation mid-run, the crease, the card's width and place (pinned at the Duo's four sizes and
// the iPhone SE's two, against an oracle written from the plan's words, and properties over a grid of
// screens and card heights; a phone held upright with PhonePortraitLayout's own rects), and every
// string, with what it depends on (TourFeatures) and the budget of rows and words. Compiled with the
// files as they are:
//   swiftc -O iOSClient/TourPolicy.swift iOSClient/PhonePortraitLayout.swift iOSClient/DuoPosture.swift Tests/checks/tour/main.swift -o .build/checks/tour/check
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}

let L = TourLayout.landscape, P = TourLayout.portrait, F = TourLayout.phone
/// The basics upright, and sideways (every one but the laptop half's).
let all: [TourTopic] = [.touch, .bar, .settings, .laptop]
let sidewaysSteps: [TourTopic] = [.touch, .bar, .settings]

// MARK: - Steps and targets

check(TourTopic.allCases == [.touch, .bar, .settings, .laptop, .whatsNew], "the tour's order, What's New last")
check(TourTopic.touch < .bar && TourTopic.bar < .settings && TourTopic.settings < .laptop && TourTopic.laptop < .whatsNew
      && !(TourTopic.whatsNew < .touch) && !(TourTopic.laptop < .settings), "Comparable follows the order")
check(TourTopic.whatsNew.rawValue == "whatsNew" && TourTopic(rawValue: "sharing") == nil, "What's New's saved name; 0.6's clipboard and sound card gone")
check(TourPolicy.steps(L, voiceOver: false) == sidewaysSteps, "landscape: three cards")
check(TourPolicy.steps(P, voiceOver: false) == all, "portrait: four cards")
check(TourPolicy.steps(L, voiceOver: true) == [.bar, .settings], "landscape under VoiceOver: no touch")
check(TourPolicy.steps(P, voiceOver: true) == [.bar, .settings, .laptop], "portrait under VoiceOver: no touch, laptop kept")
check([L, P, F].allSatisfy { layout in [false, true].allSatisfy { !TourPolicy.steps(layout, voiceOver: $0).contains(.whatsNew) } },
      "What's New is no basic, in any layout")
check(TourPolicy.only(P) == [.laptop] && TourPolicy.only(L) == [] && TourPolicy.only(F) == [.laptop], "only(): the laptop half is upright's alone")
check([L, P, F].allSatisfy { TourPolicy.targets(.touch, $0) == [.stream] }, "touch lights the picture")
check([L, P, F].allSatisfy { TourPolicy.targets(.bar, $0) == [.strip, .menus, .desktop] }, "every bar card: the windows, Menus and Desktop")
check([L, P, F].allSatisfy { TourPolicy.targets(.settings, $0) == [.settings] && TourPolicy.targets(.whatsNew, $0) == [.settings] },
      "Settings and What's New light the Settings button")
check([L, P, F].allSatisfy { TourPolicy.targets(.laptop, $0) == [.keys, .trackpad] }, "laptop: the keys, then the trackpad")
check(TourTarget.allCases == [.stream, .apps, .strip, .menus, .desktop, .settings, .keys, .trackpad], "eight targets: Desktop in, Aa and Keyboard out")
check(TourPolicy.steps(F, voiceOver: false) == all && TourPolicy.steps(F, voiceOver: true) == [.bar, .settings, .laptop],
      "a phone upright: four cards, three under VoiceOver")
check(F.upright && P.upright && !L.upright, "upright")
check(TourTopic.allCases.allSatisfy { t in t == .bar || [L, P, F].allSatisfy { !TourPolicy.targets(t, $0).contains(.menus) && !TourPolicy.targets(t, $0).contains(.desktop) } },
      "only the bar card lights Menus and Desktop")
// A phone with Larger Picture (docs/larger-picture-plan.md): no thumbnails, so the bar card lights
// Apps, Menus and Desktop in row 1; every other step, and every other layout, as before.
check(TourPolicy.targets(.bar, F, thumbnails: false) == [.apps, .menus, .desktop], "Larger Picture: the bar card lights Apps, Menus and Desktop")
check(TourPolicy.targets(.bar, F, thumbnails: true) == TourPolicy.targets(.bar, F), "the thumbnails shown is the default")
check([TourTopic.touch, .settings, .laptop, .whatsNew].allSatisfy { TourPolicy.targets($0, F, thumbnails: false) == TourPolicy.targets($0, F) },
      "Larger Picture: the other steps light what they did")
check([L, P].allSatisfy { layout in TourTopic.allCases.allSatisfy { TourPolicy.targets($0, layout, thumbnails: false) == TourPolicy.targets($0, layout) } },
      "no thumbnails changes nothing sideways or in the halves")

// MARK: - Memory and what is owed

/// A fresh install's memory as its first stream screen stores it: nothing of the basics, What's New passed
/// (its basics name what it needs).
let fresh = TourMemory(seen: [.whatsNew])
/// Nothing passed at all, What's New included.
let nothing = TourMemory()
let sideways = TourMemory(seen: Set(sidewaysSteps + [.whatsNew]))
let everything = TourMemory(seen: Set(TourTopic.allCases))
let skipped = TourMemory(seen: [.whatsNew], skipped: true)
/// A device that saw this version's basics and not What's New: an upgrader from 0.6, as stored after the upgrade.
let upgrader = TourMemory(seen: Set(all))
/// What tour version 2 (0.6) left: its five cards' names ("sharing" a name this build does not know), its
/// sideways four, or Skip. What version 1 (0.5, 0.5.1) left: no version stored.
let v2Done = TourMemory(names: ["touch", "bar", "sharing", "settings", "laptop"], skipped: false)
let v2Sideways = TourMemory(names: ["touch", "bar", "sharing", "settings"], skipped: false)
let v2Skipped = TourMemory(names: ["touch"], skipped: true)
let v1Done = TourMemory(seen: [.touch, .bar, .settings, .laptop])
let v1Skipped = TourMemory(seen: [.touch], skipped: true)
check(v2Done.seen == Set(all) && v2Sideways.seen == Set(sidewaysSteps), "0.6's names read: sharing ignored")
check(sideways.seen == [.touch, .bar, .settings, .whatsNew], "a tour taken sideways: its three steps, What's New passed")
check(TourPolicy.owed(L, voiceOver: false, fresh) == sidewaysSteps, "fresh, landscape: the basics alone")
check(TourPolicy.owed(P, voiceOver: false, fresh) == all, "fresh, portrait")
check(TourPolicy.owed(L, voiceOver: false, nothing) == sidewaysSteps + [.whatsNew] && TourPolicy.owed(P, voiceOver: false, nothing) == all + [.whatsNew],
      "nothing passed: the basics, then What's New")
check(TourPolicy.owed(P, voiceOver: false, sideways) == [.laptop], "a tour taken sideways leaves laptop owed")
check(TourPolicy.owed(L, voiceOver: false, sideways) == [], "nothing new sideways after it")
check(TourPolicy.owed(P, voiceOver: false, everything) == [] && TourPolicy.owed(L, voiceOver: false, everything) == [], "all seen")
check(TourPolicy.owed(P, voiceOver: false, skipped) == [] && TourPolicy.owed(L, voiceOver: true, skipped) == [], "skipped, What's New passed: nothing, ever")
check([L, P, F].allSatisfy { TourPolicy.owed($0, voiceOver: false, upgrader) == [.whatsNew] && TourPolicy.owed($0, voiceOver: true, upgrader) == [.whatsNew] },
      "an upgrader: What's New alone, in every layout, under VoiceOver too")
check(TourPolicy.owed(P, voiceOver: false, TourMemory(seen: [.touch], skipped: true)) == [.whatsNew]
      && TourPolicy.owed(L, voiceOver: true, TourMemory(skipped: true)) == [.whatsNew],
      "the basics skipped: What's New still owed, once")
check(TourPolicy.owed(P, voiceOver: false, TourMemory(seen: Set(sidewaysSteps))) == [.laptop, .whatsNew], "the sideways basics seen: laptop, then What's New")
check(TourPolicy.owed(L, voiceOver: false, TourMemory(seen: [.touch, .whatsNew])) == [.bar, .settings], "a session that ended after touch")
check(TourPolicy.owed(P, voiceOver: true, fresh) == [.bar, .settings, .laptop], "VoiceOver: touch not owed here")
check(TourPolicy.owed(L, voiceOver: false, TourMemory(seen: [.bar, .settings, .whatsNew])) == [.touch], "touch stays owed after a VoiceOver tour")
check(TourMemory(names: ["touch", "settings", "gestures", "sharing", ""], skipped: false) == TourMemory(seen: [.touch, .settings]), "unknown names ignored")
check(TourMemory(names: ["whatsNew", "laptop"], skipped: false) == TourMemory(seen: [.whatsNew, .laptop]), "whatsNew is a name this build knows")
check(TourMemory(seen: [.laptop, .whatsNew, .touch, .settings]).names == ["touch", "settings", "laptop", "whatsNew"], "saved in the tour's order")
check(TourMemory(names: [], skipped: true).skipped && TourMemory(names: [], skipped: true).seen.isEmpty, "skipped read back")
check(TourPolicy.passed(.bar, fresh) == TourMemory(seen: [.bar, .whatsNew]), "Next saves the step it leaves")
check(TourPolicy.passed(.bar, TourMemory(seen: [.bar])) == TourMemory(seen: [.bar]), "passing again changes nothing")
check(TourPolicy.passed(.whatsNew, upgrader) == everything, "Done on What's New saves it")
// Two windows of Sill on an iPad, each with the memory it read as it opened (TourStore.save): what one saved stays.
check(TourMemory(seen: [.bar]).joining(TourMemory(seen: [.settings])) == TourMemory(seen: [.bar, .settings]), "two windows: the steps passed in both are kept")
check(TourMemory(seen: [.bar]).joining(TourMemory(skipped: true)) == TourMemory(seen: [.bar], skipped: true), "two windows: a Skip in the other stays")
check(TourMemory(seen: [.bar], skipped: true).joining(TourMemory()) == TourMemory(seen: [.bar], skipped: true), "two windows: a Skip here is saved")
check(TourPolicy.passed(.laptop, sideways) == everything, "the upright card completes it")
check(TourPolicy.skipped(sideways) == TourMemory(seen: sideways.seen, skipped: true), "Skip keeps what was seen")
check(!TourPolicy.skipped(fresh).seen.contains(.touch) && TourPolicy.skipped(fresh).skipped, "Skip saves no step")
// Skip in the automatic tour turns the basics off, and passes What's New when its run held it; in Take the
// Tour it only closes the run.
let automaticRun = TourRun(steps: sidewaysSteps, at: .touch, replay: false)
let replayRun = TourRun(steps: sidewaysSteps, at: .touch, replay: true)
check(TourPolicy.skip(automaticRun, fresh) == TourMemory(seen: [.whatsNew], skipped: true), "Skip in the automatic tour: off for good")
check(TourPolicy.skip(automaticRun, sideways) == TourMemory(seen: sideways.seen, skipped: true), "…keeping what was seen")
check(TourPolicy.skip(TourRun(steps: sidewaysSteps + [.whatsNew], at: .bar, passed: [.touch], replay: false), TourMemory(seen: [.touch]))
      == TourMemory(seen: [.touch, .whatsNew], skipped: true), "Skip in a run with What's New: the basics off, What's New passed (no card alone next time)")
check(TourPolicy.skip(automaticRun, nothing) == TourMemory(skipped: true) && TourPolicy.owed(L, voiceOver: false, TourPolicy.skip(automaticRun, nothing)) == [.whatsNew],
      "Skip in a run without What's New leaves it owed")
check(TourPolicy.skip(replayRun, sideways) == sideways, "Skip in Take the Tour: nothing saved, the tour not turned off")
check(TourPolicy.owed(P, voiceOver: false, TourPolicy.skip(replayRun, sideways)) == [.laptop], "after Take the Tour's Skip the upright card is still owed")
check(TourPolicy.skip(TourRun(steps: all, at: .bar, passed: [.touch], replay: true), fresh) == fresh, "a replay upright, the same")
check(TourPolicy.skip(TourPolicy.whatsNewRun, upgrader) == upgrader, "What's New from Settings: nothing saved by a Skip")

// MARK: - The rule

func moment(now: Double, picture: Double? = 10, layoutAt: Double = 5, decided: Bool = false, activity: Double? = nil,
            down: Int = 0, busy: Bool = false, offered: Bool = false, voiceOver: Bool = false, enabled: Bool = true) -> TourMoment {
    TourMoment(now: now, pictureAt: picture, layoutAt: layoutAt, decided: decided, lastActivityAt: activity,
               touchesDown: down, busy: busy, offered: offered, voiceOver: voiceOver, enabled: enabled)
}
func decide(_ m: TourMoment, _ layout: TourLayout = L, _ memory: TourMemory = fresh) -> TourDecision {
    TourPolicy.automatic(m, layout, memory)
}
check(TourPolicy.beat == 1.0, "the beat is a second")
check(decide(moment(now: 20, enabled: false)) == .pass(.nothingOwed), "Debug without -SillTourState: never")
check(decide(moment(now: 20, offered: true)) == .pass(.nothingOwed), "one decision per session and layout")
check(decide(moment(now: 20, picture: nil)) == .wait(until: nil), "no picture yet: wait for it")
check(decide(moment(now: 10)) == .wait(until: 11), "at the picture: wait a beat")
check(decide(moment(now: 10.99)) == .wait(until: 11), "0.99 s into the beat: still waiting")
check(decide(moment(now: 11.0)) == .show(sidewaysSteps), "1.0 s: the tour")
check(decide(moment(now: 11.0), P) == .show(all), "portrait: all four")
check(decide(moment(now: 30)) == .show(sidewaysSteps), "a late look at a quiet session still shows it")
check(decide(moment(now: 11, activity: 9.99)) == .show(sidewaysSteps), "a touch before the picture does not count")
check(decide(moment(now: 11, activity: 10)) == .pass(.used), "a touch at the picture counts")
check(decide(moment(now: 10.5, activity: 10.4)) == .pass(.used), "used during the beat: not this session, at once")
check(decide(moment(now: 11, down: 1)) == .pass(.busy), "a touch still down")
check(decide(moment(now: 10.5, down: 1)) == .wait(until: 11), "a touch down is judged at the decision, not before")
check(decide(moment(now: 11, busy: true)) == .pass(.busy), "something open")
check(decide(moment(now: 11), L, sideways) == .pass(.nothingOwed), "seen: nothing owed")
check(decide(moment(now: 11), L, skipped) == .pass(.nothingOwed), "skipped: nothing owed")
check(decide(moment(now: 11), L, skipped) == decide(moment(now: 11, enabled: false), L, fresh), "skipped as good as off")
check(decide(moment(now: 11), P, sideways) == .show([.laptop]), "a later session upright: the laptop card")
check(decide(moment(now: 11, voiceOver: true)) == .show([.bar, .settings]), "VoiceOver: without touch")
check(decide(moment(now: 11, voiceOver: true), L, TourMemory(seen: [.bar, .settings, .whatsNew])) == .pass(.nothingOwed), "VoiceOver: touch never owed there")
// What's New: at the picture, a beat later, untouched, as the basics; owed until passed; never at a turn.
check(decide(moment(now: 11), L, upgrader) == .show([.whatsNew]) && decide(moment(now: 11), P, upgrader) == .show([.whatsNew])
      && decide(moment(now: 11), F, upgrader) == .show([.whatsNew]), "an upgrader: What's New alone, a beat after the picture")
check(decide(moment(now: 10.5), L, upgrader) == .wait(until: 11), "…and not before the beat")
check(decide(moment(now: 11, activity: 10.2), L, upgrader) == .pass(.used), "…nor once something was touched: it waits for the next session")
check(decide(moment(now: 11, voiceOver: true), L, upgrader) == .show([.whatsNew]), "…under VoiceOver too")
check(decide(moment(now: 11), P, TourMemory(seen: Set(sidewaysSteps))) == .show([.laptop, .whatsNew]), "the laptop card, then What's New")
check(decide(moment(now: 11), L, nothing) == .show(sidewaysSteps + [.whatsNew]), "nothing passed: the basics, What's New last")
check(decide(moment(now: 40, layoutAt: 39, decided: true), P, upgrader) == .pass(.nothingOwed), "a turn never offers What's New")
check(decide(moment(now: 40, layoutAt: 39, decided: true), P, TourMemory(seen: Set(sidewaysSteps))) == .show([.laptop]),
      "a turn upright with What's New owed: the laptop card alone")
check(decide(moment(now: 11), L, TourMemory(seen: [.touch], skipped: true)) == .show([.whatsNew]), "the basics skipped: What's New all the same, once")
// A rotation during the beat starts it again, with every step owed in the new layout.
check(decide(moment(now: 11, layoutAt: 10.6), P) == .wait(until: 11.6), "turned in the beat: a beat from the turn")
check(decide(moment(now: 11.6, layoutAt: 10.6), P) == .show(all), "then all four")
check(decide(moment(now: 11.6, layoutAt: 10.6, activity: 10.3), P) == .show(all), "a touch before the turn does not count")
check(decide(moment(now: 11.6, layoutAt: 10.6, activity: 10.6), P) == .pass(.used), "a touch at the turn does")
// After the picture's decision a turn offers only what its layout has alone, from the turn.
check(decide(moment(now: 40, layoutAt: 39, decided: true), P) == .show([.laptop]), "a turn upright: laptop alone")
check(decide(moment(now: 39.5, layoutAt: 39, decided: true), P) == .wait(until: 40), "a beat from the turn")
check(decide(moment(now: 40, layoutAt: 39, decided: true, activity: 38.9), P) == .show([.laptop]), "work before the turn does not count")
check(decide(moment(now: 40, layoutAt: 39, decided: true, activity: 39.2), P) == .pass(.used), "a touch after the turn does")
check(decide(moment(now: 40, layoutAt: 39, decided: true), L) == .pass(.nothingOwed), "a turn sideways offers nothing new")
check(decide(moment(now: 40, layoutAt: 39, decided: true), P, sideways) == .show([.laptop]), "the upright card after a tour sideways")
check(decide(moment(now: 40, layoutAt: 39, decided: true), P, everything) == .pass(.nothingOwed), "laptop seen: nothing")
check(decide(moment(now: 40, layoutAt: 39, decided: true, down: 2), P) == .pass(.busy), "a turn with fingers down")
check(decide(moment(now: 40, layoutAt: 39, decided: true, busy: true), P) == .pass(.busy), "a turn with the keyboard up")
check(decide(moment(now: 40, layoutAt: 39, decided: true, offered: true), P) == .pass(.nothingOwed), "each layout once")
check(decide(moment(now: 40, layoutAt: 39, decided: true, voiceOver: true), P) == .show([.laptop]), "the keys card under VoiceOver")
// A session that went on with an earlier one's decision (the automatic reconnect's): nothing at its
// picture in a layout that one decided in; in another, only what that layout has alone, a beat
// after this session's picture, not after its screen came (layoutAt 5, the picture at 10).
check(decide(moment(now: 11, decided: true, offered: true), L) == .pass(.nothingOwed), "a reconnect sideways after a decision there: nothing")
check(decide(moment(now: 10.5, decided: true), P) == .wait(until: 11), "a reconnect upright: a beat from its picture")
check(decide(moment(now: 11, decided: true), P) == .show([.laptop]), "then the laptop card alone")
check(decide(moment(now: 11, decided: true, activity: 7), P) == .show([.laptop]), "a touch before its picture does not count")
check(decide(moment(now: 11, decided: true, activity: 10.2), P) == .pass(.used), "a touch after it does")
check(decide(moment(now: 11, decided: true), L) == .pass(.nothingOwed), "a reconnect sideways: nothing new")
check(decide(moment(now: 11, decided: true), L, upgrader) == .pass(.nothingOwed), "a reconnect: What's New waits for a session the person starts")
// A phone held upright follows the same rule as the halves.
check(decide(moment(now: 11), F) == .show(all), "a phone upright: all four")
check(decide(moment(now: 40, layoutAt: 39, decided: true), F) == .show([.laptop]), "a turn upright on a phone: laptop alone")
check(decide(moment(now: 40, layoutAt: 39, decided: true), F, sideways) == .show([.laptop]), "the upright card on a phone after a tour sideways")
check(decide(moment(now: 11), F, everything) == .pass(.nothingOwed), "a phone: all seen")

// MARK: - The tour's version (0.7: the basics kept, What's New once)

/// TourStore's reading of what is saved, as a pair to compare.
func upgrade(_ m: TourMemory, _ v: Int?) -> (memory: TourMemory, write: Bool) { TourPolicy.upgraded(m, savedVersion: v) }
/// Read anew and this version to be written with it.
func became(_ r: (memory: TourMemory, write: Bool), _ m: TourMemory) -> Bool { r.memory == m && r.write }
/// Kept as it was, nothing written.
func kept(_ r: (memory: TourMemory, write: Bool), _ m: TourMemory) -> Bool { r.memory == m && !r.write }
check(TourPolicy.version == 3, "the tour's version is 3")
check(TourPolicy.basicsSince == 2, "0.6's basics still hold")
check(became(upgrade(nothing, nil), fresh), "a fresh install: the basics owed, What's New passed, the version written")
check(became(upgrade(v1Done, nil), nothing), "0.5.x's Done (no version stored): the basics once more, then What's New")
check(became(upgrade(v1Skipped, nil), nothing) && became(upgrade(TourMemory(skipped: true), nil), nothing), "0.5.x's Skip: the same")
check(became(upgrade(everything, nil), nothing), "this version's everything with no version stored: read as 0.5's")
for v in [1, 0, -3, Int.min] {
    check(became(upgrade(v1Done, v), nothing) && became(upgrade(skipped, v), nothing) && became(upgrade(nothing, v), fresh),
          "an explicit version \(v): as no version")
}
check(became(upgrade(v2Done, 2), upgrader), "0.6's Done: the basics kept, What's New owed, the version written")
check(became(upgrade(v2Sideways, 2), TourMemory(seen: Set(sidewaysSteps))), "0.6's tour taken sideways: kept, laptop and What's New owed")
check(became(upgrade(v2Skipped, 2), TourMemory(seen: [.touch], skipped: true)), "0.6's Skip: kept skipped, What's New owed")
check(became(upgrade(nothing, 2), nothing), "0.6's nothing passed: the basics and What's New")
check(became(upgrade(everything, 2), upgrader), "a version-2 memory that names What's New: What's New owed again")
check(kept(upgrade(everything, 3), everything), "this version's Done: kept, nothing written")
check(kept(upgrade(skipped, 3), skipped) && kept(upgrade(upgrader, 3), upgrader) && kept(upgrade(fresh, 3), fresh) && kept(upgrade(nothing, 3), nothing),
      "this version's, part seen: kept")
for v in [4, 5, Int.max] {
    check(kept(upgrade(everything, v), everything) && kept(upgrade(skipped, v), skipped) && kept(upgrade(upgrader, v), upgrader)
          && kept(upgrade(fresh, v), fresh), "a later version \(v) (a downgrade back to this build): kept, the version never lowered")
}
// Idempotent: SwiftUI makes a TourStore at every StreamScreen init, and each reads what the first wrote.
for (m, v) in [(v1Done, nil), (skipped, 1), (nothing, nil), (everything, 0), (v2Done, 2), (v2Skipped, 2), (v2Sideways, 2)] as [(TourMemory, Int?)] {
    let first = upgrade(m, v)
    check(first.write && kept(upgrade(first.memory, TourPolicy.version), first.memory), "upgraded once, then read back at version 3: as it was, nothing written")
}
// After the upgrade: a fresh install the basics; 0.5's the basics, then What's New; 0.6's What's New alone (its
// laptop card first upright where it never saw it); 0.6's Skip What's New alone.
check(decide(moment(now: 11), L, upgrade(nothing, nil).memory) == .show(sidewaysSteps) && decide(moment(now: 11), P, upgrade(nothing, nil).memory) == .show(all),
      "a fresh install: the basics")
check(decide(moment(now: 11), L, upgrade(v1Done, nil).memory) == .show(sidewaysSteps + [.whatsNew])
      && decide(moment(now: 11), F, upgrade(v1Done, nil).memory) == .show(all + [.whatsNew]), "0.5's: the basics, then What's New")
for layout in [L, P, F] {
    check(decide(moment(now: 11), layout, upgrade(v2Done, 2).memory) == .show([.whatsNew]), "0.6's Done, \(layout): What's New alone")
    check(decide(moment(now: 11), layout, upgrade(v2Skipped, 2).memory) == .show([.whatsNew]), "0.6's Skip, \(layout): What's New alone")
    check(decide(moment(now: 11, voiceOver: true), layout, upgrade(v2Done, 2).memory) == .show([.whatsNew]), "…under VoiceOver too")
}
check(decide(moment(now: 11), L, upgrade(v2Sideways, 2).memory) == .show([.whatsNew]) && decide(moment(now: 11), P, upgrade(v2Sideways, 2).memory) == .show([.laptop, .whatsNew]),
      "0.6's sideways tour: What's New, upright the laptop card first")
check(decide(moment(now: 11), P, upgrade(everything, 3).memory) == .pass(.nothingOwed) && decide(moment(now: 11), L, upgrade(skipped, 3).memory) == .pass(.nothingOwed),
      "a version-3 Done or Skip: nothing owed")
check(decide(moment(now: 11), L, TourPolicy.passed(.whatsNew, upgrade(v2Done, 2).memory)) == .pass(.nothingOwed), "What's New passed: never again")

// MARK: - Sessions

let decidedHere = TourSession(decided: true, offered: [L], running: false)
check(TourPolicy.nextSession(after: decidedHere, reconnected: true) == decidedHere, "the reconnect goes on with the last decision")
check(TourPolicy.nextSession(after: TourSession(decided: true, offered: [L, P], running: false), reconnected: true)
      == TourSession(decided: true, offered: [L, P], running: false), "…in every layout it had")
check(TourPolicy.nextSession(after: decidedHere, reconnected: false) == TourSession(), "a session the person starts decides afresh")
check(TourPolicy.nextSession(after: TourSession(decided: true, offered: [L], running: true), reconnected: true) == TourSession(),
      "a run cut short comes back at the reconnect's picture")
check(TourPolicy.nextSession(after: TourSession(decided: false, offered: [], running: false), reconnected: true) == TourSession(),
      "a session lost before its decision: the next one decides")
check(TourPolicy.nextSession(after: TourSession(), reconnected: false) == TourSession() && TourSession() == TourSession(decided: false, offered: [], running: false),
      "a first session")
// Two reconnects in a row, the middle one lost before its picture: the first decision still holds.
let middle = TourPolicy.nextSession(after: decidedHere, reconnected: true)
check(TourPolicy.nextSession(after: middle, reconnected: true) == decidedHere, "a decision survives a reconnect that never showed a picture")

// MARK: - Runs

let replayL = TourPolicy.replay(L, voiceOver: false)!
check(replayL == TourRun(steps: sidewaysSteps, at: .touch, replay: true), "Take the Tour sideways: the basics")
check(TourPolicy.replay(P, voiceOver: false, from: .settings) == TourRun(steps: all, at: .settings, replay: true), "-SillTour settings upright")
check(TourPolicy.replay(L, voiceOver: false, from: .laptop)?.at == .touch, "a step the layout lacks starts at the first")
check(TourPolicy.replay(L, voiceOver: true, from: .touch)?.at == .bar, "under VoiceOver touch is not there")
check(TourPolicy.replay(P, voiceOver: true)?.steps == [.bar, .settings, .laptop], "Take the Tour under VoiceOver")
check([L, P, F].allSatisfy { !(TourPolicy.replay($0, voiceOver: false)!.steps.contains(.whatsNew)) }, "Take the Tour never shows What's New")
let whatsNewRun = TourPolicy.whatsNewRun
check(whatsNewRun == TourRun(steps: [.whatsNew], at: .whatsNew, replay: true) && whatsNewRun.isLast && whatsNewRun.firstOfRun && whatsNewRun.count == 1,
      "Settings › What's New: its one card")
check([L, P, F].allSatisfy { layout in [false, true].allSatisfy { TourPolicy.replay(layout, voiceOver: $0, from: .whatsNew) == whatsNewRun } },
      "-SillTour whatsNew: What's New's run in every layout")
check(TourPolicy.next(whatsNewRun) == nil, "Done ends What's New")
check(TourPolicy.run(owed: []) == nil, "nothing owed: no run")
check(TourPolicy.run(owed: [.settings]) == TourRun(steps: [.settings], at: .settings, replay: false), "one card owed")
check(TourPolicy.run(owed: [.whatsNew]) == TourRun(steps: [.whatsNew], at: .whatsNew, replay: false), "an upgrader's run: What's New alone")
let r2 = TourPolicy.next(replayL)!
check(r2.at == .bar && r2.passed == [.touch] && r2.index == 1 && r2.count == 3, "Next: the second card")
let r3 = TourPolicy.next(r2)!
check(r3.at == .settings && r3.isLast && r3.passed == [.touch, .bar], "the last card")
check(TourPolicy.next(r3) == nil, "Done ends it")
check(!replayL.isLast && replayL.firstOfRun && !r2.firstOfRun, "first and last")
let withNew = TourPolicy.run(owed: sidewaysSteps + [.whatsNew])!
check(TourPolicy.next(TourPolicy.next(TourPolicy.next(withNew)!)!)!.at == .whatsNew && TourPolicy.next(TourPolicy.next(TourPolicy.next(withNew)!)!)!.isLast,
      "a run with What's New: it comes last")
// A session that ends mid-tour: steps passed stay passed; the next session starts at the first owed.
var memory = fresh
var walk = TourPolicy.run(owed: TourPolicy.owed(L, voiceOver: false, memory))!
memory = TourPolicy.passed(walk.at, memory); walk = TourPolicy.next(walk)!
check(walk.at == .bar && memory.seen == [.touch, .whatsNew], "one passed, the Mac quits at the second")
check(TourPolicy.run(owed: TourPolicy.owed(L, voiceOver: false, memory)) == TourRun(steps: [.bar, .settings], at: .bar, replay: false),
      "the next session: the bar, then settings")
check(TourPolicy.run(owed: TourPolicy.owed(P, voiceOver: false, memory))?.steps == [.bar, .settings, .laptop], "or upright: then laptop")
memory = TourPolicy.passed(walk.at, memory); walk = TourPolicy.next(walk)!
check(walk.at == .settings && memory.seen == [.touch, .bar, .whatsNew], "two passed, the Mac quits at the third")
check(TourPolicy.run(owed: TourPolicy.owed(L, voiceOver: false, memory)) == TourRun(steps: [.settings], at: .settings, replay: false), "the next session: settings alone")

// A rotation mid-run: every step both ways, with and without VoiceOver, replay and automatic.
func run(_ steps: [TourTopic], at: TourTopic, passed: Set<TourTopic> = [], replay: Bool = false) -> TourRun {
    TourRun(steps: steps, at: at, passed: passed, replay: replay)
}
let autoL = run(sidewaysSteps, at: .touch)
check(TourPolicy.carry(autoL, to: P, voiceOver: false, memory: fresh) == run(all, at: .touch), "touch, landscape → portrait: 1 of 4")
check(TourPolicy.carry(run(sidewaysSteps, at: .bar, passed: [.touch]), to: P, voiceOver: false, memory: TourMemory(seen: [.touch, .whatsNew]))
      == run(all, at: .bar, passed: [.touch]), "bar → portrait: 2 of 4, the count goes on")
check(TourPolicy.carry(run(sidewaysSteps, at: .settings, passed: [.touch, .bar]), to: P, voiceOver: false, memory: TourMemory(seen: [.touch, .bar, .whatsNew]))
      == run(all, at: .settings, passed: [.touch, .bar]), "settings → portrait: 3 of 4, laptop after it")
check(TourPolicy.carry(run(all, at: .touch), to: L, voiceOver: false, memory: fresh) == run(sidewaysSteps, at: .touch), "touch, portrait → landscape")
check(TourPolicy.carry(run(all, at: .bar, passed: [.touch]), to: L, voiceOver: false, memory: TourMemory(seen: [.touch, .whatsNew]))
      == run(sidewaysSteps, at: .bar, passed: [.touch]), "bar, portrait → landscape")
check(TourPolicy.carry(run(all, at: .settings, passed: [.touch, .bar]), to: L, voiceOver: false, memory: TourMemory(seen: [.touch, .bar, .whatsNew]))
      == run(sidewaysSteps, at: .settings, passed: [.touch, .bar]), "settings, portrait → landscape: now the last")
check(TourPolicy.carry(run(all, at: .laptop, passed: [.touch, .bar, .settings]), to: L, voiceOver: false, memory: sideways) == nil,
      "laptop turned sideways: nothing left, the tour ends")
check(TourPolicy.carry(run([.laptop], at: .laptop), to: L, voiceOver: false, memory: fresh) == nil,
      "the turn's laptop card turned back: ends, nothing owed there counts after it")
check(TourPolicy.carry(run(all, at: .laptop, replay: true), to: L, voiceOver: false, memory: fresh) == nil,
      "-SillTour laptop turned sideways: nothing after laptop, it ends (not back to touch)")
check(TourPolicy.carry(run([.settings, .laptop], at: .settings), to: L, voiceOver: false, memory: TourMemory(seen: [.touch, .bar, .whatsNew]))
      == run([.settings], at: .settings), "an owed run sideways keeps only what is owed there")
check(TourPolicy.carry(run(sidewaysSteps, at: .bar, passed: [.touch], replay: true), to: P, voiceOver: false, memory: everything)
      == run(all, at: .bar, passed: [.touch], replay: true), "Take the Tour: every step of the new layout, whatever was seen")
check(TourPolicy.carry(run(sidewaysSteps, at: .touch), to: L, voiceOver: true, memory: fresh) == run([.bar, .settings], at: .bar),
      "VoiceOver on during touch: on to the next step, bar")
check(TourPolicy.carry(run([.bar, .settings, .laptop], at: .laptop, passed: [.bar, .settings]), to: L, voiceOver: true,
                       memory: TourMemory(seen: [.bar, .settings, .whatsNew])) == nil,
      "VoiceOver, laptop turned sideways: ends")
check(TourPolicy.carry(run([.bar, .settings], at: .bar, replay: true), to: P, voiceOver: true, memory: fresh) == run([.bar, .settings, .laptop], at: .bar, replay: true),
      "VoiceOver replay turned upright")
// What's New keeps its place: last in the run that holds it, alone in Settings' and an upgrader's.
check(TourPolicy.carry(run(sidewaysSteps + [.whatsNew], at: .bar, passed: [.touch]), to: P, voiceOver: false, memory: TourMemory(seen: [.touch]))
      == run(all + [.whatsNew], at: .bar, passed: [.touch]), "a run with What's New turned upright: the laptop card before it")
check(TourPolicy.carry(run([.laptop, .whatsNew], at: .laptop), to: L, voiceOver: false, memory: TourMemory(seen: Set(sidewaysSteps)))
      == run([.whatsNew], at: .whatsNew), "the laptop card turned sideways: on to What's New")
check(TourPolicy.carry(run(all + [.whatsNew], at: .whatsNew, passed: Set(all)), to: L, voiceOver: false, memory: TourMemory(seen: Set(all)))
      == run(sidewaysSteps + [.whatsNew], at: .whatsNew, passed: Set(all)), "What's New on screen turned sideways: it stays")
for layout in [L, P, F] {
    for voiceOver in [false, true] {
        check(TourPolicy.carry(whatsNewRun, to: layout, voiceOver: voiceOver, memory: everything) == whatsNewRun, "Settings' What's New turned: alone still")
        check(TourPolicy.carry(run([.whatsNew], at: .whatsNew), to: layout, voiceOver: voiceOver, memory: upgrader) == run([.whatsNew], at: .whatsNew),
              "an upgrader's What's New turned: alone still")
        check(TourPolicy.carry(TourPolicy.replay(layout, voiceOver: voiceOver)!, to: layout == L ? P : L, voiceOver: voiceOver, memory: nothing)?.steps.contains(.whatsNew) == false,
              "Take the Tour never gains What's New on a turn")
    }
}
for (layout, other) in [(L, P), (P, L), (L, F), (F, L)] {
    for voiceOver in [false, true] {
        for step in TourPolicy.steps(layout, voiceOver: voiceOver) {
            let before = TourPolicy.replay(layout, voiceOver: voiceOver, from: step)!
            let after = TourPolicy.carry(before, to: other, voiceOver: voiceOver, memory: fresh)
            if TourPolicy.steps(other, voiceOver: voiceOver).contains(step) {
                check(after?.at == step && after?.steps == TourPolicy.steps(other, voiceOver: voiceOver), "\(step) keeps its card turning \(layout.rawValue) → \(other.rawValue)")
            } else {
                check(after == nil, "\(step) turning \(layout.rawValue) → \(other.rawValue) ends")
            }
            let same = TourPolicy.carry(before, to: layout, voiceOver: voiceOver, memory: fresh)
            check(same == before, "a resize that keeps the layout changes nothing (\(step))")
        }
    }
}

// MARK: - The crease, the width, the cutout

func topHalf(_ size: CGSize) -> Bool {       // ConnectLayout.topHalf (AddMacCard.swift), copied
    size.height > size.width && size.width >= 600 && size.width < 740 && size.height < 1100
}
let creaseSizes: [CGSize] = [CGSize(width: 710, height: 1000), CGSize(width: 1000, height: 710), CGSize(width: 500, height: 710),
                             CGSize(width: 710, height: 500), CGSize(width: 744, height: 1133), CGSize(width: 600, height: 1000),
                             CGSize(width: 599, height: 1000), CGSize(width: 739, height: 1099), CGSize(width: 740, height: 1000),
                             CGSize(width: 710, height: 1100), CGSize(width: 700, height: 700), CGSize(width: 650, height: 900),
                             CGSize(width: 375, height: 667), CGSize(width: 667, height: 375), CGSize(width: 1032, height: 1376),
                             CGSize(width: 1376, height: 1032), CGSize(width: 440, height: 894), CGSize(width: 832, height: 440),
                             CGSize(width: 710, height: 999), CGSize(width: 620, height: 640)]
for s in creaseSizes {
    check((TourPolicy.crease(s) != nil) == topHalf(s), "crease at \(s) as ConnectLayout.topHalf")
    if let c = TourPolicy.crease(s) { check(c == (s.height / 2).rounded(), "the crease is the portrait split at \(s)") }
}
check(TourPolicy.crease(CGSize(width: 710, height: 1000)) == 500, "the Duo's crease at 500")
func width(_ w: CGFloat, _ h: CGFloat, _ layout: TourLayout, ax: Bool = false) -> CGFloat {
    TourPolicy.width(screen: CGSize(width: w, height: h), layout: layout, accessibilityText: ax)
}
check(width(1000, 710, L) == 360 && width(710, 1000, P) == 360 && width(500, 710, P) == 360, "360 at the Duo's inner sizes and outer upright")
check(width(710, 500, L) == 480, "480 on the Duo's outer display sideways")
check(width(667, 375, L) == 480 && width(832, 440, L) == 480, "480 on a phone sideways")
check(width(375, 667, P) == 343 && width(440, 894, P) == 360, "the phone upright: the screen less 32 at most")
check(width(1376, 1032, L) == 360 && width(1032, 1376, P) == 360, "iPad: 360")
check(width(1000, 710, L, ax: true) == 560 && width(710, 500, L, ax: true) == 560, "560 at accessibility sizes")
check(width(500, 710, P, ax: true) == 468 && width(375, 667, P, ax: true) == 343, "never more than the screen less 32")
check(width(740, 519, L) == 480 && width(740, 520, L) == 360, "short means under 520 pt tall")
check(width(519, 740, P) == 360, "an upright short screen is not held sideways")
check(TourPolicy.cutout([CGRect(x: 100, y: 10, width: 50, height: 60), CGRect(x: 170, y: 20, width: 30, height: 30)], screen: CGSize(width: 1000, height: 710))
      == CGRect(x: 96, y: 6, width: 108, height: 68), "the union, 4 pt larger all round")
check(TourPolicy.cutout([CGRect(x: 1, y: 1, width: 50, height: 50)], screen: CGSize(width: 1000, height: 710)) == CGRect(x: 0, y: 0, width: 55, height: 55),
      "clipped to the screen")
check(TourPolicy.cutout([], screen: CGSize(width: 10, height: 10)) == nil && TourPolicy.cutout([.null], screen: CGSize(width: 10, height: 10)) == nil, "no targets, no cutout")
check(TourPolicy.radius(.touch) == 16 && TourPolicy.radius(.bar) == 20 && TourPolicy.radius(.settings) == 20 && TourPolicy.radius(.laptop) == 20
      && TourPolicy.radius(.whatsNew) == 20, "radii")

// MARK: - The layouts' targets, as the stream screen reports them (BarMetrics, PortraitMetrics)

struct Screen {
    let size: CGSize
    let layout: TourLayout
    let stream: CGRect
    let targets: [TourTarget: CGRect]
    /// Larger Picture: the picture's room, and no thumbnails.
    var room: CGRect? = nil
    var thumbnails = true
    func union(_ topic: TourTopic) -> CGRect? {
        let rects = TourPolicy.targets(topic, layout, thumbnails: thumbnails).compactMap { targets[$0] }
        guard let first = rects.first else { return nil }
        return rects.dropFirst().reduce(first) { $0.union($1) }
    }
}
/// The stream screen at a size: DuoLayout's choice and the frames each target reports. The strip is
/// reported as its thumbnails' band with their halo (5 pt) above and badge (6 pt) below. `menus`:
/// the Mac sent menus, and the Menus button sits between the strip and Aa, one button and one gap
/// taken from the strip (TopBar, the halves' window bar), where it reports itself. Desktop is the
/// button before Settings in every bar (sideways Aa and Keyboard before it, in the halves Aa).
func model(_ w: CGFloat, _ h: CGFloat, menus: Bool = false) -> Screen {
    let size = CGSize(width: w, height: h)
    if h > w && w < 600 || !(w > h) {
        let regular = !(h > w && w < 600)
        let half = (h / 2).rounded()
        let (padTop, padSide, padBottom, gap, barH, bw, bh, thumbPad, capH, split): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, Bool) =
            regular ? (12, 14, 22, 10, 78, 64, 58, 10, 48, false) : (10, 14, 16, 10, 62, 56, 50, 6, 44, true)
        let barY = half + padTop
        let settingsX = w - padSide - bw
        let desktopX = settingsX - (12 + bw)
        let aaX = settingsX - 2 * (12 + bw)
        let menusX = aaX - 12 - bw
        let stripX = padSide + bw + 12
        let by = barY + (barH - bh) / 2
        let keysY = barY + barH + gap
        let keysH = split ? capH * 2 + 8 : capH
        let padY = keysY + keysH + gap
        var targets: [TourTarget: CGRect] = [
            .stream: CGRect(x: 8, y: 8, width: w - 16, height: half - 16),
            .strip: CGRect(x: stripX, y: barY + thumbPad - 5, width: (menus ? menusX : aaX) - 12 - stripX, height: barH - (thumbPad - 5) - (thumbPad - 6)),
            .desktop: CGRect(x: desktopX, y: by, width: bw, height: bh),
            .settings: CGRect(x: settingsX, y: by, width: bw, height: bh),
            .keys: CGRect(x: padSide, y: keysY, width: w - 2 * padSide, height: keysH),
            .trackpad: CGRect(x: padSide, y: padY, width: w - 2 * padSide, height: h - padBottom - padY)]
        if menus { targets[.menus] = CGRect(x: menusX, y: by, width: bw, height: bh) }
        return Screen(size: size, layout: P, stream: CGRect(x: 8, y: 8, width: w - 16, height: half - 16), targets: targets)
    }
    let compact = h < 560
    let (barH, pad, bw, bh): (CGFloat, CGFloat, CGFloat, CGFloat) = compact ? (78, 14, 64, 58) : (86, 22, 66, 66)
    let settingsX = w - pad - bw
    let desktopX = settingsX - (12 + bw)
    let keyboardX = settingsX - 2 * (12 + bw)
    let aaX = keyboardX - 12 - bw
    let menusX = aaX - 12 - bw
    let stripX = pad + bw + 12
    let by = (barH - bh) / 2
    let stream = CGRect(x: 8, y: barH + 8, width: w - 16, height: h - barH - 16)
    var targets: [TourTarget: CGRect] = [
        .stream: stream,
        .strip: CGRect(x: stripX, y: 5, width: (menus ? menusX : aaX) - 12 - stripX, height: barH - 9),
        .desktop: CGRect(x: desktopX, y: by, width: bw, height: bh),
        .settings: CGRect(x: settingsX, y: by, width: bw, height: bh)]
    if menus { targets[.menus] = CGRect(x: menusX, y: by, width: bw, height: bh) }
    return Screen(size: size, layout: L, stream: stream, targets: targets)
}
// The model against the plan's table (§6.3).
let duoInner = model(1000, 710), duoOuter = model(710, 500), duoUp = model(710, 1000), duoOuterUp = model(500, 710)
let seSide = model(667, 375), seUp = model(375, 667)
check(duoInner.layout == L && duoInner.stream == CGRect(x: 8, y: 94, width: 984, height: 608) && duoInner.targets[.strip]!.width == 566, "1000×710 as the table")
check(duoOuter.layout == L && duoOuter.stream == CGRect(x: 8, y: 86, width: 694, height: 406) && duoOuter.targets[.strip]!.width == 302, "710×500 as the table")
check(duoUp.layout == P && duoUp.stream == CGRect(x: 8, y: 8, width: 694, height: 484) && duoUp.targets[.strip]!.width == 378
      && duoUp.targets[.keys]! == CGRect(x: 14, y: 600, width: 682, height: 48) && duoUp.targets[.trackpad]! == CGRect(x: 14, y: 658, width: 682, height: 320), "710×1000 as the table")
check(duoOuterUp.layout == P && duoOuterUp.stream == CGRect(x: 8, y: 8, width: 484, height: 339) && duoOuterUp.targets[.strip]!.width == 200
      && duoOuterUp.targets[.keys]!.minY == 437 && duoOuterUp.targets[.keys]!.maxY == 533 && duoOuterUp.targets[.trackpad]!.maxY == 694, "500×710 as the table")
check(seSide.layout == L && seSide.stream == CGRect(x: 8, y: 86, width: 651, height: 281) && seSide.targets[.strip]!.width == 259, "667×375 as the table")
check(seUp.layout == P && seUp.stream == CGRect(x: 8, y: 8, width: 359, height: 318) && seUp.targets[.strip]!.width == 75
      && seUp.targets[.keys]!.minY == 416 && seUp.targets[.trackpad]! == CGRect(x: 14, y: 522, width: 347, height: 129), "375×667 as the table")

/// A phone held upright: PhonePortraitLayout's rects, where PortraitStreamScreen places its views and
/// so where they report themselves: the picture's pane, row 1's Desktop and Settings, the strip
/// as its thumbnails' band (the halo's 5 pt above, the badge's 6 below: WindowStrip.tourBand at the
/// strip's 6 pt pad), the six caps and the trackpad. `menus`: the Mac sent menus, and the Menus
/// button is at the end of row 2, under Settings (`l.menus`, placed there with an offset), the strip
/// ending a gap before it (`stripBesideMenus`).
func phoneModel(_ w: CGFloat, _ h: CGFloat, menus: Bool = false) -> Screen {
    let l = PhonePortraitLayout(size: CGSize(width: w, height: h))
    let pad = (PhonePortraitLayout.stripHeight - 50) / 2
    let strip = menus ? l.stripBesideMenus : l.strip
    let band = CGRect(x: strip.minX, y: strip.minY + max(0, pad - 5), width: strip.width,
                      height: strip.height - max(0, pad - 5) - max(0, pad - 6))
    var targets: [TourTarget: CGRect] = [
        .stream: l.picture, .strip: band,
        .desktop: l.buttons[PhonePortraitLayout.Button.desktop.rawValue],
        .settings: l.buttons[PhonePortraitLayout.Button.settings.rawValue],
        .keys: l.keys, .trackpad: l.trackpad]
    if menus { targets[.menus] = l.menus }
    return Screen(size: l.size, layout: F, stream: l.picture, targets: targets)
}
// The phones' stream screens upright (their screens less the top inset; the iPhone SE's status bar is
// 20 pt), and the Duo's outer display, which an iPhone Duo draws as a phone.
let proMax = phoneModel(440, 894), pro = phoneModel(402, 812), seTall = phoneModel(375, 647), duoPhone = phoneModel(500, 710)
check(proMax.stream == CGRect(x: 8, y: 8, width: 424, height: 265) && proMax.targets[.desktop]! == CGRect(x: 266, y: 297, width: 76, height: 50)
      && proMax.targets[.strip]! == CGRect(x: 6, y: 364, width: 428, height: 61) && proMax.targets[.keys]!.minY == 435
      && proMax.targets[.trackpad]! == CGRect(x: 14, y: 489, width: 412, height: 389), "the 18 Pro Max's rows: \(proMax.targets)")
check(seTall.stream.height == 224 && seTall.targets[.settings]!.minY == 256 && seTall.targets[.keys]!.minY == 394, "the SE's rows")

/// A phone held upright with Larger Picture: PhonePortraitLayout's rects above a keyboard this tall,
/// the picture's frame for a picture of `video`'s shape (PortraitStreamScreen places the pane there,
/// and it reports itself as the stream), the room it sits in, row 1's Apps and Desktop (beside the
/// Mac's Menus button, six to the row, the Menus button there too, or five), Settings, the caps and the
/// trackpad; no strip.
func largerModel(_ w: CGFloat, _ h: CGFloat, keyboard: CGFloat, video: CGSize = .zero, menus: Bool = true) -> Screen {
    let l = PhonePortraitLayout(size: CGSize(width: w, height: h), keyboard: keyboard)
    let row = menus ? l.buttonsBesideMenus : l.buttons
    let pane = l.pane(video: video)
    var targets: [TourTarget: CGRect] = [
        .stream: pane,
        .apps: row[PhonePortraitLayout.Button.apps.rawValue],
        .desktop: row[PhonePortraitLayout.Button.desktop.rawValue],
        .settings: row[PhonePortraitLayout.Button.settings.rawValue],
        .keys: l.keys, .trackpad: l.trackpad]
    if menus { targets[.menus] = l.menus }
    return Screen(size: l.size, layout: F, stream: pane, targets: targets, room: l.picture, thumbnails: false)
}
/// A picture of a 14-inch MacBook Pro's Desktop's shape (3024×1964, 1.54:1): with Larger Picture, a
/// window of that shape (the Desktop itself keeps the standard arrangement since 2026-10-15, below).
let macBook = CGSize(width: 3024, height: 1964)
let largerMacShape = largerModel(440, 894, keyboard: 320, video: macBook), largerFitted = largerModel(440, 894, keyboard: 320, video: CGSize(width: 848, height: 844))
let largerSE = largerModel(375, 647, keyboard: 233, video: macBook), largerFive = largerModel(440, 894, keyboard: 320, video: macBook, menus: false)
check(largerMacShape.stream == CGRect(x: 8, y: 8, width: 424, height: 275) && largerMacShape.room == CGRect(x: 8, y: 8, width: 424, height: 422)
      && largerMacShape.union(.bar)! == CGRect(x: 14, y: 454, width: 342, height: 50) && largerMacShape.targets[.keys]!.minY == 520
      && largerMacShape.targets[.trackpad]! == CGRect(x: 14, y: 574, width: 412, height: 304), "the 18 Pro Max with Larger Picture and a window of the Desktop's shape: \(largerMacShape.targets)")
check(largerFitted.stream == largerFitted.room!, "a window fitted to the room: the picture is the room")
check(largerFive.union(.bar)! == CGRect(x: 14, y: 454, width: 328, height: 50), "before the Mac's menus come: Apps to Desktop of five")
do {
    let menus = largerMacShape.targets[.menus]!, apps = largerMacShape.targets[.apps]!
    check(menus.size == apps.size && menus.minY == apps.minY && abs(menus.minX - (apps.maxX + PhonePortraitLayout.gap)) < 0.001,
          "Larger Picture's Menus button: row 1's second of six, a gap after Apps: \(menus)")
}
// The Menus button takes its room from the strip, so where it is drawn the bar card's lit span is the
// same sideways and in the halves; on a phone it ends under Settings, 8 pt short of where the strip's
// band ended (the strip's padding), and with Larger Picture it is between Apps and Aa. Desktop, the lit
// span's end, sits a button and a gap before Settings in every bar.
for (w, h) in [(1000, 710), (710, 500), (951, 669), (832, 440), (1376, 1032), (710, 1000), (500, 710), (669, 951), (1032, 1376)] as [(CGFloat, CGFloat)] {
    let plain = model(w, h), withMenus = model(w, h, menus: true)
    let desktop = plain.targets[.desktop]!, settings = plain.targets[.settings]!
    check(withMenus.union(.bar) == plain.union(.bar) && withMenus.targets[.menus]!.maxX < withMenus.targets[.desktop]!.minX
          && withMenus.targets[.strip]!.maxX + 12 == withMenus.targets[.menus]!.minX, "\(w)×\(h): the Menus button between the strip and Desktop, the lit span as before")
    check(desktop.maxX + 12 == settings.minX && plain.union(.bar)!.maxX == desktop.maxX && !plain.union(.bar)!.intersects(settings),
          "\(w)×\(h): the bar card's span ends at Desktop, Settings outside it")
}
let proMaxMenus = phoneModel(440, 894, menus: true)
check(proMaxMenus.targets[.menus]! == CGRect(x: 350, y: 369, width: 76, height: 50) && proMaxMenus.targets[.strip]! == CGRect(x: 6, y: 364, width: 336, height: 61)
      && proMaxMenus.union(.bar)! == CGRect(x: 6, y: 297, width: 420, height: 128), "the 18 Pro Max with menus: row 2's Menus under Settings: \(proMaxMenus.targets)")
do {
    var noMenus = largerMacShape.targets
    noMenus[.menus] = nil
    let without = Screen(size: largerMacShape.size, layout: F, stream: largerMacShape.stream, targets: noMenus, room: largerMacShape.room, thumbnails: false)
    check(without.union(.bar) == largerMacShape.union(.bar)
          && largerMacShape.targets[.menus]!.minX > largerMacShape.targets[.apps]!.maxX && largerMacShape.targets[.menus]!.maxX < largerMacShape.targets[.desktop]!.minX,
          "Larger Picture: the Menus button between Apps and Desktop, inside the lit span")
}

// MARK: - Where the card goes: an oracle from the plan's words

/// §6.3 in its own words, to hold `place` to them.
func oracle(_ s: Screen, _ topic: TourTopic, height h: CGFloat, width w: CGFloat, inset: CGFloat = 0) -> TourPlacement {
    let top: CGFloat = 16, bottom = s.size.height - 16 - inset
    let crease: CGFloat? = topHalf(s.size) ? (s.size.height / 2).rounded() : nil
    func centred(_ mid: CGFloat) -> CGFloat { max(16, min(mid - w / 2, s.size.width - 16 - w)) }
    let halfBottom = min((s.room ?? s.stream).maxY - 12, (crease ?? 10_000) - 16)
    if topic == .touch {
        let lowest = s.layout == L ? bottom : halfBottom
        if h <= lowest - top { return TourPlacement(card: CGRect(x: centred(s.stream.midX), y: max(top, min(s.stream.midY - h / 2, lowest - h)), width: w, height: h), tail: nil) }
        let reach = s.layout != L && crease == nil ? bottom : lowest
        return TourPlacement(card: CGRect(x: centred(s.stream.midX), y: top, width: w, height: min(h, reach - top)), tail: nil)
    }
    let t = s.union(topic)!
    let lit = t.insetBy(dx: -4, dy: -4)
    let x = centred(t.midX)
    let tip = max(x + 28, min(t.midX, x + w - 28))
    // Sideways: under its targets, as tall as its words or as the room to the bottom margin, where
    // its words scroll; over them (toward the top, no tail) only when that room is under 200 pt.
    if s.layout == L {
        let room = bottom - (t.maxY + 12)
        if h <= room || room >= 200 { return TourPlacement(card: CGRect(x: x, y: t.maxY + 12, width: w, height: min(h, room)), tail: TourTail(edge: .up, x: tip)) }
        let y = max(top, bottom - h)
        let card = CGRect(x: x, y: y, width: w, height: min(h, bottom - y))
        return TourPlacement(card: card, tail: nil, coversTargets: card.intersects(lit))
    }
    // Upright: a tail down only within 48 pt of its targets, and never across the crease.
    func down(_ card: CGRect) -> TourTail? {
        let near = t.minY - card.maxY <= 48 && t.minY >= card.maxY
        let across = crease.map { card.maxY <= $0 && $0 <= t.minY } ?? false
        return near && !across ? TourTail(edge: .down, x: tip) : nil
    }
    // In the picture's half; too tall for it, from the top margin down to 12 pt above its targets
    // (with a crease, the half); past that its words scroll. Over its targets, down to the bottom
    // margin, only when the room above them is under 200 pt and there is no crease.
    if halfBottom - h >= top { let card = CGRect(x: x, y: halfBottom - h, width: w, height: h); return TourPlacement(card: card, tail: down(card)) }
    let above = crease == nil ? min(bottom, max(top, t.minY - 12)) : halfBottom
    // A phone's controls sit mid-screen under a short picture: too tall above them, a card goes 12 pt
    // under them if it fits there, or if that room is the larger and holds a card, its tail up.
    if s.layout == F && h > above - top {
        let room = bottom - (t.maxY + 12)
        if h <= room || (room > above - top && room >= 200) {
            return TourPlacement(card: CGRect(x: x, y: t.maxY + 12, width: w, height: min(h, room)), tail: TourTail(edge: .up, x: tip))
        }
    }
    if crease != nil || h <= above - top || above - top >= 200 {
        // A phone's card stands 12 pt over its targets, growing toward the top; the halves' hangs
        // from the top margin.
        let card = CGRect(x: x, y: s.layout == F ? max(top, above - h) : top, width: w, height: min(h, above - top))
        return TourPlacement(card: card, tail: down(card))
    }
    let card = CGRect(x: x, y: top, width: w, height: min(h, bottom - top))
    return TourPlacement(card: card, tail: nil, coversTargets: card.intersects(lit))
}
func place(_ s: Screen, _ topic: TourTopic, height h: CGFloat, width w: CGFloat, inset: CGFloat = 0) -> TourPlacement {
    TourPolicy.place(card: CGSize(width: w, height: h), targets: s.union(topic), isStream: topic == .touch, screen: s.size,
                     layout: s.layout, stream: s.stream, room: s.room, bottomInset: inset)
}
func pinned(_ s: Screen, _ topic: TourTopic, _ h: CGFloat, _ expected: CGRect, tail: TourTail?, covers: Bool = false, line: Int = #line) {
    let w = TourPolicy.width(screen: s.size, layout: s.layout, accessibilityText: false)
    let p = place(s, topic, height: h, width: w)
    check(p == TourPlacement(card: expected, tail: tail, coversTargets: covers),
          "\(s.size) \(topic) h \(h): \(p.card) tail \(String(describing: p.tail)) covers \(p.coversTargets), expected \(expected) \(String(describing: tail)) covers \(covers)", line: line)
    check(p == oracle(s, topic, height: h, width: w), "\(s.size) \(topic) h \(h) against the oracle", line: line)
}
// 1000×710, the Duo flat: 360 pt; the bar's card 12 pt under the strip's band (82), tail up at the middle of
// the windows to Desktop (100 to 900).
pinned(duoInner, .touch, 262, CGRect(x: 320, y: 267, width: 360, height: 262), tail: nil)
pinned(duoInner, .bar, 230, CGRect(x: 320, y: 94, width: 360, height: 230), tail: TourTail(edge: .up, x: 500))
pinned(duoInner, .settings, 200, CGRect(x: 624, y: 88, width: 360, height: 200), tail: TourTail(edge: .up, x: 945))
pinned(duoInner, .bar, 640, CGRect(x: 320, y: 94, width: 360, height: 600), tail: TourTail(edge: .up, x: 500))   // under the bar still: its words scroll
pinned(duoInner, .whatsNew, 200, CGRect(x: 624, y: 88, width: 360, height: 200), tail: TourTail(edge: .up, x: 945))   // What's New: as Settings
pinned(duoInner, .touch, 900, CGRect(x: 320, y: 16, width: 360, height: 678), tail: nil)    // the screen less its margins: scrolls
// 710×500, the outer display on its side: 480 pt wide, below the compact bar (74).
pinned(duoOuter, .touch, 230, CGRect(x: 115, y: 174, width: 480, height: 230), tail: nil)
pinned(duoOuter, .bar, 230, CGRect(x: 115, y: 86, width: 480, height: 230), tail: TourTail(edge: .up, x: 355))
pinned(duoOuter, .settings, 230, CGRect(x: 214, y: 80, width: 480, height: 230), tail: TourTail(edge: .up, x: 664))
pinned(duoOuter, .settings, 420, CGRect(x: 214, y: 80, width: 480, height: 404), tail: TourTail(edge: .up, x: 664))   // scrolls, the button in view
pinned(duoOuter, .bar, 520, CGRect(x: 115, y: 86, width: 480, height: 398), tail: TourTail(edge: .up, x: 355))
// 710×1000, upright or half-folded: in the top half, its bottom at 480, no tail across the crease.
pinned(duoUp, .touch, 262, CGRect(x: 175, y: 119, width: 360, height: 262), tail: nil)
pinned(duoUp, .bar, 230, CGRect(x: 175, y: 250, width: 360, height: 230), tail: nil)
pinned(duoUp, .settings, 200, CGRect(x: 334, y: 280, width: 360, height: 200), tail: nil)
pinned(duoUp, .laptop, 330, CGRect(x: 175, y: 150, width: 360, height: 330), tail: nil)
pinned(duoUp, .laptop, 600, CGRect(x: 175, y: 16, width: 360, height: 464), tail: nil)     // never past the crease: scrolls
pinned(duoUp, .touch, 600, CGRect(x: 175, y: 16, width: 360, height: 464), tail: nil)
// 500×710, the outer display upright: the bar and settings cards point down at the window bar.
pinned(duoOuterUp, .touch, 262, CGRect(x: 70, y: 46.5, width: 360, height: 262), tail: nil)
pinned(duoOuterUp, .bar, 230, CGRect(x: 70, y: 105, width: 360, height: 230), tail: TourTail(edge: .down, x: 250))
pinned(duoOuterUp, .settings, 200, CGRect(x: 124, y: 135, width: 360, height: 200), tail: TourTail(edge: .down, x: 456))
pinned(duoOuterUp, .laptop, 300, CGRect(x: 70, y: 35, width: 360, height: 300), tail: nil)
pinned(duoOuterUp, .laptop, 330, CGRect(x: 70, y: 16, width: 360, height: 330), tail: nil)   // grows down over the window bar
pinned(duoOuterUp, .bar, 800, CGRect(x: 70, y: 16, width: 360, height: 338), tail: TourTail(edge: .down, x: 250))   // down to 12 pt above the bar
// 667×375, the iPhone SE sideways: 480 pt wide; the bar card fits under the bar at 230, and scrolls there when taller.
pinned(seSide, .touch, 200, CGRect(x: 93.5, y: 126.5, width: 480, height: 200), tail: nil)
pinned(seSide, .bar, 230, CGRect(x: 93.5, y: 86, width: 480, height: 230), tail: TourTail(edge: .up, x: 333.5))
pinned(seSide, .settings, 230, CGRect(x: 171, y: 80, width: 480, height: 230), tail: TourTail(edge: .up, x: 621))
pinned(seSide, .bar, 300, CGRect(x: 93.5, y: 86, width: 480, height: 273), tail: TourTail(edge: .up, x: 333.5))   // under the bar, scrolling
pinned(seSide, .settings, 500, CGRect(x: 171, y: 80, width: 480, height: 279), tail: TourTail(edge: .up, x: 621))
// 375×667, the iPhone SE upright: 343 pt, down to the window bar; laptop grows over it, never over the keys.
pinned(seUp, .touch, 262, CGRect(x: 16, y: 36, width: 343, height: 262), tail: nil)
pinned(seUp, .bar, 230, CGRect(x: 16, y: 84, width: 343, height: 230), tail: TourTail(edge: .down, x: 187.5))
pinned(seUp, .settings, 200, CGRect(x: 16, y: 114, width: 343, height: 200), tail: TourTail(edge: .down, x: 331))
pinned(seUp, .laptop, 330, CGRect(x: 16, y: 16, width: 343, height: 330), tail: nil)
pinned(seUp, .laptop, 700, CGRect(x: 16, y: 16, width: 343, height: 388), tail: TourTail(edge: .down, x: 187.5))   // never over the keys
// A phone held upright (the 18 Pro Max's stream screen, 440×894): a card that fits in the picture's
// short pane sits there with its tail down at row 1; the bar card, too tall for the room above the
// rows at the default size (273 pt against 269), goes 12 pt under the thumbnails with its tail up,
// and Settings too once it is taller than the room above it; the laptop card, too tall for the
// picture's pane, stands 12 pt over the keys, over rows 1 and 2 (not half of row 1).
pinned(proMax, .touch, 215, CGRect(x: 40, y: 33, width: 360, height: 215), tail: nil)
pinned(proMax, .bar, 230, CGRect(x: 40, y: 31, width: 360, height: 230), tail: TourTail(edge: .down, x: 220))
pinned(proMax, .bar, 273, CGRect(x: 40, y: 437, width: 360, height: 273), tail: TourTail(edge: .up, x: 220))
pinned(proMax, .bar, 600, CGRect(x: 40, y: 437, width: 360, height: 441), tail: TourTail(edge: .up, x: 220))
pinned(proMax, .settings, 160, CGRect(x: 64, y: 101, width: 360, height: 160), tail: TourTail(edge: .down, x: 388))
pinned(proMax, .settings, 400, CGRect(x: 64, y: 359, width: 360, height: 400), tail: TourTail(edge: .up, x: 388))
pinned(proMax, .laptop, 290, CGRect(x: 40, y: 133, width: 360, height: 290), tail: TourTail(edge: .down, x: 220))
pinned(proMax, .laptop, 500, CGRect(x: 40, y: 16, width: 360, height: 407), tail: TourTail(edge: .down, x: 220))
// The 18 Pro (402×812) and the iPhone SE (375×647): the bar card under the thumbnails, scrolling on
// the SE, where both rooms are short (228 above, 235 under); the laptop card stands over the keys.
pinned(pro, .bar, 273, CGRect(x: 21, y: 413, width: 360, height: 273), tail: TourTail(edge: .up, x: 201))
pinned(seTall, .bar, 230, CGRect(x: 16, y: 396, width: 343, height: 230), tail: TourTail(edge: .up, x: 187.5))
pinned(seTall, .bar, 320, CGRect(x: 16, y: 396, width: 343, height: 235), tail: TourTail(edge: .up, x: 187.5))
pinned(seTall, .settings, 230, CGRect(x: 16, y: 318, width: 343, height: 230), tail: TourTail(edge: .up, x: 329.5))
pinned(seTall, .laptop, 330, CGRect(x: 16, y: 52, width: 343, height: 330), tail: TourTail(edge: .down, x: 187.5))
// The Duo's outer display as a phone (500×710): a taller picture; a bar card too tall for the room
// above the rows (306) but taller still than the 220 under them stays above and scrolls.
// The halves never put a card under their bar, even where the room there is the larger (an
// upright window with its bar high up: only a phone does).
let highBar = TourPolicy.place(card: CGSize(width: 360, height: 300), targets: CGRect(x: 100, y: 150, width: 300, height: 50), isStream: false,
                               screen: CGSize(width: 500, height: 900), layout: P, stream: CGRect(x: 8, y: 8, width: 484, height: 100), bottomInset: 0)
check(highBar == TourPlacement(card: CGRect(x: 70, y: 16, width: 360, height: 300), tail: nil, coversTargets: true), "the halves: never under the bar: \(highBar)")
check(TourPolicy.place(card: CGSize(width: 360, height: 300), targets: CGRect(x: 100, y: 150, width: 300, height: 50), isStream: false,
                       screen: CGSize(width: 500, height: 900), layout: F, stream: CGRect(x: 8, y: 8, width: 484, height: 100), bottomInset: 0)
      == TourPlacement(card: CGRect(x: 70, y: 212, width: 360, height: 300), tail: TourTail(edge: .up, x: 250)), "a phone there: under its targets")
pinned(duoPhone, .bar, 273, CGRect(x: 70, y: 25, width: 360, height: 273), tail: TourTail(edge: .down, x: 250))
// Larger Picture on the 18 Pro Max (the room 424×422 from 8): the picture's card centred on the
// picture itself, a window of the Desktop's shape at 424×275, and free to grow into the room under it; every other card
// against the room, so the bar's and Settings' stand in the black under a short picture with their
// tails at row 1 (from 418, 36 pt over it); the laptop card too (its keys 102 pt under it: no tail).
pinned(largerMacShape, .touch, 230, CGRect(x: 40, y: 30.5, width: 360, height: 230), tail: nil)
pinned(largerMacShape, .touch, 380, CGRect(x: 40, y: 16, width: 360, height: 380), tail: nil)
pinned(largerMacShape, .bar, 230, CGRect(x: 16, y: 188, width: 360, height: 230), tail: TourTail(edge: .down, x: 185))
pinned(largerMacShape, .settings, 200, CGRect(x: 64, y: 218, width: 360, height: 200), tail: TourTail(edge: .down, x: 395))
pinned(largerMacShape, .laptop, 290, CGRect(x: 40, y: 128, width: 360, height: 290), tail: nil)
pinned(largerFitted, .bar, 230, CGRect(x: 16, y: 188, width: 360, height: 230), tail: TourTail(edge: .down, x: 185))
pinned(largerFitted, .touch, 230, CGRect(x: 40, y: 104, width: 360, height: 230), tail: nil)
// Without the room, the same cards stay in the short picture with no tail at row 1, 183 pt below.
check(TourPolicy.place(card: CGSize(width: 360, height: 230), targets: largerMacShape.union(.bar), isStream: false, screen: largerMacShape.size, layout: F,
                       stream: largerMacShape.stream, bottomInset: 0) == TourPlacement(card: CGRect(x: 16, y: 41, width: 360, height: 230), tail: nil),
      "without the room: in the short picture, no tail")
// The SE with Larger Picture (the room 359×262 above its 233 pt keyboard): the bar card in the room,
// its tail at row 1 (294).
pinned(largerSE, .bar, 230, CGRect(x: 16, y: 28, width: 343, height: 230), tail: TourTail(edge: .down, x: largerSE.union(.bar)!.midX))
check(abs(largerSE.union(.bar)!.midX - 1895.0 / 12) < 0.001, "the SE's bar targets: Apps to Desktop of six, centred at 157.9")
pinned(duoPhone, .bar, 320, CGRect(x: 70, y: 16, width: 360, height: 306), tail: TourTail(edge: .down, x: 250))
// A window too small for a card beside its targets (under 200 pt of room): only then over them, with
// no tail, and the dim then has no cutout or ring (coversTargets).
let tinySide = model(600, 290), tinyUp = model(330, 420)
pinned(tinySide, .settings, 190, CGRect(x: 104, y: 80, width: 480, height: 190), tail: TourTail(edge: .up, x: 554))   // fits: under it
pinned(tinySide, .settings, 250, CGRect(x: 104, y: 24, width: 480, height: 250), tail: nil, covers: true)             // 194 pt of room: over it
pinned(tinySide, .touch, 250, CGRect(x: 60, y: 24, width: 480, height: 250), tail: nil)                               // the picture's card: never "covers"
pinned(tinyUp, .bar, 180, CGRect(x: 16, y: 16, width: 298, height: 180), tail: TourTail(edge: .down, x: 165))       // grown, above the bar still
pinned(tinyUp, .bar, 250, CGRect(x: 16, y: 16, width: 298, height: 250), tail: nil, covers: true)                    // 193 pt above it: over it
// The home indicator's inset is the bottom margin's floor.
let phoneSide = model(832, 440)
let insetPlaced = place(phoneSide, .bar, height: 330, width: 480, inset: 20)
check(insetPlaced == TourPlacement(card: CGRect(x: 176, y: 86, width: 480, height: 318), tail: TourTail(edge: .up, x: 416)),
      "832×440 less 20: under the bar, down to the home indicator's margin, its words scrolling: \(insetPlaced)")
check(place(phoneSide, .bar, height: 300, width: 480, inset: 20) == TourPlacement(card: CGRect(x: 176, y: 86, width: 480, height: 300), tail: TourTail(edge: .up, x: 416)),
      "and one that fits is as tall as its words")
check(insetPlaced == oracle(phoneSide, .bar, height: 330, width: 480, inset: 20), "the inset, against the oracle")
// The card's shadow never falls on the buttons it points at (sim-273's fault 15): a card over its targets has none
// where it would reach their lit part (24 down, 30 of blur, the lit part 4 pt out), every other card keeps it.
func shades(_ s: Screen, _ topic: TourTopic, height h: CGFloat) -> Bool {
    let w = TourPolicy.width(screen: s.size, layout: s.layout, accessibilityText: false)
    return TourPolicy.shades(card: place(s, topic, height: h, width: w).card, targets: s.union(topic), isStream: topic == .touch)
}
check(shades(duoPhone, .bar, height: 273) && shades(seTall, .laptop, height: 330) && shades(largerMacShape, .settings, height: 200), "over its targets: no shadow on them")
check(!shades(seTall, .bar, height: 230) && !shades(duoInner, .bar, height: 230) && !shades(duoInner, .settings, height: 200), "under its targets: the shadow as ever")
check(!shades(duoInner, .touch, height: 262) && !shades(duoPhone, .touch, height: 200), "in the picture: the shadow as ever")
do {
    let card = CGRect(x: 16, y: 100, width: 300, height: 200)
    func at(_ y: CGFloat, stream: Bool = false) -> Bool {
        TourPolicy.shades(card: card, targets: CGRect(x: 0, y: y, width: 400, height: 50), isStream: stream)
    }
    check(at(312) && at(357.9) && at(300), "targets from the card's bottom to where the shadow ends: shaded")
    check(!at(358) && !at(600), "targets past the shadow's end: not")
    check(!at(299) && !at(20), "targets beside, under or above the card: not")
    check(!at(312, stream: true), "the picture's step: not")
    check(!TourPolicy.shades(card: card, targets: nil, isStream: false) && !TourPolicy.shades(card: card, targets: .null, isStream: false), "no targets yet: not")
}
// Targets not measured yet: centred in the picture.
check(TourPolicy.place(card: CGSize(width: 360, height: 200), targets: nil, isStream: false, screen: duoInner.size, layout: L,
                       stream: duoInner.stream, bottomInset: 0) == TourPlacement(card: CGRect(x: 320, y: 298, width: 360, height: 200), tail: nil),
      "no targets: centred in the picture")

// MARK: - Where the card goes: a grid of screens and card heights

var grid = 0
let widths: [CGFloat] = [320, 375, 414, 440, 500, 560, 600, 620, 667, 700, 710, 739, 744, 820, 834, 956, 1000, 1133, 1180, 1376]
let heights: [CGFloat] = [320, 375, 440, 500, 519, 520, 559, 560, 600, 667, 710, 744, 820, 894, 956, 999, 1000, 1100, 1133, 1376]
let cardHeights: [CGFloat] = [120, 230, 330, 450, 620, 900]
// Every screen of the grid, and at the sizes a phone has upright (under 600 pt wide, taller than
// wide) its own arrangement too.
var gridScreens: [Screen] = []
for w0 in widths {
    for h0 in heights {
        gridScreens.append(model(w0, h0))
        gridScreens.append(model(w0, h0, menus: true))
        if h0 > w0 && w0 < 600 {
            gridScreens.append(phoneModel(w0, h0))
            gridScreens.append(phoneModel(w0, h0, menus: true))
            // Larger Picture, where the room over the keyboard is 120 pt or more (on every phone it
            // applies to it is 262 or more, the SE's; Display Zoom at 320 pt wide does not take it),
            // above each keyboard measured.
            for keyboard: CGFloat in [233, 301, 310, 320] where h0 - keyboard - 152 >= 120 {
                let fitted = PhonePortraitLayout(size: CGSize(width: w0, height: h0), keyboard: keyboard).picture.size
                gridScreens.append(largerModel(w0, h0, keyboard: keyboard, video: macBook))
                gridScreens.append(largerModel(w0, h0, keyboard: keyboard, video: CGSize(width: fitted.width * 2, height: fitted.height * 2), menus: false))
            }
        }
    }
}
for s in gridScreens {
    for ax in [false, true] {
        let w = TourPolicy.width(screen: s.size, layout: s.layout, accessibilityText: ax)
        for topic in TourPolicy.steps(s.layout, voiceOver: false) + [.whatsNew] {
            for h in cardHeights {
                for inset: CGFloat in [0, 21] {
                    grid += 1
                    let p = place(s, topic, height: h, width: w, inset: inset)
                    let o = oracle(s, topic, height: h, width: w, inset: inset)
                    let label = "\(s.size) \(topic) ax \(ax) h \(h) inset \(inset)"
                    guard p == o else { check(false, "\(label): \(p) against the oracle's \(o)"); continue }
                    let c = p.card
                    let bottom = s.size.height - 16 - inset
                    let crease = TourPolicy.crease(s.size)
                    let t = topic == .touch ? s.stream : s.union(topic)!
                    let lit = t.insetBy(dx: -4, dy: -4)
                    // Inside the margins, as tall as it wants or as the room allows.
                    if !(c.minX >= 16 - 0.001 && c.maxX <= s.size.width - 16 + 0.001 && c.minY >= 16 && c.maxY <= bottom + 0.001 && c.height <= h) {
                        check(false, "\(label): \(c) outside the margins"); continue
                    }
                    if let crease, c.maxY > crease || (p.tail?.edge == .down && c.maxY + 7 > crease) {
                        check(false, "\(label): \(c) crosses the crease"); continue
                    }
                    if let tail = p.tail {
                        if c.intersects(lit) { check(false, "\(label): a tail on a card over its targets"); continue }
                        if topic == .touch { check(false, "\(label): a tail on the picture's card"); continue }
                        if tail.x < c.minX + 28 - 0.001 || tail.x > c.maxX - 28 + 0.001 { check(false, "\(label): the tip off the straight edge"); continue }
                        if s.layout == L && (tail.edge != .up || c.minY != t.maxY + 12) { check(false, "\(label): a landscape tail not up from its place"); continue }
                        if s.layout != L && tail.edge == .down && (t.minY - c.maxY > 48 || t.minY < c.maxY) { check(false, "\(label): a portrait tail too far"); continue }
                        // Up, upright, only from a phone's card 12 pt under its targets.
                        if s.layout != L && tail.edge == .up && (s.layout != F || c.minY != t.maxY + 12) { check(false, "\(label): an upright tail up away from its place"); continue }
                    }
                    if topic != .touch {
                        // Never over its own targets while the room beside them holds the card,
                        // or any card (200 pt): the lit control stays in view at every text size.
                        let roomAbove: CGFloat = crease != nil ? .infinity : min(bottom, t.minY - 12) - 16
                        let roomBelow = bottom - (t.maxY + 12)
                        let room = s.layout == L ? roomBelow : s.layout == F ? max(roomAbove, roomBelow) : roomAbove
                        if c.intersects(lit) && (room >= 200 || h <= room) { check(false, "\(label): over its targets with \(room) pt beside them"); continue }
                        if p.coversTargets != c.intersects(lit) { check(false, "\(label): coversTargets \(p.coversTargets) for \(c)"); continue }
                    } else if p.coversTargets {
                        check(false, "\(label): the picture's card hides its ring"); continue
                    }
                    if topic != .touch && s.layout == L {
                        let room = bottom - (t.maxY + 12)
                        let holds = h <= room || room >= 200
                        // Under its targets with a tail up, as tall as its words or as the room.
                        if holds && (c.minY != t.maxY + 12 || c.height != min(h, room) || p.tail?.edge != .up) { check(false, "\(label): not under its targets: \(c)"); continue }
                        // Only a room too small for a card makes it grow toward the top, tail-less.
                        if !holds && (c.maxY != bottom || p.tail != nil) { check(false, "\(label): grew wrongly to \(c)"); continue }
                    }
                    if topic != .touch && s.layout != L {
                        let halfBottom = min((s.room ?? s.stream).maxY - 12, (crease ?? 10_000) - 16)
                        let roomAbove = min(bottom, max(16, t.minY - 12)) - 16
                        // A phone's card 12 pt under its targets, its tail up: only when it did not
                        // fit above them, and it fits under them or has the larger room there.
                        let under = s.layout == F && c.minY == t.maxY + 12
                        if under && (h <= roomAbove || p.tail?.edge != .up) { check(false, "\(label): under its targets while it fits above: \(c)"); continue }
                        // In the picture's half while it fits; past it only down to its targets' top,
                        // and without a crease.
                        if h <= halfBottom - 16 && c.maxY != halfBottom { check(false, "\(label): not at the picture's bottom"); continue }
                        if c.maxY > halfBottom + 0.001 && crease != nil { check(false, "\(label): past the picture's half with a crease"); continue }
                        // Grown: the halves' from the top margin, a phone's standing 12 pt over its targets.
                        let stands = s.layout == F && c.maxY == min(bottom, max(16, t.minY - 12))
                        if h > halfBottom - 16 && c.minY != 16 && !under && !stands { check(false, "\(label): grew, but not from the top"); continue }
                        if !p.coversTargets && !under && c.maxY > t.minY - 12 + 0.001 { check(false, "\(label): closer than 12 pt to its targets: \(c)"); continue }
                        // Only a phone goes under; the halves keep their cards above.
                        if s.layout == P && c.minY > t.minY { check(false, "\(label): the halves' card under its targets"); continue }
                    }
                    if abs(c.width - w) > 0.001 { check(false, "\(label): width \(c.width) not \(w)"); continue }
                    // The card draws its tail from the height it was laid out at: placed again at
                    // that height, it must land where it is, tail and all.
                    let again = place(s, topic, height: c.height, width: w, inset: inset)
                    if again != p { check(false, "\(label): placed again at \(c.height) it moves to \(again)"); continue }
                    check(true, "")
                }
            }
        }
    }
}
check(grid >= 400, "the grid covers \(grid) placements")

// MARK: - The iPhone Duo's real sizes, with its fold (iOS 27.1; docs/iphone-duo-plan.md)

// The stream screen's sizes on the iOS 27.1 simulator (the status bar hidden on the inner display held
// upright, shown sideways: 867 pt, its strip at the side; 951 if it were hidden there too; the cover
// less its camera's strip), and the fold as the device reports it there.
let bookSize = CGSize(width: 951, height: 669), uprightSize = CGSize(width: 669, height: 951)
let bookBand = CGRect(x: 455.5, y: 0, width: 40, height: 669), laptopBand = CGRect(x: 0, y: 455.5, width: 669, height: 40)
let bookInfo = FoldInfo.known(bookBand), laptopInfo = FoldInfo.known(laptopBand), flatInfo = FoldInfo.known(nil)
/// The halves split at `picture` and `controls` (DuoPosture.portraitSplit), the inner display's metrics.
func halvesModel(_ w: CGFloat, _ h: CGFloat, picture: CGFloat, controls: CGFloat) -> Screen {
    let (padTop, padSide, padBottom, gap, barH, bw, bh, thumbPad, capH): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) =
        (12, 14, 22, 10, 78, 64, 58, 10, 48)
    let barY = controls + padTop
    let settingsX = w - padSide - bw
    let desktopX = settingsX - (12 + bw)
    let aaX = settingsX - 2 * (12 + bw)
    let stripX = padSide + bw + 12
    let by = barY + (barH - bh) / 2
    let keysY = barY + barH + gap
    let padY = keysY + capH + gap
    let stream = CGRect(x: 8, y: 8, width: w - 16, height: picture - 16)
    return Screen(size: CGSize(width: w, height: h), layout: P, stream: stream, targets: [
        .stream: stream,
        .strip: CGRect(x: stripX, y: barY + thumbPad - 5, width: aaX - 12 - stripX, height: barH - (thumbPad - 5) - (thumbPad - 6)),
        .desktop: CGRect(x: desktopX, y: by, width: bw, height: bh),
        .settings: CGRect(x: settingsX, y: by, width: bw, height: bh),
        .keys: CGRect(x: padSide, y: keysY, width: w - 2 * padSide, height: capH),
        .trackpad: CGRect(x: padSide, y: padY, width: w - 2 * padSide, height: h - padBottom - padY)])
}
/// The landscape bar at 951 pt, and in the book pose its strip ending 12 pt short of the fold
/// (DuoPosture.bookBar: 343.5 pt; the right group keeps its size, 55.5 pt past the fold).
let flatLandscape = model(951, 669)
let bookScreen: Screen = {
    var targets = flatLandscape.targets
    targets[.strip] = CGRect(x: 100, y: 5, width: 343.5, height: 77)
    return Screen(size: bookSize, layout: L, stream: flatLandscape.stream, targets: targets)
}()
/// The book pose as this build draws it, the status bar's strip shown at the side (867 pt): the bar
/// at DuoPosture.bookBar's compact width and 7 pt gaps (Menus at 497, Aa 568, Keyboard 639, Desktop 710,
/// Settings 781), the strip ending 7 pt short of the fold (93 to 448.5); open flat sideways the bar as before.
let book867Size = CGSize(width: 867, height: 669)
let flatLandscape867 = model(867, 669)
let book867: Screen = {
    var targets = flatLandscape867.targets
    targets[.strip] = CGRect(x: 93, y: 5, width: 355.5, height: 77)
    targets[.desktop] = CGRect(x: 710, y: 10, width: 64, height: 66)
    targets[.settings] = CGRect(x: 781, y: 10, width: 64, height: 66)
    return Screen(size: book867Size, layout: L, stream: flatLandscape867.stream, targets: targets)
}()
let laptop = halvesModel(669, 951, picture: 455, controls: 496), flatUpright = halvesModel(669, 951, picture: 424, controls: 424)
let duoCover = phoneModel(382, 678), duoCoverSide = model(594, 466)
check(flatLandscape.stream == CGRect(x: 8, y: 94, width: 935, height: 567) && flatLandscape.targets[.desktop]!.minX == 785
      && flatLandscape.targets[.settings]!.minX == 863, "951×669 as the stream screen lays it out")
check(laptop.stream == CGRect(x: 8, y: 8, width: 653, height: 439) && laptop.targets[.keys]!.minY == 596 && laptop.targets[.trackpad]!.maxY == 929,
      "669×951 half-folded: the picture above the fold, the controls from 496")
func placeDuo(_ s: Screen, _ topic: TourTopic, height h: CGFloat, fold: FoldInfo, ax: Bool = false, inset: CGFloat = 0) -> TourPlacement {
    let w = TourPolicy.width(screen: s.size, layout: s.layout, accessibilityText: ax, fold: fold, targets: s.union(topic))
    return TourPolicy.place(card: CGSize(width: w, height: h), targets: s.union(topic), isStream: topic == .touch, screen: s.size,
                            layout: s.layout, stream: s.stream, bottomInset: inset, fold: fold)
}
func duoPinned(_ s: Screen, _ topic: TourTopic, _ h: CGFloat, _ fold: FoldInfo, _ expected: CGRect, tail: TourTail?, line: Int = #line) {
    let p = placeDuo(s, topic, height: h, fold: fold)
    check(p == TourPlacement(card: expected, tail: tail), "\(s.size) \(topic) h \(h): \(p.card) tail \(String(describing: p.tail)), expected \(expected) \(String(describing: tail))", line: line)
}
// The crease: the fold's real top upright, half-folded; none open flat; as before when unknown.
check(TourPolicy.crease(uprightSize) == 476, "669×951 inferred, as before: the middle, rounded")
check(TourPolicy.crease(uprightSize, laptopInfo) == 455.5, "the laptop pose: the fold's top")
check(TourPolicy.crease(uprightSize, flatInfo) == nil && TourPolicy.crease(bookSize, bookInfo) == nil && TourPolicy.crease(bookSize, flatInfo) == nil,
      "open flat, and the book pose: no crease across")
check(TourPolicy.crease(CGSize(width: 669, height: 869), .known(CGRect(x: 0, y: 373.5, width: 669, height: 40))) == 373.5, "the status bar shown")
// The width: a page holds it in the book pose.
check(TourPolicy.width(screen: bookSize, layout: L, accessibilityText: false, fold: bookInfo) == 360, "the book pose: 360")
check(TourPolicy.width(screen: bookSize, layout: L, accessibilityText: true, fold: bookInfo) == 439.5, "the book pose at accessibility sizes: a page's 439.5")
check(TourPolicy.width(screen: bookSize, layout: L, accessibilityText: true, fold: flatInfo) == 560
      && TourPolicy.width(screen: uprightSize, layout: P, accessibilityText: true, fold: laptopInfo) == 560, "open flat and upright: 560")
check(TourPolicy.width(screen: CGSize(width: 594, height: 466), layout: L, accessibilityText: false, fold: flatInfo) == 480, "the cover on its side: 480")
// With the status bar's strip (867 pt) the trailing page is 355.5: a card about Settings is that wide,
// beside it; one about the strip or the picture keeps the leading page's 360 (439.5 at accessibility
// sizes).
check(TourPolicy.width(screen: book867Size, layout: L, accessibilityText: false, fold: bookInfo, targets: book867.union(.settings)) == 355.5,
      "867, Settings: the trailing page's 355.5")
check(TourPolicy.width(screen: book867Size, layout: L, accessibilityText: true, fold: bookInfo, targets: book867.union(.settings)) == 355.5,
      "867, Settings, accessibility sizes: 355.5")
check(TourPolicy.width(screen: book867Size, layout: L, accessibilityText: false, fold: bookInfo, targets: book867.union(.bar)) == 360
      && TourPolicy.width(screen: book867Size, layout: L, accessibilityText: true, fold: bookInfo, targets: book867.union(.touch)) == 439.5,
      "867, the bar and the picture: the leading page")
check(TourPolicy.width(screen: book867Size, layout: L, accessibilityText: false, fold: bookInfo) == 360, "867, no targets yet: the wider page")
// The book pose: the picture's card on the leading page, against the fold; a bar card that would
// cross it goes onto the page its middle is on (the windows to Desktop: 100 to 851, the middle 475.5 on the
// fold's own middle, the leading page); one clear of it stays centred on its targets.
duoPinned(bookScreen, .touch, 262, bookInfo, CGRect(x: 95.5, y: 246.5, width: 360, height: 262), tail: nil)
duoPinned(bookScreen, .bar, 230, bookInfo, CGRect(x: 95.5, y: 94, width: 360, height: 230), tail: TourTail(edge: .up, x: 427.5))
duoPinned(bookScreen, .settings, 200, bookInfo, CGRect(x: 575, y: 88, width: 360, height: 200), tail: TourTail(edge: .up, x: 896))
// The book pose as drawn, 867 pt: the picture's card and the bar's on the leading page against the
// fold; Settings' on the trailing page, beside the button, with its tail at it (the review: at 360 pt
// it went to the far page, its tail clamped at the card's edge).
check(book867.targets[.strip]!.maxX == 448.5 && book867.targets[.settings]!.maxX == 845 && book867.stream == CGRect(x: 8, y: 94, width: 851, height: 567),
      "867×669 as the stream screen lays it out")
duoPinned(book867, .touch, 262, bookInfo, CGRect(x: 95.5, y: 246.5, width: 360, height: 262), tail: nil)
duoPinned(book867, .bar, 230, bookInfo, CGRect(x: 95.5, y: 94, width: 360, height: 230), tail: TourTail(edge: .up, x: 427.5))   // the windows to Desktop: the leading page
duoPinned(book867, .whatsNew, 200, bookInfo, CGRect(x: 495.5, y: 88, width: 355.5, height: 200), tail: TourTail(edge: .up, x: 813))   // What's New: as Settings
duoPinned(book867, .settings, 200, bookInfo, CGRect(x: 495.5, y: 88, width: 355.5, height: 200), tail: TourTail(edge: .up, x: 813))
duoPinned(flatLandscape867, .settings, 200, flatInfo, CGRect(x: 491, y: 88, width: 360, height: 200), tail: TourTail(edge: .up, x: 812))
// Open flat sideways: as before, across the middle.
duoPinned(flatLandscape, .touch, 262, flatInfo, CGRect(x: 295.5, y: 246.5, width: 360, height: 262), tail: nil)
check(placeDuo(flatLandscape, .bar, height: 230, fold: flatInfo) == placeDuo(flatLandscape, .bar, height: 230, fold: .inferred), "open flat: the fold changes nothing")
// The laptop pose: in the picture above the fold, never across it, no tail across it.
duoPinned(laptop, .touch, 262, laptopInfo, CGRect(x: 154.5, y: 96.5, width: 360, height: 262), tail: nil)
duoPinned(laptop, .laptop, 330, laptopInfo, CGRect(x: 154.5, y: 105, width: 360, height: 330), tail: nil)
duoPinned(laptop, .settings, 200, laptopInfo, CGRect(x: 293, y: 235, width: 360, height: 200), tail: nil)
duoPinned(laptop, .whatsNew, 330, laptopInfo, CGRect(x: 293, y: 105, width: 360, height: 330), tail: nil)   // What's New above the fold
duoPinned(laptop, .laptop, 600, laptopInfo, CGRect(x: 154.5, y: 16, width: 360, height: 419), tail: nil)   // never past the fold: scrolls
// Open flat upright: no crease, the pane at the picture's shape (16:10 here, 424 pt).
duoPinned(flatUpright, .laptop, 330, flatInfo, CGRect(x: 154.5, y: 74, width: 360, height: 330), tail: nil)
duoPinned(flatUpright, .touch, 600, flatInfo, CGRect(x: 154.5, y: 16, width: 360, height: 600), tail: nil)   // grows past the picture: no fold
duoPinned(flatUpright, .settings, 200, flatInfo, CGRect(x: 293, y: 204, width: 360, height: 200), tail: TourTail(edge: .down, x: 623))
// The cover: no fold; the phone's and the compact sideways placements, as before.
for topic in TourPolicy.steps(F, voiceOver: false) {
    check(placeDuo(duoCover, topic, height: 230, fold: flatInfo) == placeDuo(duoCover, topic, height: 230, fold: .inferred), "the cover upright, \(topic)")
}
for topic in TourPolicy.steps(L, voiceOver: false) {
    check(placeDuo(duoCoverSide, topic, height: 230, fold: flatInfo) == placeDuo(duoCoverSide, topic, height: 230, fold: .inferred), "the cover on its side, \(topic)")
}
// Every card at every height and text size: the book pose's on one page, the laptop pose's above
// the fold; within the margins; a tail only on the card's straight edge.
var duoGrid = 0
for (s, fold) in [(bookScreen, bookInfo), (book867, bookInfo), (laptop, laptopInfo), (flatLandscape, flatInfo), (flatLandscape867, flatInfo),
                  (flatUpright, flatInfo), (duoCover, flatInfo), (duoCoverSide, flatInfo)] {
    for ax in [false, true] {
        for topic in TourPolicy.steps(s.layout, voiceOver: false) + [.whatsNew] {
            for h in stride(from: CGFloat(80), through: 1000, by: 40) {
                for inset: CGFloat in [0, 34] {
                    duoGrid += 1
                    let p = placeDuo(s, topic, height: h, fold: fold, ax: ax, inset: inset)
                    let c = p.card
                    let label = "\(s.size) \(fold) \(topic) ax \(ax) h \(h) inset \(inset)"
                    check(c.minX >= 16 - 0.001 && c.maxX <= s.size.width - 16 + 0.001 && c.minY >= 16 - 0.001
                          && c.maxY <= s.size.height - 16 - inset + 0.001, "\(label): within the margins, \(c)")
                    if let band = fold.verticalBand {
                        check(c.maxX <= band.minX + 0.001 || c.minX >= band.maxX - 0.001, "\(label): on one page, \(c)")
                        // On the page its targets are on (the picture's: the leading one).
                        if let t = s.union(topic), topic != .touch {
                            check(t.midX <= band.midX ? c.maxX <= band.minX + 0.001 : c.minX >= band.maxX - 0.001, "\(label): beside its targets, \(c)")
                        }
                    }
                    if let band = fold.horizontalBand, !p.coversTargets {
                        check(c.maxY <= band.minY - 16 + 0.001, "\(label): above the fold, \(c)")
                        if let tail = p.tail { check(tail.edge != .down || c.maxY + 7 <= band.minY, "\(label): a tail across the fold") }
                    }
                    if let tail = p.tail { check(tail.x >= c.minX + 28 - 0.001 && tail.x <= c.maxX - 28 + 0.001, "\(label): the tip on the straight edge") }
                    check(placeDuo(s, topic, height: c.height, fold: fold, ax: ax, inset: inset) == p, "\(label): placed again where it is")
                }
            }
        }
    }
}
check(duoGrid == 3360, "the Duo's grid: \(duoGrid) placements (five screens of three steps and What's New sideways, three of four and What's New upright)")

// MARK: - The words

/// Every feature there (a Mac with menus, three stops with the Virtual Desktop the last and its switch on, Full
/// Screen, an iPhone's two switches offered and off), none of it (an older Mac, Hold, Then Drag off, one screen,
/// Split View, an iPad), and every combination (1,296).
let allOn = TourFeatures(menus: true, holdThenDrag: true, desktopStops: 3, virtualDesktopStop: true, virtualDesktop: true, fullScreen: true,
                         arrowKeys: false, hideThumbnails: false)
let allOff = TourFeatures(menus: false, holdThenDrag: false, desktopStops: 1, virtualDesktopStop: false, virtualDesktop: nil, fullScreen: false,
                          arrowKeys: nil, hideThumbnails: nil)
let everyFeatures: [TourFeatures] = {
    var out: [TourFeatures] = []
    for menus in [false, true] { for hold in [false, true] { for stops in [1, 2, 3] { for last in [false, true] {
        for vd in [nil, false, true] as [Bool?] { for full in [false, true] { for arrows in [nil, false, true] as [Bool?] {
            for tuck in [nil, false, true] as [Bool?] {
                out.append(TourFeatures(menus: menus, holdThenDrag: hold, desktopStops: stops, virtualDesktopStop: last, virtualDesktop: vd,
                                        fullScreen: full, arrowKeys: arrows, hideThumbnails: tuck))
            }
        } } } } } } }
    return out
}()
check(Set(everyFeatures.map { "\($0)" }).count == 1296, "the 1,296 combinations differ")
/// Everything there as an iPhone has it (its two switches offered, off) and as an iPad has it (not offered).
let iPhoneOn = allOn
let iPadOn: TourFeatures = { var f = allOn; f.arrowKeys = nil; f.hideThumbnails = nil; return f }()
check(allOn.trackpadMode == false && !allOn.holdToLock && allOn.appIcon && allOn.virtualDesktopApps == nil && !allOn.files,
      "Direct Touch, Hold to Lock off, App Icon offered, no Apps switch heard of and no files unless said")
/// …and the Mac's Open Apps on the Virtual Desktop on, files offered: everything What's New can name.
let newOn: TourFeatures = { var f = allOn; f.virtualDesktopApps = true; f.files = true; return f }()
let newPadOn: TourFeatures = { var f = iPadOn; f.virtualDesktopApps = true; f.files = true; return f }()
let defaults = TourFeatures(menus: true)
check(defaults.holdThenDrag && defaults.desktopStops == 1 && !defaults.virtualDesktopStop && defaults.virtualDesktop == nil && defaults.fullScreen
      && defaults.arrowKeys == nil && defaults.hideThumbnails == nil, "unless said: Hold, Then Drag on (Noah, 2026-11-20), one screen, a Mac without the Virtual Desktop, Full Screen, an iPad")
func with(_ base: TourFeatures = allOn, _ change: (inout TourFeatures) -> Void) -> TourFeatures {
    var f = base
    change(&f)
    return f
}
func words(_ t: TourTopic, _ layout: TourLayout, mac: String = "Mac mini", device: String = "iPad", voiceOver: Bool = false,
           first: Bool = false, onItsSide: Bool = false, thumbnails: Bool = true, features: TourFeatures = allOn) -> TourCopy {
    TourPolicy.copy(t, layout, mac: mac, device: device, voiceOver: voiceOver, firstOfRun: first, keysOnItsSide: onItsSide,
                    thumbnails: thumbnails, features: features)
}
func texts(_ c: TourCopy) -> [String] { c.rows.map(\.text) }
func count(_ s: String) -> Int { s.split(whereSeparator: { $0 == " " || $0 == "\u{00A0}" }).count }   // a no-break space parts words too: four arrows are four

// Every row of every card (docs/first-run-walkthrough-plan.md, "The tour, sleeker, for 0.7"), for Mac mini and
// an iPad unless said.
let T1 = "Tap to click, touch and hold to right-click."
let T2drag = "Drag to scroll, or hold, then drag to move a window or select text.", T2 = "Drag to scroll."
let T3 = "Pinch to zoom in, up to 5×.", T4 = "Apple Pencil works as a mouse."
let B1 = "Touch and hold a window to close, minimize or move it."
let B1VO = "Each window has actions: close, minimize, full screen, and move left or right. Swipe up or down to hear them."
let B1Apps = "Apps lists the apps on Mac mini: tap an open one again for its next window."
let B1AppsVO = "Apps lists the apps on Mac mini. Choose an open one again for its next window."
let B2 = "Menus has the menu bar of the app you’re using."
let B3one = "Desktop shows Mac mini’s whole screen."
let B3steps = "Desktop shows Mac mini’s screens: tap it again for the next one."
let B3virtual = "Desktop shows Mac mini’s screens, the Virtual Desktop last: tap it again for the next."
let B3stepsVO = "Desktop shows Mac mini’s screens: choose it again for the next one."
let B3virtualVO = "Desktop shows Mac mini’s screens, the Virtual Desktop last: choose it again for the next."
let B3virtualFirst = "Desktop shows Mac mini’s screens, the Virtual Desktop first: tap it again for the next."
let G1 = "Full Screen hides Sill’s controls. Swipe in from the left edge to bring them back."
let G1VO = "Full Screen hides Sill’s controls. The Show Controls action, or the escape gesture, brings them back."
let G2 = "Disconnect is at the bottom of Settings.", G3 = "Take the Tour and What’s New are in About and Help."
let G4 = "Hold your iPad upright for a trackpad and keys."
let K1 = "cmd, opt, ctrl and shift stay on for the next key or click: tap cmd, then C, to copy."
let K1VO = "cmd, opt, ctrl and shift stay on for the next key: cmd, then C, copies."
let K2 = "Tap with two fingers on the trackpad to right-click.", K3 = "Touch and hold the trackpad, then drag, to move a window or select text."
let ARROWS = "←\u{00A0}↓\u{00A0}↑\u{00A0}→"   // one word that never breaks: no-break spaces, so the last arrow never wraps alone
let K4off = "Arrow Keys, in Settings, adds \(ARROWS) to this row.", K4on = "Arrow Keys is on: swipe this row for \(ARROWS)."
let W1on = "Virtual Desktop makes this iPad another screen for Mac mini. Tap Desktop to reach it."
let W1onVO = "Virtual Desktop makes this iPad another screen for Mac mini: Desktop reaches it."
let W1apps = "Virtual Desktop makes this iPad another screen for Mac mini. Tap Desktop to reach it; apps open there."
let W1appsVO = "Virtual Desktop makes this iPad another screen for Mac mini: Desktop reaches it, and apps open there."
let W1bring = "Virtual Desktop makes this iPad another screen for Mac mini. Tap Desktop to reach it; windows you pick come there."
let W1bringVO = "Virtual Desktop makes this iPad another screen for Mac mini: Desktop reaches it, and windows you pick come there."
let W1off = "Virtual Desktop, in Settings, makes this iPad another screen for Mac mini."
let W1none = "Virtual Desktop: update Sill on Mac mini to make this iPad another screen for it."
let W3pad = "Touch Mode is Trackpad: the picture works as Mac mini’s trackpad."
let W3direct = "Touch Mode, in Settings: choose Trackpad to use the picture as Mac mini’s trackpad."
let W4on = "Hold to Lock Modifiers is on: hold cmd, opt, ctrl or shift a second to keep it on."
let W4off = "Hold to Lock Modifiers, in Settings: hold cmd, opt, ctrl or shift a second to keep it on."
let W4onVO = "Hold to Lock Modifiers is on: Command, Option, Control or Shift can lock with their Lock until released action."
let W4offVO = "Hold to Lock Modifiers, in Settings, lets Command, Option, Control or Shift lock until released."
let W5icon = "App Icon, in Settings, changes Sill’s icon on this iPad."
let W6rec = "Start Recording, in Settings, records the picture to Files › Sill Recordings."
let W7files = "Send Files and Send Photos, in Settings, send them to Mac mini."
let W8dark = "Darken Mac mini’s screen while you use it: Sill on Mac mini, Settings › Devices."
func onIPhone(_ s: String) -> String { s.replacingOccurrences(of: "this iPad", with: "this iPhone").replacingOccurrences(of: "your iPad", with: "your iPhone") }

// The names are the screens' own: each switch's title as Settings writes it, Full Screen's words as its row and
// its hint say them, the Virtual Desktop's as StreamProtocol names it.
check(TouchHold.title == "Hold, Then Drag" && PhoneKeyRow.Copy.title == "Arrow Keys" && PhoneKeyboardLift.Copy.title == "Hide Thumbnails While Typing"
      && FullScreenPolicy.Copy.rowTitle == "Full Screen" && VirtualDesktopWords.name == "Virtual Desktop",
      "the switches' titles as Settings writes them")
check(FullScreenPolicy.Copy.hintLine == "Swipe in from the left edge to bring them back." && FullScreenPolicy.Copy.action == "Show Controls",
      "Full Screen's way back, as its hint and its VoiceOver action say it")

// The picture's card: the gestures, the hold's drag after the scroll while Hold, Then Drag is on, the pinch, and the
// Pencil on an iPad.
let touchPad = words(.touch, L, first: true)
check(touchPad.title == "Tap, Hold, Drag and Pinch" && touchPad.subtitle == "What you do here happens on Mac mini.", "touch: title and subtitle")
check(texts(touchPad) == [T1, T2drag, T3, T4], "touch on iPad: \(texts(touchPad))")
check(touchPad.rows.map(\.symbol) == ["hand.tap", "hand.draw", "plus.magnifyingglass", "applepencil"], "touch's symbols")
check(touchPad.rows[0].spans == [TourSpan(text: "Tap", strong: true), TourSpan(text: " to click, ", strong: false),
                                 TourSpan(text: "touch and hold", strong: true), TourSpan(text: " to right-click.", strong: false)], "the gestures' names semibold")
check(touchPad.rows[1].spans.filter(\.strong).map(\.text) == ["Drag", "hold, then drag"], "the drag's two names")
check(touchPad.hint == "The picture of Mac mini fills the screen below the bar.", "touch's hint sideways")
check(words(.touch, P).hint == "The picture of Mac mini fills the top half of the screen." && words(.touch, F).hint == "The picture of Mac mini is at the top of the screen.",
      "touch's hint upright and on a phone")
check(texts(words(.touch, L, device: "iPhone")) == [T1, T2drag, T3], "no Pencil row on iPhone")
check(texts(words(.touch, L, features: with { $0.holdThenDrag = false })) == [T1, T2, T3, T4], "Hold, Then Drag off: the scroll alone")
check(words(.touch, L, mac: "").subtitle == "What you do here happens on your Mac." && words(.touch, P, mac: "").hint == "The picture of your Mac fills the top half of the screen.",
      "the “your Mac” fallback")
// Pinch's Zoom on ‹Mac› (PinchRouting, PR #261; set-070-b brings it to this tour): the pinch row says what a pinch does
// there, and with Rotate on ‹Mac› a turn too; Rotate alone, or a Mac that cannot take the pinch (StreamScreen.withPinch
// passes neither), keeps the picture's row. Not in everyFeatures: the row is the only thing they change.
let T3mac = "Pinch to zoom what’s under your fingers on Mac mini, as its trackpad would."
let T3turn = "Pinch or turn two fingers to zoom or rotate what’s under them on Mac mini, as its trackpad would."
check(!allOn.pinchOnMac && !allOn.rotateOnMac && !allOff.pinchOnMac && !allOff.rotateOnMac, "Zoom Picture and Rotate off unless chosen")
check(texts(words(.touch, L, features: with { $0.pinchOnMac = true })) == [T1, T2drag, T3mac, T4], "Zoom on Mac: \(texts(words(.touch, L, features: with { $0.pinchOnMac = true })))")
let turnCard = words(.touch, L, features: with { $0.pinchOnMac = true; $0.rotateOnMac = true })
check(texts(turnCard) == [T1, T2drag, T3turn, T4], "Zoom on Mac and Rotate on Mac: \(texts(turnCard))")
check(turnCard.rows[2].symbol == "plus.magnifyingglass" && turnCard.rows[2].spans.filter(\.strong).map(\.text) == ["Pinch", "turn two fingers"],
      "the turn's row: its symbol, the gestures semibold: \(turnCard.rows[2].spans)")
check(texts(words(.touch, L, features: with { $0.rotateOnMac = true })) == [T1, T2drag, T3, T4], "Rotate on Mac alone: the picture's pinch row")
check(texts(words(.touch, P, mac: "Studio", features: with { $0.pinchOnMac = true }))[2] == "Pinch to zoom what’s under your fingers on Studio, as its trackpad would.",
      "the Mac's name in the Mac's pinch row")
check(texts(words(.touch, F, device: "iPhone", features: with(allOff) { $0.pinchOnMac = true; $0.rotateOnMac = true })) == [T1, T2, T3turn],
      "Zoom and Rotate on Mac on an iPhone with nothing else: three rows")
check(words(.touch, L, features: with { $0.pinchOnMac = true }).title == touchPad.title && count(T3turn) <= 20, "the same card; the turn's row within the 20 words")
// Trackpad mode (TouchMode, #178; set A's card for the old tour at 7a9417cb, here in four rows): the picture is a
// trackpad, so its card says what the trackpad does there; no pinch (it zooms nothing while the trackpad covers the
// picture); on an iPad the Pencil still clicks and drags where it touches (TouchMode.taker). Direct touch's subtitle
// and each layout's hint. Under VoiceOver there is no picture's step at all.
let R1 = "Drag to move the pointer, tap to click where it is.", R2 = "Tap with two fingers to right-click, drag with two fingers to scroll."
let R3 = "Touch and hold, then drag, to move a window or select text.", R5 = "Apple Pencil still clicks and drags where it touches."
let trackpadMode = with { $0.trackpadMode = true }
let touchTrackpad = words(.touch, L, first: true, features: trackpadMode)
check(touchTrackpad.title == "The Picture Is a Trackpad" && touchTrackpad.subtitle == "What you do here happens on Mac mini.", "trackpad mode: title and subtitle")
check(texts(touchTrackpad) == [R1, R2, R3, R5], "trackpad mode on an iPad: \(texts(touchTrackpad))")
check(touchTrackpad.rows.map(\.symbol) == ["hand.point.up.left", "hand.tap", "hand.draw", "applepencil"], "trackpad mode's symbols: \(touchTrackpad.rows.map(\.symbol))")
check(touchTrackpad.rows.map { $0.spans.filter(\.strong).map(\.text) }
      == [["Drag", "tap"], ["Tap with two fingers", "drag with two fingers"], ["Touch and hold", "then drag"], ["Apple Pencil"]],
      "trackpad mode: each gesture's words semibold")
check(texts(words(.touch, P, device: "iPhone", features: trackpadMode)) == [R1, R2, R3] && texts(words(.touch, F, device: "iPhone", features: trackpadMode)) == [R1, R2, R3],
      "trackpad mode on an iPhone: no Pencil row")
check(texts(words(.touch, P, features: trackpadMode)) == [R1, R2, R3, R5], "trackpad mode on an iPad upright: the same card")
check(touchTrackpad.hint == touchPad.hint && words(.touch, P, features: trackpadMode).hint == words(.touch, P).hint
      && words(.touch, F, device: "iPhone", features: trackpadMode).hint == words(.touch, F, device: "iPhone").hint, "trackpad mode: each layout's own hint")
check(words(.touch, L, mac: "", features: trackpadMode).subtitle == "What you do here happens on your Mac.", "trackpad mode: the “your Mac” fallback")
check(allOn.trackpadMode == false && words(.touch, L, features: with { $0.trackpadMode = nil }) == words(.touch, L), "Direct Touch unless Trackpad is chosen; not offered, direct touch's card")
check(TourPolicy.trackpadCardTitle == "The Picture Is a Trackpad", "the card's title")
// Native Touch: only what is true there. The app decides what a finger does, a pinch is the app's and zooms no picture.
let nativeOn = with { $0.nativeTouch = true }, touchNative = words(.touch, L, first: true, features: nativeOn)
let N1 = "Tap and drag as on a touchscreen: the app decides what they do.", N2 = "Pinch goes to the app and doesn’t zoom the picture."
let N3 = "Some apps don’t act on touches. For those, choose Direct Touch in Settings."
check(touchNative.badge == "Experimental" && [L, P, F].allSatisfy { words(.touch, $0, device: "iPhone", features: nativeOn).badge == "Experimental" }, "Native Touch's card is marked")
check(words(.touch, L).badge == nil && words(.touch, L, features: with(nativeOn) { $0.trackpadMode = true }).badge == nil
      && words(.bar, L, features: nativeOn).badge == nil && words(.whatsNew, L, features: nativeOn).badge == nil, "no other card is")
check(TourPolicy.spokenTitle(touchNative, index: 0, count: 4) == "The Picture Is a Touchscreen, Experimental, step 1 of 4", "VoiceOver hears the badge")
check(!allOn.nativeTouch && !allOff.nativeTouch, "Native Touch only where it acts")
check(touchNative.title == "The Picture Is a Touchscreen" && touchNative.subtitle == touchPad.subtitle && texts(touchNative) == [N1, N2, N3, T4], "Native Touch's card on an iPad: \(texts(touchNative))")
check(texts(words(.touch, F, device: "iPhone", features: nativeOn)) == [N1, N2, N3] && texts(words(.touch, P, device: "iPhone", features: nativeOn)) == [N1, N2, N3], "on an iPhone: no Pencil")
check(!texts(touchNative).contains { $0.contains("right-click") || $0.contains("click,") || $0.contains("5×") }, "Native Touch promises no right-click and no zoom of the picture")
check([L, P].allSatisfy { words(.touch, $0, features: nativeOn).hint == words(.touch, $0).hint }, "each layout's own hint")
check(words(.touch, L, features: with(nativeOn) { $0.pinchOnMac = true; $0.rotateOnMac = true; $0.holdThenDrag = false }) == words(.touch, L, features: nativeOn), "Pinch's and Hold's switches change nothing there")
check(words(.touch, L, features: with(nativeOn) { $0.trackpadMode = true }).title == TourPolicy.trackpadCardTitle, "Trackpad chosen is Trackpad")
check(words(.settings, L, features: nativeOn) == words(.settings, L) && words(.bar, L, features: nativeOn) == words(.bar, L), "the other cards as they were")
check([N1, N2, N3].allSatisfy { count($0) <= 20 }, "Native Touch's rows within the 20 words")
for f in everyFeatures {
    let pad = with(f) { $0.trackpadMode = true; $0.pinchOnMac = true; $0.rotateOnMac = true }
    for (layout, device) in [(L, "iPad"), (P, "iPad"), (L, "iPhone"), (F, "iPhone")] {
        let rows = words(.touch, layout, device: device, features: pad).rows
        check(rows.map(\.text) == [R1, R2, R3] + (device == "iPad" ? [R5] : []), "trackpad mode: the same rows whatever else is on: \(layout) \(device) \(f)")
        check(!rows.contains { $0.symbol == "plus.magnifyingglass" } && rows.count <= 4, "trackpad mode: no pinch, four rows at most: \(layout) \(device) \(f)")
        for step in TourPolicy.steps(layout, voiceOver: false) where step != .touch {
            check(words(step, layout, device: device, features: pad) == words(step, layout, device: device, features: with(pad) { $0.trackpadMode = false }),
                  "no other basic changes with Trackpad mode: \(step) \(layout) \(device) \(f)")
        }
    }
}
for f in everyFeatures {
    for layout in [L, P, F] {
        for device in ["iPad", "iPhone"] {
            let label = "\(layout) \(device) \(f)"
            let c = words(.touch, layout, device: device, first: true, features: f)
            check(texts(c) == [T1, f.holdThenDrag ? T2drag : T2, T3] + (device == "iPad" ? [T4] : []), "the picture's card follows Hold, Then Drag and the device alone: \(label)")
            // Nothing else on any card changes with Hold, Then Drag, but What's New's row of it.
            let off = with(f) { $0.holdThenDrag = !f.holdThenDrag }
            for voiceOver in [false, true] {
                for step in TourPolicy.steps(layout, voiceOver: voiceOver) where step != .touch {
                    check(words(step, layout, device: device, voiceOver: voiceOver, first: true, features: f)
                          == words(step, layout, device: device, voiceOver: voiceOver, first: true, features: off),
                          "no other basic changes with Hold, Then Drag: \(step) vo \(voiceOver) \(label)")
                }
            }
        }
    }
}

// The bar's card: the windows (Apps with Larger Picture's), Menus while it shows, Desktop by the Mac's stops.
let barL = words(.bar, L)
check(barL.title == "Windows and Desktop" && barL.subtitle == nil, "bar: title, no subtitle")
check(texts(barL) == [B1, B2, B3virtual], "bar sideways: \(texts(barL))")
check(barL.rows.map(\.symbol) == ["hand.point.up.left", "filemenu.and.selection", "desktopcomputer"], "bar's symbols")
check(texts(words(.bar, L, features: with { $0.desktopStops = 1; $0.virtualDesktopStop = false })) == [B1, B2, B3one], "one screen: Desktop shows it")
check(texts(words(.bar, L, features: with { $0.virtualDesktopStop = false })) == [B1, B2, B3steps], "three screens: a tap steps")
check(texts(words(.bar, L, features: with { $0.desktopStops = 1 })) == [B1, B2, B3one], "the Virtual Desktop's stop needs two stops or more")
check(!allOn.virtualDesktopFirst && texts(words(.bar, L, features: with { $0.virtualDesktopFirst = true })) == [B1, B2, B3virtualFirst]
      && count(B3virtualFirst) == count(B3virtual), "Start on the Virtual Desktop on: it is the first, in as many words")
check(texts(words(.bar, L, features: with { $0.menus = false })) == [B1, B3virtual], "no Menus button on screen: no Menus row")
check(texts(words(.bar, P)) == [B1, B2, B3virtual] && texts(words(.bar, F, device: "iPhone")) == [B1, B2, B3virtual], "the same in the halves and on a phone")
check(barL.hint == "In the bar at the top, from the windows to Desktop." && words(.bar, P).hint == "In the bar below the picture, from the windows to Desktop.", "bar's hints")
check(words(.bar, F).hint == "Under the picture: Desktop in the first row, the windows and Menus in the second."
      && words(.bar, F, features: with { $0.menus = false }).hint == "Under the picture: Desktop in the first row, the windows in the second.", "a phone's bar hints")
let barLarger = words(.bar, F, device: "iPhone", thumbnails: false)
check(texts(barLarger) == [B1Apps, B2, B3virtual] && barLarger.rows[0].symbol == "magnifyingglass"
      && barLarger.rows[0].spans.first == TourSpan(text: "Apps", strong: true), "Larger Picture's bar card: Apps for the windows")
check(barLarger.hint == "Under the picture, in the row of buttons: Apps, Menus and Desktop."
      && words(.bar, F, thumbnails: false, features: with { $0.menus = false }).hint == "Under the picture, in the row of buttons: Apps and Desktop.",
      "Larger Picture's bar hints")
check(texts(words(.bar, F, device: "iPhone", voiceOver: true, thumbnails: false)) == [B1AppsVO, B2, B3virtualVO], "Larger Picture's bar card under VoiceOver")
check(texts(words(.bar, L, voiceOver: true)) == [B1VO, B2, B3virtualVO]
      && texts(words(.bar, P, voiceOver: true, features: with { $0.virtualDesktopStop = false })) == [B1VO, B2, B3stepsVO], "bar under VoiceOver")
check(texts(words(.bar, L, mac: "Studio", features: with { $0.desktopStops = 1 })).last == "Desktop shows Studio’s whole screen.", "the Mac's name in Desktop's row")
check([L, P].allSatisfy { layout in TourTopic.allCases.allSatisfy { words($0, layout, thumbnails: false) == words($0, layout) } },
      "no thumbnails changes no words sideways or in the halves")
for f in everyFeatures {
    let bar = words(.bar, L, features: f)
    let desktop = f.desktopStops < 2 ? B3one : f.virtualDesktopStop ? B3virtual : B3steps
    check(texts(bar) == [B1] + (f.menus ? [B2] : []) + [desktop] && bar.title == "Windows and Desktop", "the bar card follows the Menus button and the stops: \(f)")
    check(texts(words(.bar, F, device: "iPhone", features: f)) == texts(bar) && texts(words(.bar, P, features: f)) == texts(bar), "…in every layout: \(f)")
}

// Settings: Full Screen while it can hide the controls here, Disconnect, the tour's two rows; sideways, the upright row.
let settingsL = words(.settings, L)
check(settingsL.title == "Settings" && settingsL.subtitle == "Everyday settings, then menus." && settingsL.hint == "The last button in the bar.",
      "settings: title, subtitle (the first screen, then the menus), hint")
check(texts(settingsL) == [G1, G2, G3, G4], "settings sideways on iPad: \(texts(settingsL))")
check(settingsL.rows.map(\.symbol) == ["arrow.up.left.and.arrow.down.right", "xmark.circle", "questionmark.circle", "ipad"], "settings' symbols on iPad")
check(settingsL.rows[2].spans.filter(\.strong).map(\.text) == [TourPolicy.takeTourTitle, TourPolicy.whatsNewTitle], "the tour's rows by their names")
check(texts(words(.settings, P)) == [G1, G2, G3] && texts(words(.settings, F, device: "iPhone")) == [G1, G2, G3], "no upright row when upright")
check(texts(words(.settings, L, features: with { $0.fullScreen = false })) == [G2, G3, G4], "Split View, Slide Over: no Full Screen row")
check(texts(words(.settings, L, voiceOver: true)) == [G1VO, G2, G3, G4], "under VoiceOver: VoiceOver's way back")
check(texts(words(.settings, L, device: "iPhone")).last == "Hold your iPhone upright for a trackpad and keys."
      && words(.settings, L, device: "iPhone").rows.last?.symbol == "iphone", "the upright row on iPhone")
check(TourPolicy.copy(.settings, L, mac: "Mac mini", device: "iPhone", voiceOver: false, firstOfRun: false, deviceSymbol: "iphone.gen2", features: allOn).rows.last?.symbol == "iphone.gen2",
      "and that row's picture is this device's own")
check(words(.settings, F, device: "iPhone").hint == "The last button in the row under the picture." && words(.settings, F, device: "iPhone").subtitle == "Everyday settings, then menus.",
      "a phone's settings card")
for f in everyFeatures {
    check(texts(words(.settings, L, features: f)) == (f.fullScreen ? [G1] : []) + [G2, G3, G4], "the Settings card follows Full Screen alone: \(f)")
}

// The laptop half's card.
let laptopFirst = words(.laptop, P, first: true)
check(laptopFirst.title == "Keys and Trackpad" && laptopFirst.subtitle == "Upright, Sill adds keys and a trackpad.", "laptop as a run's first card")
check(words(.laptop, P, first: false).subtitle == nil, "laptop's subtitle only as a run's first")
check(texts(laptopFirst) == [K1, K2, K3], "laptop: \(texts(laptopFirst))")
check(laptopFirst.rows[0].spoken == "Command, Option, Control and Shift stay on for the next key or click: tap Command, then C, to copy.", "the caps spoken by name")
check(laptopFirst.rows[2].spans.filter(\.strong).map(\.text) == ["Touch and hold", "then drag"], "two names in the drag row")
check(laptopFirst.rows.map(\.symbol) == ["command", "cursorarrow.click.2", "hand.draw"], "laptop's symbols")
check(laptopFirst.hint == "Below the bar: the row of keys, then the trackpad.", "laptop's hint")
let laptopPhone = words(.laptop, F, device: "iPhone", first: true)
check(texts(laptopPhone) == [K1, K2, K3, K4off] && laptopPhone.rows.last?.symbol == "arrowkeys", "a phone's laptop card: Arrow Keys last: \(texts(laptopPhone))")
check(laptopPhone.rows.last?.spoken == "Arrow Keys, in Settings, adds the arrow keys to this row.", "the arrows read as words")
check(texts(words(.laptop, F, device: "iPhone", features: with { $0.arrowKeys = true })).last == K4on
      && words(.laptop, F, device: "iPhone", features: with { $0.arrowKeys = true }).rows.last?.spoken == "Arrow Keys is on: swipe this row for the arrow keys.",
      "Arrow Keys on: where they are")
check(laptopPhone.hint == "Under the windows: the row of keys, then the trackpad." && words(.laptop, F, first: true, thumbnails: false).hint == "Under the buttons: the row of keys, then the trackpad.",
      "a phone's laptop hints")
check(words(.laptop, F, device: "iPhone", voiceOver: true, first: true).rows.map(\.spoken)
      == ["Command, Option, Control and Shift stay on for the next key: Command, then C, copies.", "Arrow Keys, in Settings, adds the arrow keys to this row."],
      "a phone's laptop card under VoiceOver")
check(words(.laptop, F, device: "iPhone", voiceOver: true, features: with { $0.arrowKeys = true }).rows.last?.spoken == "Arrow Keys is on: the arrow keys follow shift in this row.",
      "Arrow Keys on, under VoiceOver: no swipe")
check(texts(words(.laptop, P, voiceOver: true, first: true)) == [K1VO], "the halves under VoiceOver: the caps alone")
for f in everyFeatures {
    check(texts(words(.laptop, F, device: "iPhone", first: true, features: f)) == [K1, K2, K3] + (f.arrowKeys.map { [$0 ? K4on : K4off] } ?? []),
          "Arrow Keys' row where it is offered: \(f)")
    check(texts(words(.laptop, P, first: true, features: f)) == [K1, K2, K3], "never in the halves: \(f)")
}
// The iPhone Duo open: its keys and trackpad come with the device on its side (the laptop pose, open
// flat upright), so the words say so where an iPhone's and the Duo's cover's say upright.
let duoSettings = words(.settings, L, device: "iPhone", onItsSide: true)
check(texts(duoSettings).last == "Turn your iPhone on its side for a trackpad and keys." && duoSettings.rows.last?.symbol == "iphone"
      && duoSettings.rows.last?.spans.first == TourSpan(text: "Turn your iPhone on its side", strong: true), "the Duo's inner display sideways")
check(texts(duoSettings).dropLast() == texts(words(.settings, L, device: "iPhone")).dropLast(), "the Duo: the other rows as before")
check(words(.laptop, P, device: "iPhone", first: true, onItsSide: true).subtitle == "On its side, Sill adds keys and a trackpad.", "the Duo's laptop card")
check(words(.laptop, P, device: "iPhone", first: false, onItsSide: true).subtitle == nil, "…only as a run's first")
for t in [TourTopic.touch, .bar, .whatsNew] {
    for layout in [L, P] { check(words(t, layout, onItsSide: true) == words(t, layout), "\(t) \(layout): the same words on the Duo") }
}

// What's New in Sill 0.7 (tour-pass, 2026-12-08: five rows at most, Noah's word): the Virtual Desktop with its
// apps, Touch Mode (sighted), Hold to Lock Modifiers, App Icon, then set B's Start Recording and Send
// Files where those leave room, and darkening the Mac's screen last; the Settings button lit.
let newPad = words(.whatsNew, L, features: newPadOn)
check(newPad.title == "What’s New in Sill 0.7" && newPad.subtitle == nil && newPad.hint == "The last button in the bar." && TourPolicy.whatsNewRelease == "0.7",
      "What's New: title, no subtitle, the Settings button's hint")
check(texts(newPad) == [W1apps, W3direct, W4off, W5icon, W8dark], "What's New on an iPad: \(texts(newPad))")
check(newPad.rows.map(\.symbol) == ["rectangle.dashed", "hand.point.up.left", "lock.fill", "app.badge", "eye.slash"], "What's New's symbols")
check(newPad.rows.map { $0.spans.filter(\.strong).map(\.text) }
      == [["Virtual Desktop", "Desktop"], ["Touch Mode"], ["Hold to Lock Modifiers"], ["App Icon"], ["Darken"]],
      "What's New names each feature as its screen does")
check(newPad.rows[2].spoken == "Hold to Lock Modifiers, in Settings: hold Command, Option, Control or Shift a second to keep it on.", "the caps read by name")
let newPhone = words(.whatsNew, F, device: "iPhone", features: newOn)
check(texts(newPhone) == [W1apps, W3direct, W4off, W5icon, W8dark].map(onIPhone), "What's New on an iPhone: the same five: \(texts(newPhone))")
check(newPhone.hint == "The last button in the row under the picture.", "…the Settings button's place on a phone")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.trackpadMode = true; $0.holdToLock = true }))
      == [W1apps, W3pad, W4on, W5icon, W8dark], "Trackpad and Hold to Lock on: how they show")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.virtualDesktopApps = false })).first == W1on
      && texts(words(.whatsNew, L, features: with(newPadOn) { $0.virtualDesktopApps = nil })).first == W1on, "the Apps switch off, or a Mac without it: Desktop alone")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.virtualDesktop = false })) == [W1off, W3direct, W4off, W5icon, W8dark],
      "the Virtual Desktop off: where it is")
// An older Mac: its own rows go, the Virtual Desktop's says to update, and set B's recording fills the room (no files from it).
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.virtualDesktop = nil; $0.virtualDesktopApps = nil; $0.files = false }))
      == [W1none, W3direct, W4off, W5icon, W6rec], "a Mac without the Virtual Desktop: update there, then Start Recording")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.virtualDesktop = nil }))
      == [W1none, W3direct, W4off, W5icon, W6rec], "…and no sixth row: Send Files waits for room")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.virtualDesktop = nil; $0.appIcon = false }))
      == [W1none, W3direct, W4off, W6rec, W7files], "…and Send Files where the session may send and there is room")
check(words(.whatsNew, L, features: with(newPadOn) { $0.virtualDesktop = nil; $0.appIcon = false }).rows.suffix(2).map { $0.spans.filter(\.strong).map(\.text) }
      == [["Start Recording"], ["Send Files", "Send Photos"]], "set B's rows by their buttons' names")
// VoiceOver: no Touch Mode (the picture is no accessibility element), the lock by its action; the room goes to recording.
let newVO = words(.whatsNew, L, voiceOver: true, features: newPadOn)
check(texts(newVO) == [W1appsVO, W4offVO, W5icon, W6rec, W8dark], "under VoiceOver: \(texts(newVO))")
check(texts(words(.whatsNew, L, voiceOver: true, features: with(newPadOn) { $0.holdToLock = true }))[1] == W4onVO, "Hold to Lock on, under VoiceOver: its action")
check(texts(words(.whatsNew, L, voiceOver: true, features: with(newPadOn) { $0.virtualDesktopApps = false })).first == W1onVO, "VoiceOver's way to the Virtual Desktop")
// Where Touch Mode or App Icon is not offered (the iPad app on a Mac; iOS without alternate icons), the room goes to set B.
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.trackpadMode = nil })) == [W1apps, W4off, W5icon, W6rec, W8dark],
      "no Touch Mode here: Start Recording instead")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.trackpadMode = nil; $0.appIcon = false })) == [W1apps, W4off, W6rec, W7files, W8dark],
      "no Touch Mode and no App Icon: Start Recording and Send Files")
check(texts(words(.whatsNew, P, mac: "Studio", features: with(newPadOn) { $0.virtualDesktop = false })).first == "Virtual Desktop, in Settings, makes this iPad another screen for Studio.",
      "the Mac's name in What's New")
check(texts(words(.whatsNew, L, mac: "", features: newPadOn)).last == "Darken your Mac’s screen while you use it: Sill on your Mac, Settings › Devices.", "…and its fallback")
// Bring Windows to the Desktop (#541) took Open Apps on the Virtual Desktop's place: with a Mac that takes it, the row says
// what a pick does now, whatever the Mac's old switch says.
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.bringWindows = true })).first == W1bring, "Bring Windows on: windows you pick come there")
check(texts(words(.whatsNew, L, voiceOver: true, features: with(newPadOn) { $0.bringWindows = true })).first == W1bringVO, "…under VoiceOver")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.bringWindows = false })).first == W1on
      && texts(words(.whatsNew, L, voiceOver: true, features: with(newPadOn) { $0.bringWindows = false })).first == W1onVO,
      "Bring Windows off: the Desktop alone, though the Mac's old switch is on")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.bringWindows = true; $0.virtualDesktopApps = false })).first == W1bring,
      "Bring Windows on, the Mac's old switch off: windows still come there")
check(texts(words(.whatsNew, L, features: with(newPadOn) { $0.bringWindows = true; $0.virtualDesktop = false })).first == W1off,
      "the Virtual Desktop off: where it is, whatever Bring Windows says")
check(!W1bring.contains("apps open"), "never that apps open on the Virtual Desktop")
// Every combination of what What's New follows, in every layout, on both devices, with and without VoiceOver.
func expectedNew(_ f: TourFeatures, voiceOver: Bool) -> [String] {
    var rows: [String]
    switch f.virtualDesktop {
    case true?: rows = [f.virtualDesktopApps == true ? (voiceOver ? W1appsVO : W1apps) : (voiceOver ? W1onVO : W1on)]
    case false?: rows = [W1off]
    case nil: rows = [W1none]
    }
    if let pad = f.trackpadMode, !voiceOver { rows.append(pad ? W3pad : W3direct) }
    rows.append(voiceOver ? (f.holdToLock ? W4onVO : W4offVO) : (f.holdToLock ? W4on : W4off))
    if f.appIcon { rows.append(W5icon) }
    let dark = f.virtualDesktop != nil ? [W8dark] : []
    let room = 5 - rows.count - dark.count
    rows += Array(([W6rec] + (f.files ? [W7files] : [])).prefix(max(0, room)))
    return rows + dark
}
var newCombos = 0
for vd in [nil, false, true] as [Bool?] { for apps in [nil, false, true] as [Bool?] { for pad in [nil, false, true] as [Bool?] {
    for lock in [false, true] { for icon in [false, true] { for files in [false, true] {
        let f = with(allOff) { $0.virtualDesktop = vd; $0.virtualDesktopApps = apps; $0.trackpadMode = pad; $0.holdToLock = lock; $0.appIcon = icon; $0.files = files }
        for voiceOver in [false, true] {
            for device in ["iPad", "iPhone"] {
                newCombos += 1
                let c = words(.whatsNew, F, device: device, voiceOver: voiceOver, features: f)
                let label = "\(device) vo \(voiceOver) \(f)"
                let expected = expectedNew(f, voiceOver: voiceOver).map { device == "iPhone" ? onIPhone($0) : $0 }
                check(c.rows.map(\.text) == expected, "What's New follows the Mac and this device, in its order: \(label): \(c.rows.map(\.text))")
                check(c.title == "What’s New in Sill 0.7" && c.rows.count <= 5 && c.rows.count >= 3, "What's New's title, three to five rows: \(label)")
                check([L, P].allSatisfy { words(.whatsNew, $0, device: device, voiceOver: voiceOver, features: f).rows == c.rows }, "What's New's rows in every layout: \(label)")
                // Nothing of the basics' switches moves it: Hold, Then Drag, the Arrow Keys, the pinch, the Desktop's stops.
                let basicsMoved = with(f) { $0.holdThenDrag.toggle(); $0.arrowKeys = true; $0.hideThumbnails = true; $0.pinchOnMac = true; $0.desktopStops = 3; $0.menus = true }
                check(words(.whatsNew, F, device: device, voiceOver: voiceOver, features: basicsMoved).rows == c.rows, "What's New is 0.7's alone: \(label)")
            }
        }
    } } }
} } }
check(newCombos == 864, "What's New's combinations: \(newCombos)")
// Its words are their screens' own (the files this check does not compile, read as text).
func source(_ path: String) -> String { (try? String(contentsOfFile: path, encoding: .utf8)) ?? "" }
check(source("iOSClient/HostSettingsPanel.swift").contains("AdaptiveRow(title: String(localized: \"\(TourPolicy.touchModeTitle)\"), since: nil,")
      && TouchMode.trackpad.title == "Trackpad" && AppIconChoice.Copy.title == "App Icon", "Touch Mode's row, its Trackpad and App Icon as Settings writes them")
check(source("iOSClient/KeyChords.swift").contains("static let title = String(localized: \"\(TourPolicy.holdToLockTitle)\")")
      && source("iOSClient/KeyChords.swift").contains("static let lockAction = String(localized: \"\(TourPolicy.holdToLockAction)\")"), "Hold to Lock Modifiers and its action as ModifierLock words them")
check(source("iOSClient/RecordingPolicy.swift").contains("static let start = String(localized: \"\(TourPolicy.startRecordingTitle)\")")
      && source("iOSClient/RecordingPolicy.swift").contains("static let folder = String(localized: \"\(TourPolicy.recordingsFolder)\")"), "Start Recording and its folder as RecordingPolicy words them")
check(source("iOSClient/FilesCopy+Device.swift").contains("\"Send Files to \\(mac)…\"") && source("iOSClient/FilesCopy+Device.swift").contains("\"Send Photos to \\(mac)…\""),
      "Send Files and Send Photos as their buttons begin")
check(source("Sources/SillMenuBar/SettingsWindow.swift").contains("case .devices: String(localized: \"\(TourPolicy.macDevicesTab)\")"), "Sill for Mac's Devices tab as its window names it")
check(source("Sources/SillHost/DarkenPolicy.swift").contains("static let toggle = String(localized: \"Darken this Mac’s screen\")"), "darkening's switch begins with Darken")

// The budget: one idea a card, at most four rows a basic and five on What's New, no row over 20 words, and these
// totals for a run (title, subtitle and rows) with everything there; What's New alone is an upgrader's whole tour.
func basicsRun(_ layout: TourLayout, device: String, voiceOver: Bool = false, features: TourFeatures = allOn, onItsSide: Bool = false) -> [TourCopy] {
    TourPolicy.steps(layout, voiceOver: voiceOver).enumerated().map { i, t in
        words(t, layout, device: device, voiceOver: voiceOver, first: i == 0, onItsSide: onItsSide, features: features)
    }
}
func wordCount(_ cards: [TourCopy]) -> Int {
    cards.reduce(0) { $0 + count($1.title) + ($1.subtitle.map(count) ?? 0) + $1.rows.reduce(0) { $0 + count($1.text) } }
}
check(basicsRun(L, device: "iPad", features: iPadOn).map(\.rows.count) == [4, 3, 4] && basicsRun(P, device: "iPad", features: iPadOn).map(\.rows.count) == [4, 3, 3, 3]
      && basicsRun(F, device: "iPhone", features: iPhoneOn).map(\.rows.count) == [3, 3, 3, 4] && basicsRun(L, device: "iPhone", features: iPhoneOn).map(\.rows.count) == [3, 3, 4],
      "rows a card: an iPad 4, 3, 4 on its side and 4, 3, 3, 3 upright; an iPhone 3, 3, 3, 4 upright and 3, 3, 4 on its side")
check(wordCount(basicsRun(L, device: "iPad", features: iPadOn)) == 134 && wordCount(basicsRun(P, device: "iPad", features: iPadOn)) == 170
      && wordCount(basicsRun(F, device: "iPhone", features: iPhoneOn)) == 176 && wordCount(basicsRun(L, device: "iPhone", features: iPhoneOn)) == 128,
      "the basics' words: \(wordCount(basicsRun(L, device: "iPad", features: iPadOn))) on an iPad on its side, \(wordCount(basicsRun(P, device: "iPad", features: iPadOn))) upright, \(wordCount(basicsRun(F, device: "iPhone", features: iPhoneOn))) on an iPhone upright, \(wordCount(basicsRun(L, device: "iPhone", features: iPhoneOn))) on its side")
check(wordCount([words(.whatsNew, L, features: newPadOn)]) == 80 && wordCount([words(.whatsNew, F, device: "iPhone", features: newOn)]) == 80,
      "What's New's words: \(wordCount([words(.whatsNew, L, features: newPadOn)])) on an iPad, \(wordCount([words(.whatsNew, F, device: "iPhone", features: newOn)])) on an iPhone")
var mostRows = 0, mostNew = 0, mostWords = 0
// The screens a device has: an iPad on its side and upright (the halves); an iPhone on its side and upright (with
// Larger Picture too); the Duo's inner display on its side and in the laptop pose (its keys "on its side").
let screens: [(layout: TourLayout, device: String, onItsSide: Bool, thumbnails: Bool)] = [
    (L, "iPad", false, true), (P, "iPad", false, true), (L, "iPhone", false, true), (F, "iPhone", false, true), (F, "iPhone", false, false),
    (L, "iPhone", true, true), (P, "iPhone", true, true)]
for screen in screens {
    for voiceOver in [false, true] {
        for f in everyFeatures {
            for step in TourPolicy.steps(screen.layout, voiceOver: voiceOver) + [.whatsNew] {
                let c = words(step, screen.layout, device: screen.device, voiceOver: voiceOver, first: true, onItsSide: screen.onItsSide,
                              thumbnails: screen.thumbnails, features: f)
                if step == .whatsNew { mostNew = max(mostNew, c.rows.count) } else { mostRows = max(mostRows, c.rows.count) }
                for row in c.rows {
                    mostWords = max(mostWords, count(row.text))
                    let label = "\(step) \(screen) vo \(voiceOver): \(row.text)"
                    // A control's name first, semibold, and a sentence's end.
                    check(row.spans.first?.strong == true && row.text.hasSuffix("."), "a row starts with the name of what it is about and ends a sentence: \(label)")
                    // Gone with tour version 2: "New:" marks, the passwords row, Aa and the Keyboard button.
                    check(!row.text.contains("New:") && !row.text.lowercased().contains("password") && !row.text.contains("Aa")
                          && !row.spans.contains(TourSpan(text: "Keyboard", strong: true)), "nothing of tour version 2's: \(label)")
                    // Read whole: its words, but the caps by name and the arrows as words.
                    check(!row.spoken.isEmpty && row.spoken.hasSuffix(".") && !row.spoken.contains(row.symbol) && !row.spoken.contains("←")
                          && (row.spoken == row.text || row.symbol == "command" || row.symbol == "arrowkeys" || row.symbol == "lock.fill"), "read whole: \(label)")
                    if voiceOver {
                        let spoken = row.spoken.lowercased()
                        check(!spoken.contains("tap") && !spoken.contains("touch and hold") && !spoken.contains("slide") && !spoken.contains("drag")
                              && !spoken.contains("pinch") && (!spoken.contains("swipe") || spoken.contains("swipe up or down to hear them")),
                              "a gesture in a VoiceOver row: \(label)")
                    }
                }
            }
        }
    }
}
check(mostRows == 4 && mostNew == 5 && mostWords <= 20, "at most four rows a basic (\(mostRows)), five on What's New (\(mostNew)), \(mostWords) words a row at most")

// MARK: - Larger Picture only while a window streams (Noah, 2026-10-15)
//
// "When in Desktop mode, there is negative space on the bottom": the Desktop, which Aa never resizes,
// and nothing streaming keep the standard arrangement with the switch on. The tour sees what
// StreamScreen hands it: Larger Picture's rule (PhonePortraitLayout.largerPicture(switchOn:streaming:))
// placed by keyboard(for:largerPicture:foldable:), the targets, the room and the thumbnails from that.
// With the switch on, the Desktop's and nothing's tour is the switch off's (the strip lit, its words,
// every card where it was); a window's is Larger Picture's (Apps lit, the room).
func streamScreen(_ w: CGFloat, _ h: CGFloat, switchOn: Bool, streaming: PhonePortraitLayout.Streaming, video: CGSize = macBook,
                  hinge: Bool = false) -> Screen {
    let size = CGSize(width: w, height: h)
    let keyboard = PhonePortraitLayout.keyboard(for: size, largerPicture: PhonePortraitLayout.largerPicture(switchOn: switchOn, streaming: streaming),
                                                foldable: hinge)
    return keyboard.map { largerModel(w, h, keyboard: $0, video: video) } ?? phoneModel(w, h)
}
func same(_ a: Screen, _ b: Screen) -> Bool {
    a.size == b.size && a.layout == b.layout && a.stream == b.stream && a.targets == b.targets && a.room == b.room && a.thumbnails == b.thumbnails
}
/// Every card of the layout, by its words and its place at a few heights, as the tour shows them on `s`.
func tourOf(_ s: Screen, voiceOver: Bool = false) -> [String] {
    let w = TourPolicy.width(screen: s.size, layout: s.layout, accessibilityText: false)
    return TourPolicy.steps(s.layout, voiceOver: voiceOver).flatMap { topic -> [String] in
        let copy = words(topic, s.layout, device: "iPhone", voiceOver: voiceOver, first: true, thumbnails: s.thumbnails)
        let lit = TourPolicy.targets(topic, s.layout, thumbnails: s.thumbnails).compactMap { s.targets[$0] }.map { "\($0)" }
        let places = [CGFloat(120), 230, 380].map { "\(place(s, topic, height: $0, width: w))" }
        return ["\(topic)", copy.title, copy.hint, copy.subtitle ?? ""] + texts(copy) + lit + places
    }
}
let uprightPhones: [(String, CGFloat, CGFloat)] = [("18 Pro Max", 440, 894), ("15 Pro", 393, 793), ("18 Pro", 402, 812),
                                                   ("17e", 390, 797), ("13 mini", 375, 762), ("SE", 375, 647)]
for (name, w, h) in uprightPhones {
    let off = phoneModel(w, h)
    for streaming in [PhonePortraitLayout.Streaming.desktop, .nothing] {
        let what = streaming == .desktop ? "the Desktop" : "nothing"
        for video in [macBook, CGSize.zero, CGSize(width: 1512, height: 949)] {
            let on = streamScreen(w, h, switchOn: true, streaming: streaming, video: video)
            check(same(on, off) && on.thumbnails && on.room == nil && on.stream == off.stream,
                  "\(name) (\(Int(w))×\(Int(h))), the switch on while \(what) streams (a \(Int(video.width))×\(Int(video.height)) picture): the switch off's screen, the strip and no room")
            check(tourOf(on) == tourOf(off) && tourOf(on, voiceOver: true) == tourOf(off, voiceOver: true),
                  "\(name), the switch on while \(what) streams: the tour is the switch off's, every card's words, lights and places (under VoiceOver too)")
        }
        check(TourPolicy.targets(.bar, F, thumbnails: streamScreen(w, h, switchOn: true, streaming: streaming).thumbnails) == [.strip, .menus, .desktop],
              "\(name), the switch on while \(what) streams: the bar card lights the thumbnails, Menus and Desktop")
    }
    let keyboard = PhonePortraitLayout.keyboardHeight(for: CGSize(width: w, height: h))
    for video in [macBook, CGSize(width: 848, height: 844)] {
        let window = streamScreen(w, h, switchOn: true, streaming: .window, video: video)
        let larger = largerModel(w, h, keyboard: keyboard, video: video)
        check(same(window, larger) && !window.thumbnails && window.room != nil && tourOf(window) == tourOf(larger),
              "\(name), the switch on while a window streams: Larger Picture's tour as before (Apps lit, the cards against the room)")
    }
    check(TourPolicy.targets(.bar, F, thumbnails: streamScreen(w, h, switchOn: true, streaming: .window).thumbnails) == [.apps, .menus, .desktop]
            && tourOf(streamScreen(w, h, switchOn: true, streaming: .window)) != tourOf(off),
          "\(name), a window: the bar card lights Apps, Menus and Desktop, so the tour differs from the Desktop's")
    check(tourOf(off).contains("Windows and Desktop") && !tourOf(off).contains("whatsNew"), "\(name): the bar's card; What's New no basic")
    check(PhonePortraitLayout.Streaming.allCases.allSatisfy { same(streamScreen(w, h, switchOn: false, streaming: $0), off) },
          "\(name), the switch off: the standard tour whatever streams")
}
check(PhonePortraitLayout.Streaming.allCases.allSatisfy { same(streamScreen(382, 678, switchOn: true, streaming: $0, hinge: true), phoneModel(382, 678)) },
      "the iPhone Duo's cover (a hinge): the standard tour whatever streams, the switch on or off")
// Noah's 15 Pro with the Desktop: the branch's bar card stood in the black under the Desktop's
// 377×244 with its tail at row 1; now it is the standard arrangement's, its tail on the thumbnails.
do {
    let branch = largerModel(393, 793, keyboard: 301, video: macBook), now = streamScreen(393, 793, switchOn: true, streaming: .desktop)
    let w = TourPolicy.width(screen: now.size, layout: F, accessibilityText: false)
    check(branch.stream.size == CGSize(width: 377, height: 244) && branch.room!.size == CGSize(width: 377, height: 340)
            && now.stream.size == CGSize(width: 377, height: 235) && now.room == nil
            && place(now, .bar, height: 230, width: w) == place(phoneModel(393, 793), .bar, height: 230, width: w)
            && place(now, .bar, height: 230, width: w) != place(branch, .bar, height: 230, width: w),
          "the 15 Pro with the Desktop: the 16:10 pane (377×235), the bar card the switch off's, not in the black under a 377×244 Desktop")
}

check(TourPolicy.spokenTitle(barL, index: 1, count: 3) == "Windows and Desktop, step 2 of 3", "VoiceOver hears the count")
check(TourPolicy.spokenTitle(newPad, index: 4, count: 5) == "What’s New in Sill 0.7, step 5 of 5", "…on What's New after the basics")
check(TourPolicy.spokenTitle(newPad, index: 0, count: 1) == "What’s New in Sill 0.7" && TourPolicy.spokenTitle(laptopFirst, index: 0, count: 1) == "Keys and Trackpad",
      "a one-card run has no count")
check(TourPolicy.skipTitle == "Skip" && TourPolicy.nextTitle == "Next" && TourPolicy.doneTitle == "Done", "the buttons")
check(TourPolicy.skipHint == "Ends the tour. Take the Tour in Settings shows it again.", "Skip's hint")
check(TourPolicy.openSettingsTitle == "Open Settings" && TourPolicy.openSettingsHint == "Closes this and opens Settings.", "What's New's Open Settings")
check(TourPolicy.takeTourTitle == "Take the Tour" && TourPolicy.whatsNewTitle == "What’s New", "the Settings rows")
check(TourPolicy.takeTourFootnote(device: "iPad") == "A short tour of Sill’s controls on this iPad, and what’s new in Sill 0.7.", "their footnote")
check(TourPolicy.takeTourHint(device: "iPhone") == "Shows how to use Sill on this iPhone." && TourPolicy.whatsNewHint == "Shows what Sill 0.7 adds.", "their hints")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
