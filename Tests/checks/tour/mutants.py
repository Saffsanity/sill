"""H2 (docs/first-run-walkthrough-plan.md, §14 step 1) mutants of TourPolicy.swift, and of Larger Picture's
rule in PhonePortraitLayout.swift (docs/larger-picture-plan.md): each changes one thing in one place, is compiled
with the check and the files it borrows words from, and must make it fail. Tour version 3 (0.7, "The tour,
sleeker, for 0.7": the basics, What's New, the version rule, the words that follow TourFeatures and the switches'
own titles) has its own below.
usage: mutants.py WORKTREE [NAME …]: with names, only the mutants whose name holds one of them (a pass that adds
cases runs its own and those it touches)."""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(WT, "iOSClient/TourPolicy.swift")
LAYOUT = os.path.join(WT, "iOSClient/PhonePortraitLayout.swift")
# Every file the check compiles but main.swift (run.sh's line).
SOURCES = [F, LAYOUT] + [os.path.join(WT, p) for p in [
    "iOSClient/DuoPosture.swift", "iOSClient/TouchHold.swift", "iOSClient/PhoneKeyRow.swift", "iOSClient/PhoneKeyboardLift.swift",
    "iOSClient/FullScreenPolicy.swift", "iOSClient/PointerPresence.swift", "iOSClient/AppIconChoice.swift",
    "Sources/StreamProtocol/VirtualDesktopWords.swift"]]
