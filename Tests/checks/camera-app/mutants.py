"""Mutants of Sill.app's side of Sill Camera: CameraExtensionPolicy (Sources/SillMenuBar/CameraExtensionState.swift) and
CameraSinkPolicy (Sources/CameraFeed/CameraSinkPolicy.swift). Each must compile and make camera-app/main.swift fail.
usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
X = "Sources/SillMenuBar/CameraExtensionState.swift"
S = "Sources/CameraFeed/CameraSinkPolicy.swift"
M = [
    # Who may ask.
    ("the dry run refused as a real Sill", X, "        guard f.real else { return nil }\n", ""),
    ("no install entitlement needed", X, "        if !f.extensionInside || !f.entitled { return .unsupportedBuild }", "        if !f.extensionInside { return .unsupportedBuild }"),
    ("any folder will do", X, "        if !f.inApplications { return .needsApplications }\n", ""),
    # The switch.
    ("asked again while on", X, "            guard on != m.switchOn else { return [] }\n", ""),
    ("off forgets nothing", X, "            default: m.request = .none\n", "            default: break\n"),
    ("Try Again while off", X, "        case .tryAgain:\n            guard m.switchOn else { return [] }\n", "        case .tryAgain:\n"),
    ("a refusal asks anyway", X, "        if let r = refusal(m.facts) {\n            m.request = .none\n            return",
     "        if let r = refusal(m.facts), false {\n            m.request = .none\n            return"),
    ("an install for the one installed", X, "        let kind: Activating = m.facts.installedBuild == nil ? .install :", "        let kind: Activating = true ? .install :"),
    ("a start for any build installed", X, "(m.facts.installedBuild == m.facts.build ? .start : .update)", "(.start)"),
    # Removal.
    ("Remove keeps the switch on", X, "        case .remove:\n            m.switchOn = false\n", "        case .remove:\n"),
    ("nothing to remove read as a failure", X, "            if f == .systemExtension(4) {\n                m.request = .removed", "            if false {\n                m.request = .removed"),
    ("a removal forgets nothing", X, "        case .removeCompleted(let afterRestart):\n            m.request = .removed\n            m.facts.installedBuild = nil\n",
     "        case .removeCompleted(let afterRestart):\n            m.request = .removed\n"),
    # One behaviour for off and Remove (2026-11-29): off only stops the feed and says how to remove; Remove says so once;
    # a removal macOS finishes at the next restart is said so, and an activation meanwhile says the old copy stays listed.
    ("off's line silent on Remove", X, "which stays installed (Remove Sill Camera… takes it off this Mac).", "which stays installed."),
    ("Remove's line the old one", X, "            return [.deactivate, .line(\"Camera extension: Remove Sill Camera…: Sill stops feeding it and asks macOS to remove it",
     "            return [.deactivate, .line(\"Camera extension: removal requested"),
    ("a removal at the restart taken as done", X, "            if afterRestart { m.removalAwaitsRestart = true }\n", ""),
    ("the restart's removal line the plain one", X, '? "Camera extension: removed once this Mac restarts (until then macOS lists it as waiting to uninstall)."', '? "Camera extension: removed."'),
    ("an activation beside a pending removal unsaid", X, 'let pending = m.removalAwaitsRestart ? "; the copy removed earlier stays listed by macOS until this Mac restarts" : ""',
     'let pending = ""'),
    ("the removed state forgets the restart", X, "            case .removed: return .removed(afterRestart: m.removalAwaitsRestart)\n",
     "            case .removed: return .removed(afterRestart: false)\n"),
    ("a restart's removal worded as done", X, 'afterRestart ? "Sill Camera will be removed when this Mac restarts." : "Sill Camera was removed."', '"Sill Camera was removed."'),
    ("removedreboot read as removed", X, '            else if w == "removedreboot" { event = .removeCompleted(afterRestart: true) }',
     '            else if w == "removedreboot" { event = .removeCompleted(afterRestart: false) }'),
    # macOS's answers.
    ("a replacement outside an activation", X, "        case .replacing(let from, let to):\n            guard case .activating = m.request else { return [] }\n",
     "        case .replacing(let from, let to):\n"),
    ("an approval outside an activation", X, "        case .needsApproval:\n            guard case .activating = m.request else { return [] }\n", "        case .needsApproval:\n"),
    ("an approval after off not remembered", X, "            m.request = m.switchOn ? .activated : .none\n            m.disabledInSettings = false\n",
     "            guard m.switchOn else { return [] }\n            m.request = .activated\n            m.disabledInSettings = false\n"),
    ("superseded read as a failure", X, "            if f == .systemExtension(12) { return [] }\n", ""),
    ("System Settings' switch read backwards", X, "            m.disabledInSettings = !on\n", "            m.disabledInSettings = on\n"),
    # What the section shows.
    ("the feed does not win", X, "        if sink == .feeding { return use.map { .inUse(app: $0.app, device: $0.device) } ?? .ready }\n", ""),
    ("off shows the feed", X, "        guard m.switchOn else {\n            switch m.request {", "        guard m.switchOn || sink == .feeding else {\n            switch m.request {"),
    ("camera access denied not said", X, "        if sink == .cameraDenied { return .cameraDenied }\n", ""),
    ("turned off in System Settings not said", X, "        if m.disabledInSettings { return .disabledInSettings }\n", ""),
    ("a refused Sill shows its request", X, "        if let r = refusal(m.facts) { return r }\n        switch m.request {", "        switch m.request {"),
    ("not in Applications read as a failure", X, "            case 3: return .needsApplications\n", ""),
    ("forbidden read as a failure", X, "            case 10: return .forbidden\n", ""),
    # Never "Starting…" in silence (2026-11-29).
    ("an unfed Sill Camera starting for ever", X, "            if let why = failure(sink, activated: m.request == .activated) { return .notFed(why) }\n", ""),
    ("no device said before macOS's activation", X, "        case .notFound: return activated ? .notFound : nil", "        case .notFound: return .notFound"),
    ("an older Sill Camera said before macOS's activation", X, "        case .oldExtension: return activated ? .old : nil", "        case .oldExtension: return .old"),
    ("no answer unsaid", X, "        case .noAnswer: return .noAnswer", "        case .noAnswer: return nil"),
    ("a refusal's reason unread", X, "        case .refused(let reason): return why(reason)", "        case .refused: return .unknown"),
    ("notSill read as unknown", X, '        case "notSill"?: return .notSill\n', ""),
    ("busy read as unchecked", X, '        case "busy"?: return .busy', '        case "busy"?: return .unchecked'),
    ("two reasons' lines the same", X, '            case .busy: line = "Another Sill is feeding Sill Camera, perhaps another user’s on this Mac. Quit it, then turn this off and on."',
     '            case .busy: line = "Sill Camera couldn’t check that this is Sill, so it didn’t take its pictures. Turn this off and on to try again."'),
    ("no answer without what to do", X, '            case .noAnswer: line = "Sill Camera isn’t answering. Quit Sill and open it again; if it still doesn’t answer, restart this Mac."',
     '            case .noAnswer: line = "Sill Camera isn’t answering."'),
    ("the use never named", X, "use.map { .inUse(app: $0.app, device: $0.device) } ?? .ready", "use.map { .inUse(app: nil, device: $0.device) } ?? .ready"),
    # The words.
    ("macOS 14 told of Login Items", X, "        let loginItems = macOS >= 15\n", "        let loginItems = macOS >= 14\n"),
    ("ready without Remove", X, "            return Words(line: \"Ready. Apps on this Mac can choose “Sill Camera”.\", attention: false, button: nil, remove: true)",
     "            return Words(line: \"Ready. Apps on this Mac can choose “Sill Camera”.\", attention: false, button: nil, remove: false)"),
    ("off and installed without Remove", X, "attention: false, button: nil, remove: true)\n                : Words(line: nil", "attention: false, button: nil, remove: false)\n                : Words(line: nil"),
    ("a failure without Try Again", X, "attention: true, button: .tryAgain, remove: false)", "attention: true, button: nil, remove: false)"),
    ("two reasons the same", X, "        case 9: return \"macOS couldn’t validate it\"", "        case 9: return \"its signature isn’t valid\""),
    ("the app unnamed as empty", X, "\"In use by \\(app.flatMap { $0.isEmpty ? nil : $0 } ?? \"an app\")", "\"In use by \\(app ?? \"an app\")"),
    # The dry run's script.
    ("the script in the order written", X, "        return steps.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\\.element)",
     "        return steps"),
    ("fail:0 read", X, "w.hasPrefix(\"fail:\"), let n = Int(w.dropFirst(5)), (1...99).contains(n)", "w.hasPrefix(\"fail:\"), let n = Int(w.dropFirst(5)), (0...99).contains(n)"),
    ("any number of steps", X, "        guard !steps.isEmpty, steps.count <= 16 else { return nil }", "        guard !steps.isEmpty else { return nil }"),
    # The sink.
    ("a pause shown live", S, "        case .device(let name, let pause): return .device(name: name, paused: pause != nil)",
     "        case .device(let name, _): return .device(name: name, paused: false)"),
    ("an app named twice", S, "            if !clean.isEmpty, !names.contains(clean) { names.append(clean) }", "            if !clean.isEmpty { names.append(clean) }"),
    ("two apps as one and more", S, "        case 2: joined = \"\\(first) and \\(names[1])\"\n", ""),
    ("no cap on two names", S, "        return joined.count > CameraFeedPolicy.nameCap ? CameraFeedPolicy.cleanName(String(joined.prefix(CameraFeedPolicy.nameCap))) : joined",
     "        return joined"),
    ("an app gone unnamed", S, "            let raw = name(app.pid) ?? app.id.map(lastPart) ?? \"\"", "            let raw = name(app.pid) ?? \"\""),
    ("a use while nothing runs", S, "        guard let text = demandText, let d = CameraFeedPolicy.decodeDemand(text), d.running else { return nil }",
     "        guard let text = demandText, let d = CameraFeedPolicy.decodeDemand(text) else { return nil }"),
    ("an identifier whole", S, "        identifier.split(separator: \".\").last.map(String.init) ?? identifier", "        identifier"),
    ("a third frame in the queue", S, "        guard count >= max(1, capacity) else {", "        guard count > max(1, capacity) else {"),
    ("the older frame keeps its wait", S, "            let had = pendingSince != nil\n            pendingSince = now\n",
     "            let had = pendingSince != nil\n            if !had { pendingSince = now }\n"),
    ("room keeps the older frame waiting", S, "                // Room: an older pending frame would be older than this one, so it goes (never two in a row out of order).\n                pendingSince = nil\n",
     ""),
    ("a stale frame goes in", S, "            return now - since < CameraFeedPolicy.frameLifetime", "            return true"),
    ("a full queue takes the frame waiting", S, "            guard count < max(1, capacity) else { return false }\n", ""),
    # The answer (2026-11-29).
    ("an older Sill Camera fed", S, "        guard d.v != nil else { return .old }\n", ""),
    ("another Sill's feed taken for this one's", S, "        if d.feeder == me { return .taken }", "        if d.feeder != nil { return .taken }"),
    ("another client's refusal taken for this one's", S, "        if let r = d.refused, r.pid == me { return .refused(r.reason) }", "        if let r = d.refused { return .refused(r.reason) }"),
    ("refused before fed", S, "        if d.feeder == me { return .taken }\n        if let r = d.refused, r.pid == me { return .refused(r.reason) }\n",
     "        if let r = d.refused, r.pid == me { return .refused(r.reason) }\n        if d.feeder == me { return .taken }\n"),
    ("two reasons' words the same", S, '        case .busy?: return "another Sill feeds it"', '        case .busy?: return "it couldn’t check that this is Sill"'),
    ("an unknown reason uncleaned", S, "it said \\\"\\(String($0.unicodeScalars.filter { $0.isASCII && $0.value >= 0x20 && $0.value < 0x7F }",
     "it said \\\"\\(String($0.unicodeScalars.filter { _ in true }"),
    ("a ten-second answer", S, "    package static let answerWait: Double = 5", "    package static let answerWait: Double = 10"),
]
sys.exit(0 if module.mutate("camera-app", M, sys.argv[1]) else 1)