MUTANTS = [
    # The card's shadow off the buttons it points at.
    ("shadow: on the buttons under the card", "return t.minY - cutoutOutset < card.maxY + shadowDrop + shadowRadius", "return false"),
    ("shadow: gone from every card over its targets", "return t.minY - cutoutOutset < card.maxY + shadowDrop + shadowRadius", "return true"),
    ("shadow: its blur not counted", "return t.minY - cutoutOutset < card.maxY + shadowDrop + shadowRadius", "return t.minY - cutoutOutset < card.maxY + shadowDrop"),
    ("shadow: the lit part's edge not counted", "return t.minY - cutoutOutset < card.maxY + shadowDrop + shadowRadius", "return t.minY < card.maxY + shadowDrop + shadowRadius"),
    ("shadow: gone from a card under its targets", "!t.isEmpty, t.minY >= card.maxY else { return false }", "!t.isEmpty else { return false }"),
    ("shadow: gone from the picture's card", "guard !isStream, let t = targets, !t.isNull, !t.isEmpty, t.minY >= card.maxY", "guard let t = targets, !t.isNull, !t.isEmpty, t.minY >= card.maxY"),
    # When it shows by itself.
    ("the beat dropped", "if m.now < opens + beat { return .wait(until: opens + beat) }", "if false { return .wait(until: opens + beat) }"),
    ("activity since the picture ignored", "if let activity = m.lastActivityAt, activity >= opens { return .pass(.used) }", "if let activity = m.lastActivityAt, activity >= opens, false { return .pass(.used) }"),
    ("activity measured from the picture, not from a turn", "if let activity = m.lastActivityAt, activity >= opens {", "if let activity = m.lastActivityAt, activity >= picture {"),
    ("a rotation in the beat does not start it again", "let opens = max(picture, m.layoutAt)", "let opens = m.decided ? max(picture, m.layoutAt) : picture"),
    ("an inherited decision opens at the screen's start, not its picture", "let opens = max(picture, m.layoutAt)", "let opens = m.decided ? m.layoutAt : max(picture, m.layoutAt)"),
    ("a touch down ignored", "if m.touchesDown > 0 { return .pass(.busy) }", "if m.touchesDown > 99 { return .pass(.busy) }"),
    ("busy ignored", "if m.busy { return .pass(.busy) }", "if m.busy && false { return .pass(.busy) }"),
    ("offered ignored", "guard !m.offered else { return .pass(.nothingOwed) }", "guard !m.offered || true else { return .pass(.nothingOwed) }"),
    ("skipped ignored", "let basics = m.skipped ? [] :", "let basics = m.skipped && false ? [] :"),
    ("enabled inverted", "guard m.enabled else { return .pass(.nothingOwed) }", "guard !m.enabled else { return .pass(.nothingOwed) }"),
    ("a turn offers every owed step", "let list = m.decided ? owedHere.filter { only(layout).contains($0) } : owedHere", "let list = owedHere"),
    # Steps and memory.
    ("touch kept under VoiceOver", "return voiceOver ? all.filter { $0 != .touch } : all", "return all"),
    ("laptop owed in landscape", "let all: [TourTopic] = layout == .landscape ? [.touch, .bar, .settings] : [.touch, .bar, .settings, .laptop]",
     "let all: [TourTopic] = layout == .landscape ? [.touch, .bar, .settings, .laptop] : [.touch, .bar, .settings, .laptop]"),
    ("What's New a basic", "return voiceOver ? all.filter { $0 != .touch } : all", "return (voiceOver ? all.filter { $0 != .touch } : all) + [.whatsNew]"),
    ("Next not saving", "memory.seen.insert(t)", "_ = t"),
    ("two windows: the other's steps lost, as before", "TourMemory(seen: seen.union(stored.seen), skipped", "TourMemory(seen: seen, skipped"),
    ("two windows: this one's steps lost", "TourMemory(seen: seen.union(stored.seen), skipped", "TourMemory(seen: stored.seen, skipped"),
    ("two windows: the other's Skip lost", "skipped: skipped || stored.skipped)", "skipped: skipped)"),
    ("two windows: this one's Skip lost", "skipped: skipped || stored.skipped)", "skipped: stored.skipped)"),
    ("Skip not saving", "memory.skipped = true", "memory.skipped = m.skipped"),
    ("Skip in Take the Tour turns the tour off", "if run.replay { return m }", "if false { return m }"),
    # What's New owed apart from the basics.
    ("What's New never owed", "return basics + (m.seen.contains(.whatsNew) ? [] : [.whatsNew])", "return basics"),
    ("What's New before the basics", "return basics + (m.seen.contains(.whatsNew) ? [] : [.whatsNew])", "return (m.seen.contains(.whatsNew) ? [] : [.whatsNew]) + basics"),
    ("What's New not owed after a Skip of the basics", "return basics + (m.seen.contains(.whatsNew) ? [] : [.whatsNew])",
     "return m.skipped ? [] : basics + (m.seen.contains(.whatsNew) ? [] : [.whatsNew])"),
    ("What's New owed though passed", "return basics + (m.seen.contains(.whatsNew) ? [] : [.whatsNew])", "return basics + [.whatsNew]"),
    ("Skip of a run with What's New leaves it owed", "return run.steps.contains(.whatsNew) ? passed(.whatsNew, off) : off", "return off"),
    ("Skip passes What's New whatever the run", "return run.steps.contains(.whatsNew) ? passed(.whatsNew, off) : off", "return passed(.whatsNew, off)"),
    ("-SillTour whatsNew starts the basics", "if start == .whatsNew { return whatsNewRun }", "if false { return whatsNewRun }"),
    ("Settings' What's New an automatic run (its Skip saves)", "static let whatsNewRun = TourRun(steps: [.whatsNew], at: .whatsNew, replay: true)",
     "static let whatsNewRun = TourRun(steps: [.whatsNew], at: .whatsNew, replay: false)"),
    ("a turn drops What's New from a run", "let all = basics + (run.steps.contains(.whatsNew) ? [.whatsNew] : [])", "let all = basics"),
    ("a turn adds What's New to every run", "let all = basics + (run.steps.contains(.whatsNew) ? [.whatsNew] : [])", "let all = basics + [.whatsNew]"),
    ("Settings' What's New gains the basics at a turn", "let basics = run.steps == [.whatsNew] ? [] : steps(layout, voiceOver: voiceOver)",
     "let basics = steps(layout, voiceOver: voiceOver)"),
    # The version (0.7): 0.6's basics kept, What's New once.
    ("the version not raised", "static let version = 3", "static let version = 2"),
    ("this version's memory read anew (>= is >)", "if let v = savedVersion, v >= version { return (saved, false) }", "if let v = savedVersion, v > version { return (saved, false) }"),
    ("a later build's memory read anew (>= is ==)", "if let v = savedVersion, v >= version { return (saved, false) }", "if let v = savedVersion, v == version { return (saved, false) }"),
    ("no version stored read as this one", "if let v = savedVersion, v >= version { return (saved, false) }",
     "if let v = savedVersion ?? Optional(version), v >= version { return (saved, false) }"),
    ("0.6's basics shown again (>= is >)", "if let v = savedVersion, v >= basicsSince {", "if let v = savedVersion, v > basicsSince {"),
    ("the basics' version raised", "static let basicsSince = 2", "static let basicsSince = 3"),
    ("What's New not owed after 0.6's memory", "kept.seen.remove(.whatsNew)", "_ = kept.seen.contains(.whatsNew)"),
    ("0.6's memory not written", "            return (kept, true)\n", "            return (kept, false)\n"),
    ("a fresh install owes What's New", "return (TourMemory(seen: used ? [] : [.whatsNew]), true)", "return (TourMemory(seen: []), true)"),
    ("0.5's memory not owed What's New", "return (TourMemory(seen: used ? [] : [.whatsNew]), true)", "return (TourMemory(seen: [.whatsNew]), true)"),
    ("a memory read anew keeps Skip", "return (TourMemory(seen: used ? [] : [.whatsNew]), true)", "return (TourMemory(seen: used ? [] : [.whatsNew], skipped: saved.skipped), true)"),
    ("a memory read anew not written", "return (TourMemory(seen: used ? [] : [.whatsNew]), true)", "return (TourMemory(seen: used ? [] : [.whatsNew]), false)"),
    ("a Skip alone no sign of use", "let used = !saved.seen.isEmpty || saved.skipped", "let used = !saved.seen.isEmpty"),
    # Sessions: the automatic reconnect's goes on with the last decision.
    ("a reconnect decides afresh", "guard reconnected, last.decided, !last.running else { return TourSession() }", "guard reconnected && false, last.decided, !last.running else { return TourSession() }"),
    ("a session the person starts goes on with the last decision", "guard reconnected, last.decided, !last.running else { return TourSession() }", "guard last.decided, !last.running else { return TourSession() }"),
    ("a run cut short is not resumed at a reconnect", "guard reconnected, last.decided, !last.running else { return TourSession() }", "guard reconnected, last.decided else { return TourSession() }"),
    ("the decision carried without its layouts", "return TourSession(decided: true, offered: last.offered, running: false)", "return TourSession(decided: true, offered: [], running: false)"),
    ("Next not advancing", "moved.at = run.steps[i + 1]", "moved.at = run.steps[i]"),
    ("carry goes to the first step, not the next one owed", "guard let next = list.first(where: { $0 > run.at && !run.passed.contains($0) }) else { return nil }", "guard let next = list.first(where: { !run.passed.contains($0) }) else { return nil }"),
    ("carry keeps a step the new layout lacks", "if list.contains(run.at) { return carried }", "if true { return carried }"),
    # What each step lights.
    ("the bar without Desktop", "case .bar: return [.strip, .menus, .desktop]", "case .bar: return [.strip, .menus]"),
    ("the bar without Menus", "case .bar: return [.strip, .menus, .desktop]", "case .bar: return [.strip, .desktop]"),
    ("the bar without the windows", "case .bar: return [.strip, .menus, .desktop]", "case .bar: return [.menus, .desktop]"),
    ("What's New lights the picture", "case .settings, .whatsNew: return [.settings]", "case .settings: return [.settings]\n        case .whatsNew: return [.stream]"),
    # Where the card goes.
    ("the crease ignored", "guard let band = DuoPosture.crease(screen, fold) else { return nil }", "guard let band = DuoPosture.crease(screen, fold), false else { return nil }"),
    ("the inferred crease unrounded", "if case .inferred = fold { return band.top.rounded() }", "if case .inferred = fold { return band.top }"),
    ("the fold's crease rounded", "return band.top.rounded() }\n        return band.top\n", "return band.top.rounded() }\n        return band.top.rounded()\n"),
    ("a card placed without the fold", "let fold = crease(screen, info)", "let fold = crease(screen)"),
    ("the book pose's card across the fold", "DuoPosture.offTheFold(x: clamped(mid), width: w, screenWidth: screen.width, margin: margin, fold: info)", "clamped(mid)"),
    ("a card wider than the book pose's page", "let page = DuoPosture.pageWidth(screenWidth: screen.width, margin: margin, fold: fold, for: targets) ?? .infinity", "let page = CGFloat.infinity"),
    ("a card as wide as the wider page whatever its targets", "fold: fold, for: targets) ?? .infinity", "fold: fold, for: nil) ?? .infinity"),
    ("the Duo told to hold it upright", 'let turn: String.LocalizationValue = keysOnItsSide ? "Turn your \\(device) on its side" : "Hold your \\(device) upright"', 'let turn: String.LocalizationValue = "Hold your \\(device) upright"'),
    ("the Duo's laptop card says upright", 'let subtitle = keysOnItsSide ? String(localized: "On its side, Sill adds keys and a trackpad.") : String(localized: "Upright, Sill adds keys and a trackpad.")', 'let subtitle = String(localized: "Upright, Sill adds keys and a trackpad.")'),
    ("an iPhone told to turn it on its side", 'let turn: String.LocalizationValue = keysOnItsSide ? "Turn your \\(device) on its side" : "Hold your \\(device) upright"', 'let turn: String.LocalizationValue = "Turn your \\(device) on its side"'),
    ("a tail across the crease", "let noFold = fold.map { !(rect.maxY <= $0 && $0 <= t.minY) } ?? true", "let noFold = true"),
    ("a portrait tail at any distance", "let reaches = t.minY >= rect.maxY && t.minY - rect.maxY <= tailReach", "let reaches = t.minY >= rect.maxY"),
    ("a tail on a card over its targets", "let rect = CGRect(x: cardX, y: y, width: w, height: min(h, bottom - y))\n            return TourPlacement(card: rect, tail: nil,", "let rect = CGRect(x: cardX, y: y, width: w, height: min(h, bottom - y))\n            return TourPlacement(card: rect, tail: TourTail(edge: .up, x: t.midX),"),
    ("a card that never stops at the bottom margin (it runs off the screen)", "let rect = CGRect(x: cardX, y: below, width: w, height: min(h, room))", "let rect = CGRect(x: cardX, y: below, width: w, height: h)"),
    ("a landscape card over its targets while the room below holds it", "if h <= room || room >= minimumRoom {", "if h <= room {"),
    ("a scrolling card loses its tail", "let rect = CGRect(x: cardX, y: below, width: w, height: min(h, room))\n                return TourPlacement(card: rect, tail: TourTail(edge: .up, x: tip(rect, t.midX)))", "let rect = CGRect(x: cardX, y: below, width: w, height: min(h, room))\n                return TourPlacement(card: rect, tail: h <= room ? TourTail(edge: .up, x: tip(rect, t.midX)) : nil)"),
    ("a phone's card under its targets without its tail", "let rect = CGRect(x: cardX, y: under, width: w, height: min(h, room))\n                return TourPlacement(card: rect, tail: TourTail(edge: .up, x: tip(rect, t.midX)))", "let rect = CGRect(x: cardX, y: under, width: w, height: min(h, room))\n                return TourPlacement(card: rect, tail: nil)"),
    ("an upright card grown past its targets' top", "let above = fold == nil ? min(bottom, max(top, t.minY - gap)) : pictureBottom", "let above = fold == nil ? bottom : pictureBottom"),
    ("an upright card over its targets while the room above holds it", "if fold != nil || h <= above - top || above - top >= minimumRoom {", "if fold != nil || h <= above - top {"),
    ("an upright card over its targets while it fits above them", "if fold != nil || h <= above - top || above - top >= minimumRoom {", "if fold != nil || above - top >= minimumRoom {"),
    ("a card over its targets that says it is not (sideways)", "let rect = CGRect(x: cardX, y: y, width: w, height: min(h, bottom - y))\n            return TourPlacement(card: rect, tail: nil, coversTargets: rect.intersects(lit))", "let rect = CGRect(x: cardX, y: y, width: w, height: min(h, bottom - y))\n            return TourPlacement(card: rect, tail: nil, coversTargets: false)"),
    ("a card over its targets that says it is not (upright)", "let rect = CGRect(x: cardX, y: top, width: w, height: min(h, bottom - top))\n        return TourPlacement(card: rect, tail: nil, coversTargets: rect.intersects(lit))", "let rect = CGRect(x: cardX, y: top, width: w, height: min(h, bottom - top))\n        return TourPlacement(card: rect, tail: nil, coversTargets: false)"),
    ("the card not clamped", "return hi < lo ? (screen.width - w) / 2 : min(max(mid - w / 2, lo), hi)", "return mid - w / 2"),
    ("the card 360 pt wide on a short screen held sideways", "let preferred: CGFloat = accessibilityText ? 560 : (short ? 480 : 360)", "let preferred: CGFloat = accessibilityText ? 560 : (short ? 360 : 360)"),
    ("the width not capped by the screen", "return max(0, min(preferred, page, screen.width - 2 * margin))", "return max(0, min(preferred, page))"),
    ("a landscape card above its targets while it fits below", "let below = t.maxY + gap", "let below = t.minY - gap - h"),
    ("the home indicator ignored", "let bottom = max(top, screen.height - margin - max(0, bottomInset))", "let bottom = max(top, screen.height - margin)"),
    ("an upright card past the crease when it grows", "let above = fold == nil ? min(bottom, max(top, t.minY - gap)) : pictureBottom", "let above = fold == nil ? min(bottom, max(top, t.minY - gap)) : bottom"),
    # A phone held upright.
    ("the laptop card not owed at a turn on a phone", "layout.upright ? [.laptop] : []", "layout == .portrait ? [.laptop] : []"),
    ("a phone's picture card not growing past the picture", "let reach = layout.upright && fold == nil ? bottom : lowest", "let reach = layout == .portrait && fold == nil ? bottom : lowest"),
    ("a phone's card never under its targets", "if layout == .phone && h > above - top {", "if false && h > above - top {"),
    ("a phone's card under its targets while it fits above them", "if layout == .phone && h > above - top {", "if layout == .phone {"),
    ("the halves' card under its targets too", "if layout == .phone && h > above - top {", "if layout.upright && h > above - top {"),
    ("a phone's card under a room too small for a card", "if h <= room || (room > above - top && room >= minimumRoom) {", "if h <= room || room > above - top {"),
    ("a phone's grown card from the top margin, half over a row", "let y = layout == .phone ? max(top, above - h) : top", "let y = top"),
    ("the halves' grown card standing on its targets", "let y = layout == .phone ? max(top, above - h) : top", "let y = max(top, above - h)"),
    ("a phone's card under a smaller room", "if h <= room || (room > above - top && room >= minimumRoom) {", "if h <= room || room >= minimumRoom {"),
    # The basics' words.
    ("the Pencil row on iPhone", "            if iPad { rows.append(row(\"applepencil\", [strong(\"Apple Pencil\"), plain(\" works as a mouse.\")])) }\n            let hint: String",
     "            if true { rows.append(row(\"applepencil\", [strong(\"Apple Pencil\"), plain(\" works as a mouse.\")])) }\n            let hint: String"),
    ("Native Touch's Pencil row on iPhone", "if iPad { rows.append(row(\"applepencil\", [strong(\"Apple Pencil\"), plain(\" works as a mouse.\")])) }\n            return",
     "if true { rows.append(row(\"applepencil\", [strong(\"Apple Pencil\"), plain(\" works as a mouse.\")])) }\n            return"),
    ("the upright row in portrait", 'if layout == .landscape {\n                let turn: String.LocalizationValue = keysOnItsSide', 'if true {\n                let turn: String.LocalizationValue = keysOnItsSide'),
    ("a gesture word in a VoiceOver row", "} else if voiceOver {\n                rows = [row(\"hand.point.up.left\"", "} else if false {\n                rows = [row(\"hand.point.up.left\""),
    ("the trackpad's rows under VoiceOver", 'if voiceOver {\n                rows = [row("command", [strong("cmd, opt, ctrl and shift"), plain(" stay on for the next key: cmd, then C, copies.")],',
     'if false {\n                rows = [row("command", [strong("cmd, opt, ctrl and shift"), plain(" stay on for the next key: cmd, then C, copies.")],'),
    ("laptop's subtitle on a card that is not the run's first", "subtitle: firstOfRun ? subtitle : nil", "subtitle: subtitle"),
    ("one word of the copy changed", "[strong(\"Drag\"), plain(\" to scroll.\")]", "[strong(\"Drag\"), plain(\" to scroll it.\")]"),
    ("a phone's laptop hint as the halves'", 'case .phone: hint = thumbnails ? String(localized: "Under the windows: the row of keys, then the trackpad.") : String(localized: "Under the buttons: the row of keys, then the trackpad.")', 'case .phone: hint = String(localized: "Below the bar: the row of keys, then the trackpad.")'),
    ("the caps not spoken by name", 'spoken: "Command, Option, Control and Shift stay on for the next key or click: tap Command, then C, to copy."),', "spoken: nil),"),
    ("Hold, Then Drag off unless set", "var holdThenDrag = true", "var holdThenDrag = false"),
    ("the hold's drag while Hold, Then Drag is off", 'features.holdThenDrag\n                            ? row("hand.draw"', 'true\n                            ? row("hand.draw"'),
    ("the hold's drag never", 'features.holdThenDrag\n                            ? row("hand.draw"', 'false\n                            ? row("hand.draw"'),
    # Pinch's Zoom on ‹Mac› and Rotate on ‹Mac› (PR #261, in this tour since set-070-b).
    ("Zoom on Mac on unless chosen", "    var pinchOnMac = false\n", "    var pinchOnMac = true\n"),
    ("the Mac's pinch row never shown", "                        features.pinchOnMac\n", "                        false\n"),
    ("the turn's words without Rotate on Mac", "                            ? row(\"plus.magnifyingglass\", features.rotateOnMac\n", "                            ? row(\"plus.magnifyingglass\", true\n"),
    ("the Mac's pinch row says the picture's words", 'plain(" to zoom what’s under your fingers on \\(mac), as its trackpad would.")', 'plain(" to zoom in, up to 5×.")'),
    ("the Menus row without the button", "if features.menus {\n                rows.append(row(\"filemenu.and.selection\"", "if true {\n                rows.append(row(\"filemenu.and.selection\""),
    ("Desktop steps with one screen", "if features.desktopStops < 2 {", "if features.desktopStops < 1 {"),
    ("Desktop never steps", "if features.desktopStops < 2 {", "if true {"),
    ("the Virtual Desktop's stop not named", "} else if features.virtualDesktopStop {", "} else if false {"),
    ("the Virtual Desktop first unless said", "    var virtualDesktopFirst = false\n", "    var virtualDesktopFirst = true\n"),
    ("the Virtual Desktop always last", 'features.virtualDesktopFirst\n                    ? (voiceOver', 'false\n                    ? (voiceOver'),
    ("Desktop's tap under VoiceOver", '(voiceOver ? plain(" shows \\(mac)’s screens, the Virtual Desktop last: choose', '(false ? plain(" shows \\(mac)’s screens, the Virtual Desktop last: choose'),
    ("a phone's bar hint without Menus while it shows", 'case .phone: hint = features.menus ? String(localized: "Under the picture: Desktop in the first row, the windows and Menus in the second.")',
     'case .phone: hint = features.menus && false ? String(localized: "Under the picture: Desktop in the first row, the windows and Menus in the second.")'),
    ("Full Screen's row where it cannot hide the controls", "if features.fullScreen {", "if true {"),
    ("Full Screen's swipe under VoiceOver", 'let back = voiceOver ? String(localized: "The \\(FullScreenPolicy.Copy.action) action, or the escape gesture, brings them back.") : FullScreenPolicy.Copy.hintLine',
     "let back = FullScreenPolicy.Copy.hintLine"),
    ("Full Screen not by its row's name", 'strong(verbatim: FullScreenPolicy.Copy.rowTitle)', 'strong("Full screen")'),
    ("the tour's rows not named", 'rows.append(row("questionmark.circle", [strong(verbatim: takeTourTitle), plain(" and "), strong(verbatim: whatsNewTitle), plain(" are in About and Help.")]))',
     'rows.append(row("questionmark.circle", [strong(verbatim: takeTourTitle), plain(" is there too, to see this again.")]))'),
    ("Settings without its first screen and menus", 'subtitle: String(localized: "Everyday settings, then menus.")', "subtitle: nil"),
    ("Arrow Keys' row in the halves", "if layout == .phone, let on = features.arrowKeys {", "if let on = features.arrowKeys {"),
    ("Arrow Keys' row never on the laptop card", "if layout == .phone, let on = features.arrowKeys {", "if false, let on = features.arrowKeys {"),
    ("Arrow Keys read with its arrows", 'spoken: "\\(name), in Settings, adds the arrow keys to \\(place).")', "spoken: nil)"),
    ("Arrow Keys' swipe under VoiceOver", 'return voiceOver\n                ? row("arrowkeys", [strong(verbatim: name), plain(" is on: the arrow keys follow shift in \\(place).")])', 'return false\n                ? row("arrowkeys", [strong(verbatim: name), plain(" is on: the arrow keys follow shift in \\(place).")])'),
    ("Arrow Keys on worded as off", "        if on {\n            return voiceOver", "        if false {\n            return voiceOver"),
    ("Arrow Keys not by its switch's name", "let name = PhoneKeyRow.Copy.title", 'let name = "Arrows"'),
    ("the Settings button's place on a phone as the bar's", 'let settingsHint = layout == .phone ? String(localized: "The last button in the row under the picture.") : String(localized: "The last button in the bar.")', 'let settingsHint = String(localized: "The last button in the bar.")'),
    # What's New's words.
    ("What's New without its release", 'return TourCopy(title: String(localized: "What’s New in Sill \\(whatsNewRelease)")', 'return TourCopy(title: String(localized: "What’s New")'),
    ("What's New about another release", 'static let whatsNewRelease = "0.7"', 'static let whatsNewRelease = "0.6"'),
    ("What's New's hint not the Settings button's", "rows: whatsNewRows(mac: mac, device: device, voiceOver: voiceOver, features: features), hint: settingsHint)",
     'rows: whatsNewRows(mac: mac, device: device, voiceOver: voiceOver, features: features), hint: "In the bar.")'),
    ("the Virtual Desktop on worded as off", "        switch f.virtualDesktop {\n", "        switch f.virtualDesktop.map({ _ in false }) {\n"),
    ("a Mac without the Virtual Desktop worded as one with it off", "        switch f.virtualDesktop {\n", "        switch Optional(f.virtualDesktop ?? false) {\n"),
    ("the Virtual Desktop's tap under VoiceOver", '            rows.append(voiceOver\n                ? row("rectangle.dashed"', '            rows.append(false\n                ? row("rectangle.dashed"'),
    # tour-pass (2026-12-08): Trackpad mode's picture card, and What's New's five.
    ("Trackpad mode's card never shown", "case .touch where features.trackpadMode == true:", "case .touch where false:"),
    ("Trackpad mode on unless chosen", "    var trackpadMode: Bool? = false\n", "    var trackpadMode: Bool? = true\n"),
    ("Trackpad mode's card keeps direct touch's title", "return TourCopy(title: trackpadCardTitle,", "return TourCopy(title: touch.title,"),
    ("Trackpad mode's card with direct touch's pinch", "title: trackpadCardTitle, subtitle: touch.subtitle, rows: rows, hint: touch.hint)",
     'title: trackpadCardTitle, subtitle: touch.subtitle, rows: rows + touch.rows.filter { $0.symbol == "plus.magnifyingglass" }, hint: touch.hint)'),
    ("Trackpad mode's card with a hint of its own", "title: trackpadCardTitle, subtitle: touch.subtitle, rows: rows, hint: touch.hint)", 'title: trackpadCardTitle, subtitle: touch.subtitle, rows: rows, hint: "The trackpad.")'),
    ("Trackpad mode's card without the Pencil on an iPad", 'if iPad { rows.append(row("applepencil", [strong("Apple Pencil"), plain(" still clicks',
     'if false { rows.append(row("applepencil", [strong("Apple Pencil"), plain(" still clicks'),
    ("Trackpad mode's Pencil row on an iPhone too", 'if iPad { rows.append(row("applepencil", [strong("Apple Pencil"), plain(" still clicks',
     'if true { rows.append(row("applepencil", [strong("Apple Pencil"), plain(" still clicks'),
    ("Native Touch's card never shown", "case .touch where features.nativeTouch:", "case .touch where false:"),
    ("Native Touch acts unless said", "    var nativeTouch = false\n", "    var nativeTouch = true\n"),
    ("Native Touch's card not marked", "hint: touch.hint, badge: TouchMode.native.badge)", "hint: touch.hint)"),
    ("the badge not said to VoiceOver", 'copy.badge.map { "\\(copy.title), \\($0)" } ?? copy.title', "copy.title"),
    ("Native Touch's pinch said to zoom", 'plain(" goes to the app and doesn’t zoom the picture.")', 'plain(" to zoom in, up to 5×.")'),
    ("Native Touch's card with direct touch's rows", "return TourCopy(title: nativeCardTitle, subtitle: touch.subtitle, rows: rows,", "return TourCopy(title: nativeCardTitle, subtitle: touch.subtitle, rows: touch.rows,"),
    ("Native Touch's card with the trackpad's title", "return TourCopy(title: nativeCardTitle,", "return TourCopy(title: trackpadCardTitle,"),
    ("no way out for an app that ignores touches", '                        row("gearshape", [plain("Some apps don’t act on touches. For those, choose "), strong(verbatim: TouchMode.direct.title), plain(" in Settings.")])]', '                        ]'),
    ("Trackpad mode's two-finger tap left out", 'row("hand.tap", [strong("Tap with two fingers"), plain(" to right-click, "), strong("drag with two fingers"), plain(" to scroll.")]),',
     'row("hand.tap", [strong("Drag with two fingers"), plain(" to scroll.")]),'),
    ("the Apps switch ignored", "let apps = f.virtualDesktopApps == true", "let apps = false"),
    ("Bring Windows ignored", "            if let bring = f.bringWindows {\n", "            if false, let bring = f.bringWindows {\n"),
    ("Bring Windows off read as on", "plain(bring ? \" to reach it; windows you pick come there.\" : \" to reach it.\")", "plain(\" to reach it; windows you pick come there.\")"),
    ("Bring Windows on read as off under VoiceOver", "plain(bring ? \" reaches it, and windows you pick come there.\" : \" reaches it.\")", "plain(\" reaches it.\")"),
    ("a Mac without the Apps switch read as on", "let apps = f.virtualDesktopApps == true", "let apps = f.virtualDesktopApps != false"),
    ("the Mac's own rows for an older Mac", "let newMac = f.virtualDesktop != nil", "let newMac = true"),
    ("Touch Mode under VoiceOver", "if let trackpad = f.trackpadMode, !voiceOver {", "if let trackpad = f.trackpadMode {"),
    ("Touch Mode where it is not offered", "if let trackpad = f.trackpadMode, !voiceOver {", "if let trackpad = Optional(f.trackpadMode ?? false), !voiceOver {"),
    ("Touch Mode's Trackpad worded as Direct Touch", "            rows.append(trackpad\n", "            rows.append(false\n"),
    ("Touch Mode not by its row's name", 'static let touchModeTitle = "Touch Mode"', 'static let touchModeTitle = "Touch mode"'),
    ("Hold to Lock on worded as off", "switch (f.holdToLock, voiceOver) {", "switch (false, voiceOver) {"),
    ("Hold to Lock's hold under VoiceOver", "switch (f.holdToLock, voiceOver) {", "switch (f.holdToLock, false) {"),
    ("Hold to Lock on unless set", "    var holdToLock = false\n", "    var holdToLock = true\n"),
    ("Hold to Lock's caps read as cmd under VoiceOver", 'capsSpoken = String(localized: "Command, Option, Control or Shift")', 'capsSpoken = String(localized: "cmd, opt, ctrl or shift")'),
    ("Hold to Lock not by its switch's name", 'static let holdToLockTitle = "Hold to Lock Modifiers"', 'static let holdToLockTitle = "Hold to Lock"'),
    ("App Icon where it is not offered", "        if f.appIcon {\n", "        if true {\n"),
    ("App Icon not by its group's name", 'strong(verbatim: AppIconChoice.Copy.title)', 'strong("Icon")'),
    ("darkening never named", "        let darken = newMac\n", "        let darken = false\n"),
    ("darkening's room given to set B", "var room = 5 - rows.count - (darken == nil ? 0 : 1)", "var room = 5 - rows.count"),
    ("Start Recording never", '        if room > 0 {\n            rows.append(row("record.circle"', '        if false {\n            rows.append(row("record.circle"'),
    ("Start Recording past five", '        if room > 0 {\n            rows.append(row("record.circle"', '        if true {\n            rows.append(row("record.circle"'),
    ("Send Files where the session cannot send", "if room > 0, f.files {", "if room > 0 {"),
    ("Send Files past five", "if room > 0, f.files {", "if f.files {"),
    ("Start Recording not by its button's name", 'static let startRecordingTitle = "Start Recording"', 'static let startRecordingTitle = "Record"'),
    ("Sill for Mac's Devices tab misnamed", 'static let macDevicesTab = "Devices"', 'static let macDevicesTab = "Device"'),
]
# Larger Picture only while a window streams (Noah, 2026-10-15): the rule is PhonePortraitLayout's
# (compiled into this check), and the tour's targets, words and places follow it. Each of these
# changes PhonePortraitLayout.swift instead.
LAYOUT_MUTANTS = [
    ("the Desktop with Larger Picture's tour", "switchOn && streaming == .window", "switchOn && streaming != .nothing"),
    ("nothing streaming with Larger Picture's tour", "switchOn && streaming == .window", "switchOn && streaming != .desktop"),
    ("what streams ignored (the Desktop's tour about Apps, as before 2026-10-15)", "switchOn && streaming == .window", "switchOn"),
    ("the switch ignored while a window streams", "switchOn && streaming == .window", "streaming == .window"),
]
# Larger Picture's bar card (the TourPolicy side): its targets and words.
MUTANTS += [
    ("Larger Picture's bar card lights the strip", "case .bar where layout == .phone && !thumbnails: return [.apps, .menus, .desktop]",
     "case .bar where layout == .phone && !thumbnails: return [.strip, .menus, .desktop]"),
    ("Larger Picture's bar card without Apps", "case .bar where layout == .phone && !thumbnails: return [.apps, .menus, .desktop]",
     "case .bar where layout == .phone && !thumbnails: return [.menus, .desktop]"),
    ("no thumbnails in the halves too", "case .bar where layout == .phone && !thumbnails:", "case .bar where layout != .landscape && !thumbnails:"),
    ("Larger Picture's bar card about the thumbnails", "if layout == .phone && !thumbnails {\n                rows = [voiceOver", "if false {\n                rows = [voiceOver"),
    ("Apps' row says tap under VoiceOver", 'plain(" lists the apps on \\(mac). Choose an open one again for its next window.")',
     'plain(" lists the apps on \\(mac): tap an open one again for its next window.")'),
    ("Larger Picture's bar hint as the thumbnails'", "case .phone where !thumbnails: hint = features.menus", "case .phone where false: hint = features.menus"),
    ("Larger Picture's laptop hint under the windows", 'hint = thumbnails ? String(localized: "Under the windows: the row of keys, then the trackpad.") : String(localized: "Under the buttons: the row of keys, then the trackpad.")', 'hint = String(localized: "Under the windows: the row of keys, then the trackpad.")'),
    ("the picture's room ignored", "let half = room ?? stream", "let half = stream"),
]
ONLY = sys.argv[2:]
if ONLY:
    MUTANTS = [m for m in MUTANTS if any(o in m[0] for o in ONLY)]
    LAYOUT_MUTANTS = [m for m in LAYOUT_MUTANTS if any(o in m[0] for o in ONLY)]
caught = 0
for (name, old, new), path in [(m, F) for m in MUTANTS] + [(m, LAYOUT) for m in LAYOUT_MUTANTS]:
    src = open(path, encoding="utf-8").read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        mf = os.path.join(t, os.path.basename(path)); open(mf, "w", encoding="utf-8").write(src.replace(old, new, 1))
        sources = [mf if s == path else s for s in SOURCES]
        exe = os.path.join(t, "c")
        r = subprocess.run(["swiftc", "-O", *sources, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if not os.path.exists(exe): print(f"{name}: did not compile ({r.stderr.strip().splitlines()[:1]})"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:100] if failed else f'exit status {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
total = len(MUTANTS) + len(LAYOUT_MUTANTS)
print(f"mutants caught: {caught} of {total}")
sys.exit(0 if caught == total else 1)
