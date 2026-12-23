"""H3 (docs/update-notice-plan.md) mutants of SillVersion and the payloads: each copies
Sources/StreamProtocol, applies one mutation, compiles it with the check and expects it to fail.
usage: mutants.py WORKTREE"""
import os, shutil, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
MUTANTS = [
    # HDR (a trial, HDR.swift).
    ("the hello's hdr not on the wire", "Compatibility.swift", "    public var hdr: Int?\n", "    public var hdr: Int? { get { nil } set {} }\n"),
    ("hdr left out of isEmpty", "HostSettings.swift", " && hdr == nil\n", "\n"),
    ("hdr left out of applied(to:)", "HostSettings.swift", "        if let v = hdr { r.hdr = v }\n", ""),
    ("a device that never said it shows HDR", "HDR.swift", "{ (said ?? 0) >= generation }", "{ true }"),
    ("an unknown curve read as PQ", "HDR.swift", "raw.flatMap(HDRChoice.init(rawValue:)) ?? .off", "raw.map { HDRChoice(rawValue: $0) ?? .pq } ?? .off"),
    # Stats for Nerds (kind 58, MacStats.swift).
    ("the hello's stats not on the wire", "Compatibility.swift", "    public var stats: Int?\n", "    public var stats: Int? { get { nil } set {} }\n"),
    ("the list's stats not on the wire", "Switcher.swift", "    public var stats: Int?\n", "    public var stats: Int? { get { nil } set {} }\n"),
    ("a device that never said it takes it", "MacStats.swift", "    public static func deviceTakes(_ helloStats: Int?) -> Bool { (helloStats ?? 0) >= generation }",
     "    public static func deviceTakes(_ helloStats: Int?) -> Bool { true }"),
    ("an older host asked", "MacStats.swift", "    public static func hostSends(_ listStats: Int?) -> Bool { (listStats ?? 0) >= generation }",
     "    public static func hostSends(_ listStats: Int?) -> Bool { (listStats ?? 1) >= generation }"),
    ("generation 2", "MacStats.swift", "    public static let generation = 1\n", "    public static let generation = 2\n"),
    ("a stop read as on", "MacStats.swift", "        return ask.stop != true\n", "        return true\n"),
    ("the ask's cap ignored", "MacStats.swift", "        guard payload.count <= maxPayload, let ask = Wire.decode(StatsAsk.self, from: payload) else { return nil }",
     "        guard let ask = Wire.decode(StatsAsk.self, from: payload) else { return nil }"),
    ("the figures' cap ignored", "MacStats.swift", "        guard payload.count <= maxPayload else { return nil }\n        return Wire.decode(MacStats.self, from: payload)",
     "        return Wire.decode(MacStats.self, from: payload)"),
    ("a stop of false sent", "MacStats.swift", "    public init(stop: Bool? = nil) { self.stop = stop == true ? true : nil }", "    public init(stop: Bool? = nil) { self.stop = stop }"),
    ("negative counts kept", "MacStats.swift", "        self.captured = captured.map { max(0, $0) }", "        self.captured = captured"),
    ("encode time not to a tenth", "MacStats.swift", "        return (max(0, ms) * 10).rounded() / 10", "        return max(0, ms)"),
    ("a non-number kept", "MacStats.swift", "        guard ms.isFinite else { return nil }\n", ""),
    ("a frame's age not to a tenth", "MacStats.swift", "        self.ageMs = ageMs.flatMap(Self.tenth)\n", "        self.ageMs = ageMs\n"),
    ("a frame's worst age kept as it comes", "MacStats.swift", "        self.ageMaxMs = ageMaxMs.flatMap(Self.tenth)\n", "        self.ageMaxMs = ageMaxMs\n"),
    ("the frames kept back lost", "MacStats.swift", "        self.dropped = dropped.map { max(0, $0) }\n", "        self.dropped = nil\n"),
    ("a cable called wired", "MacStats.swift", "    public static let cable = \"cable\",", "    public static let cable = \"wired\","),
    ("a negative link speed kept", "MacStats.swift", "        self.linkMbps = linkMbps.map { max(0, $0) }\n", "        self.linkMbps = linkMbps\n"),
    ("what holds the rate under another word", "MacStats.swift", "    public static let limit = \"limit\"\n", "    public static let limit = \"setting\"\n"),
    ("a negative refresh rate kept", "MacStats.swift", "        self.displayHz = displayHz.map { max(0, $0) }\n", "        self.displayHz = displayHz\n"),
    ("the model under another name", "MacStats.swift", "    public var model: String?\n", "    public var modelID: String?\n    public var model: String? { get { modelID } set { modelID = newValue } }\n"),
    ("kind 58 as 59", "StreamMessage.swift", "    case macStats = 58 ", "    case macStats = 59 "),
    ("no leading v dropped", "Compatibility.swift", "if let first = scalars.first, first == \"v\" || first == \"V\" { scalars.removeFirst() }", ""),
    ("only a lowercase v dropped", "Compatibility.swift", "first == \"v\" || first == \"V\"", "first == \"v\""),
    ("trailing dots kept", "Compatibility.swift", "while prefix.last == \".\" { prefix.removeLast() }", ""),
    ("nine parts allowed", "Compatibility.swift", "guard parts.count <= 8 else", "guard parts.count <= 9 else"),
    ("ten-digit parts allowed", "Compatibility.swift", "(1...9).contains(part.count)", "(1...10).contains(part.count)"),
    ("order reversed", "Compatibility.swift", "if x != y { return x < y }", "if x != y { return x > y }"),
    ("trailing zeros kept", "Compatibility.swift", "while c.last == 0 { c.removeLast() }\n        self.components = c", "self.components = c"),
    ("shown with three parts", "Compatibility.swift", "while c.count < 2 { c.append(0) }", "while c.count < 3 { c.append(0) }"),
    ("any Unicode digit", "Compatibility.swift", "func isDigit(_ s: Unicode.Scalar) -> Bool { s.value >= 0x30 && s.value <= 0x39 }", "func isDigit(_ s: Unicode.Scalar) -> Bool { s.properties.numericType != nil }"),
    ("compared over the shorter only", "Compatibility.swift", "for i in 0..<max(a.components.count, b.components.count) {", "for i in 0..<min(a.components.count, b.components.count) {"),
    ("reconnect false by default (old goodbyes change)", "Remote.swift", "reconnect: Bool? = nil) {", "reconnect: Bool? = false) {"),
    ("protocol 1 by default", "Switcher.swift", "hostVersion: String? = nil, protocol: Int? = nil, gestures", "hostVersion: String? = nil, protocol: Int? = 1, gestures"),
    ("gestures 1 by default", "Switcher.swift", "protocol: Int? = nil, gestures: Int? = nil, clipboard: Int? = nil,", "protocol: Int? = nil, gestures: Int? = 1, clipboard: Int? = nil,"),
    ("clipboard 1 by default", "Switcher.swift", "gestures: Int? = nil, clipboard: Int? = nil,", "gestures: Int? = nil, clipboard: Int? = 1,"),
    ("clipboard never stored", "Switcher.swift", "        self.clipboard = clipboard\n", "        self.clipboard = nil\n"),
    ("kind 32 as 31", "StreamMessage.swift", "case clipboard = 32", "case clipboard = 31"),
    ("gestures never stored", "Switcher.swift", "self.protocol = `protocol`; self.gestures = gestures", "self.protocol = `protocol`; self.gestures = nil"),
    ("fingers 3 by default", "Gesture.swift", "public init(gesture: String, fingers: Int? = nil) {", "public init(gesture: String, fingers: Int? = 3) {"),
    ("a name misspelt", "Gesture.swift", 'public static let swipeLeft = "swipeLeft"', 'public static let swipeLeft = "swipeleft"'),
    ("spread left out of the names", "Gesture.swift", "public static let names = [swipeUp, swipeDown, swipeLeft, swipeRight, pinch, spread]", "public static let names = [swipeUp, swipeDown, swipeLeft, swipeRight, pinch]"),
    ("kind 28 as 250", "StreamMessage.swift", "case gesture = 28", "case gesture = 250"),
    ("pencil 1 by default", "Switcher.swift", "clipboard: Int? = nil,\n                pencil: Int? = nil) {", "clipboard: Int? = nil,\n                pencil: Int? = 1) {"),
    ("pencil never stored", "Switcher.swift", "self.pencil = pencil", "self.pencil = nil"),
    ("kind 45 as 251", "StreamMessage.swift", "case pen = 45", "case pen = 251"),
    ("kind 50 as 252", "StreamMessage.swift", "case cursorKind = 50", "case cursorKind = 252"),
    ("the cursor's kind under another name", "Viewport.swift", "    public var standard: Bool?\n    public init(standard: Bool?) { self.standard = standard }",
     "    public var isStandard: Bool?\n    public init(standard: Bool?) { self.isStandard = standard }"),
    ("a phase misspelt", "Pen.swift", 'public static let cancel = "cancel"', 'public static let cancel = "cancelled"'),
    ("leave left out of the phases", "Pen.swift", "public static let phases = [hover, down, move, up, cancel, leave]", "public static let phases = [hover, down, move, up, cancel]"),
    ("33 samples taken", "Pen.swift", "guard given.count <= Self.maxSamples else { return nil }", "guard given.count <= Self.maxSamples + 1 else { return nil }"),
    ("an unknown phase taken", "Pen.swift", "guard Self.phases.contains(phase) else { return nil }", ""),
    ("a leave keeps its samples", "Pen.swift", "if phase == Self.leave { return PenInput(phase: phase) }", "if phase == Self.leave { return self }"),
    ("a move without samples taken", "Pen.swift", "case Self.move: guard cleaned.count >= 1 else { return nil }", "case Self.move: break"),
    ("a cancel with two samples taken", "Pen.swift", "case Self.cancel: guard cleaned.count <= 1 else { return nil }", "case Self.cancel: break"),
    ("a down with two samples taken", "Pen.swift", "default: guard cleaned.count == 1 else { return nil }", "default: guard cleaned.count >= 1 else { return nil }"),
    ("a bad sample dropped, the rest taken", "Pen.swift", "guard let ok = sample.checked() else { return nil }", "guard let ok = sample.checked() else { continue }"),
    ("a position at 4 places", "Pen.swift", "self.x = Self.rounded(x, places: 100_000)", "self.x = Self.rounded(x, places: 10_000)"),
    ("pressure not rounded", "Pen.swift", "self.p = p.map { Self.rounded($0, places: 10_000) }", "self.p = p"),
    ("pressure not clamped", "Pen.swift", "sample.p = p.map { min(max($0, 0), 1) }", "sample.p = p"),
    ("altitude clamped to π", "Pen.swift", "sample.alt = alt.map { min(max($0, 0), .pi / 2) }", "sample.alt = alt.map { min(max($0, 0), .pi) }"),
    ("a negative time kept", "Pen.swift", "sample.t = t.map { max($0, 0) }", "sample.t = t"),
    ("a non-finite pressure let through", "Pen.swift", "guard x.isFinite, y.isFinite, [p, alt, az, t].allSatisfy({ $0?.isFinite ?? true }) else { return nil }", "guard x.isFinite, y.isFinite else { return nil }"),
    ("a non-finite position let through", "Pen.swift", "guard x.isFinite, y.isFinite, [p, alt, az, t]", "guard [p, alt, az, t]"),
    ("kind 47 as 251 (46 is the camera's)", "StreamMessage.swift", "case nextDisplay = 47", "case nextDisplay = 251"),
    ("kind 47 as 254", "StreamMessage.swift", "case nextDisplay = 47", "case nextDisplay = 254"),
    ("device never nil", "Compatibility.swift", "self.appVersion = appVersion; self.build = build; self.protocol = `protocol`; self.device = device", "self.appVersion = appVersion; self.build = build; self.protocol = `protocol`; self.device = device ?? \"\""),
    # The Mac's sound (docs/audio-plan.md §3.4): the hello's codecs, the host's pick, Send Audio, the note, the stats.
    ("the hello's codecs never kept", "Compatibility.swift", "        self.audio = audio\n", "        self.audio = nil\n"),
    ("the pick takes the host's order", "Audio.swift", "return offered.first { makes.contains($0) }", "return makes.first { offered.contains($0) }"),
    ("the pick takes the device's last", "Audio.swift", "return offered.first { makes.contains($0) }", "return offered.last { makes.contains($0) }"),
    ("the pick ignores what the host makes", "Audio.swift", "return offered.first { makes.contains($0) }", "return offered.first"),
    ("the pick folds case", "Audio.swift", "return offered.first { makes.contains($0) }", "return offered.first { c in makes.contains { $0 == c.lowercased() } }"),
    ("Send Audio never kept in the settings", "HostSettings.swift", "        self.sendAudio = sendAudio\n    }\n}\n\n/// The pipeline", "        self.sendAudio = nil\n    }\n}\n\n/// The pipeline"),
    ("Send Audio left out of isEmpty", "HostSettings.swift", "&& directWireless == nil && sendAudio == nil", "&& directWireless == nil"),
    ("Send Audio left out of applied(to:)", "HostSettings.swift", "        if let v = sendAudio { r.sendAudio = v }\n", ""),
    ("a change's Send Audio never kept", "HostSettings.swift", "        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n\n    /// All setting", "        self.directWireless = directWireless\n        self.sendAudio = nil\n    }\n\n    /// All setting"),
    ("the audio note never kept", "HostSettings.swift", "self.audioNote = audioNote", "self.audioNote = nil"),
    # Kind 16's cameInOn (2026-12-22): a word renamed.
    ("cameInOn's ethernet renamed", "HostSettings.swift", 'ethernet = "ethernet"', 'ethernet = "wired"'),
    # Kind 16's sessionPaired (2026-10-29, the security scan's finding 8).
    ("sessionPaired never kept", "HostSettings.swift", "        self.sessionPaired = sessionPaired\n", "        self.sessionPaired = nil\n"),
    ("sessionPaired false by default", "HostSettings.swift", "                sessionPaired: Bool? = nil) {", "                sessionPaired: Bool? = false) {"),
    ("the late count never kept", "Viewport.swift", "self.audioBehindMs = audioBehindMs; self.audioLate = audioLate", "self.audioBehindMs = audioBehindMs; self.audioLate = nil"),
    ("kind 43 as 253", "StreamMessage.swift", "    case audio = 43 ", "    case audio = 253 "),
    # The Virtual Desktop's fields (phase 2b of docs/virtual-desktop-plan.md as revised 2026-11-18).
    ("the settings' Virtual Desktop never kept", "HostSettings.swift",
     "        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n}\n\n/// The pipeline",
     "        self.virtualDesktop = nil\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n}\n\n/// The pipeline"),
    ("a change's Virtual Desktop never kept", "HostSettings.swift",
     "        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n\n    /// All setting",
     "        self.virtualDesktop = nil\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n\n    /// All setting"),
    ("the Virtual Desktop left out of isEmpty", "HostSettings.swift", "&& sendAudio == nil && virtualDesktop == nil", "&& sendAudio == nil"),
    ("the Virtual Desktop left out of applied(to:)", "HostSettings.swift", "        if let v = virtualDesktop { r.virtualDesktop = v }\n", ""),
    # Open Apps on the Virtual Desktop (2026-11-29): kind 16's and kind 17's ninth field.
    ("the settings' apps never kept", "HostSettings.swift",
     "        self.virtualDesktopApps = virtualDesktopApps\n        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n}\n\n/// The pipeline",
     "        self.virtualDesktopApps = nil\n        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n}\n\n/// The pipeline"),
    ("the settings' apps kept as the Virtual Desktop's switch", "HostSettings.swift",
     "        self.virtualDesktopApps = virtualDesktopApps\n        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n}\n\n/// The pipeline",
     "        self.virtualDesktopApps = virtualDesktop\n        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n}\n\n/// The pipeline"),
    ("a change's apps never kept", "HostSettings.swift",
     "        self.virtualDesktopApps = virtualDesktopApps\n        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n\n    /// All setting",
     "        self.virtualDesktopApps = nil\n        self.virtualDesktop = virtualDesktop\n        self.directWireless = directWireless\n        self.sendAudio = sendAudio\n    }\n\n    /// All setting"),
    ("the apps left out of isEmpty", "HostSettings.swift", "&& virtualDesktop == nil && virtualDesktopApps == nil", "&& virtualDesktop == nil"),
    ("the apps left out of applied(to:)", "HostSettings.swift", "        if let v = virtualDesktopApps { r.virtualDesktopApps = v }\n", ""),
    ("the apps laid over the Virtual Desktop's switch", "HostSettings.swift", "        if let v = virtualDesktopApps { r.virtualDesktopApps = v }\n",
     "        if let v = virtualDesktopApps { r.virtualDesktopApps = v; r.virtualDesktop = v }\n"),
    ("the state's note never kept", "HostSettings.swift", "self.available = available; self.note = note;", "self.available = available; self.note = nil;"),
    ("the state's size never kept", "HostSettings.swift", "self.shown = shown; self.size = size; self.hz = hz", "self.shown = shown; self.size = nil; self.hz = hz"),
    ("a size's words with a times sign", "HostSettings.swift", "\"\\(widthPt)x\\(heightPt)@\\(scale)\"", "\"\\(widthPt)×\\(heightPt)@\\(scale)\""),
    ("a size of scale 0 read", "HostSettings.swift", "let scale = Int(at[1]), scale > 0 else { return nil }", "let scale = Int(at[1]) else { return nil }"),
    ("a size of three sides read", "HostSettings.swift", "guard wh.count == 2, let w", "guard wh.count >= 2, let w"),
    ("a side of 0 or less read", "HostSettings.swift", ", w > 0, h > 0 else { return nil }", " else { return nil }"),
    ("a size with two scales read", "HostSettings.swift", "guard at.count == 2, let scale", "guard at.count >= 2, let scale"),
    ("the room never kept", "Viewport.swift", "        self.room = room\n", "        self.room = nil\n"),
    ("the screen never kept", "Viewport.swift", "        self.screen = screen\n", "        self.screen = nil\n"),
    ("the screen's kind never kept", "Viewport.swift",
     "        self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight; self.scale = scale; self.phone = phone\n",
     "        self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight; self.scale = scale; self.phone = nil\n"),
    # The microphone (kind 48, docs/microphone-plan.md §4): its number and the list's field; the rest of its
    # wire is the microphone check's.
    ("kind 48 as 250", "StreamMessage.swift", "case microphone = 48", "case microphone = 250"),
    ("the microphone's generation 2", "Microphone.swift", "    public static let generation = 1\n", "    public static let generation = 2\n"),
    # The camera (kind 46, docs/camera-plan.md §5): its number, its generation, and how this build reads kind
    # 16's camera; the rest of its wire is camera-wire's.
    ("kind 46 as 252", "StreamMessage.swift", "case camera = 46", "case camera = 252"),
    ("the camera's generation 2", "Camera.swift", "    public static let generation = 1\n", "    public static let generation = 2\n"),
    ("a later camera state read as idle", "HostSettings.swift", "self.state = state; self.holder = holder; self.app = app\n    }\n\n    /// The state as this build reads it: one of `states`, an unknown one as `off`.\n    public var knownState: String { Self.states.contains(state) ? state : Self.off }", "self.state = state; self.holder = holder; self.app = app\n    }\n\n    /// The state as this build reads it: one of `states`, an unknown one as `off`.\n    public var knownState: String { Self.states.contains(state) ? state : Self.idle }"),
    ("a frame's capture time lost", "Camera.swift", "StreamMessage(kind: .camera, timestamp: captured,", "StreamMessage(kind: .camera, timestamp: 0,"),
    # Fill the Picture (issue #518): the settings' and the change's `fillPicture`.
    ("fillPicture left out of isEmpty", "HostSettings.swift", "            && fillPicture == nil\n", ""),
    ("fillPicture left out of applied(to:)", "HostSettings.swift", "        if let v = fillPicture { r.fillPicture = v }\n", ""),
    ("fillPicture laid over Virtual Display", "HostSettings.swift", "        if let v = fillPicture { r.fillPicture = v }\n", "        if let v = fillPicture { r.fillPicture = v; r.virtualDisplay = v }\n"),
    # A window in the Mac's own full screen (issues #422, #457): its field and the device's words.
    ("fullScreen not on the wire", "Switcher.swift", "    public var fullScreen: Bool?\n", "    public var fullScreen: Bool? { get { nil } set {} }\n"),
    ("the green light always goes in", "Switcher.swift", 'window.fullScreen == true ? "Exit Full Screen" : "Full Screen"', '"Full Screen"'),
    ("the light's arrows the other way", "Switcher.swift", 'window.fullScreen == true ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"',
     'window.fullScreen != true ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"'),
    ("VoiceOver's action always goes in", "Switcher.swift", 'window.fullScreen == true ? "Exit full screen" : "Full screen"', '"Full screen"'),
    ("VoiceOver not told of full screen", "Switcher.swift", '(window.fullScreen == true ? ", in full screen" : "")', '""'),
    # The picture between arriving and the device's screen (docs/frame-pace-plan.md): ClientStats' five and their words.
    ("the frames shown not on the wire", "Viewport.swift", "    public var shown: Int?\n", "    public var shown: Int? { get { nil } set {} }\n"),
    ("the screen's rate not on the wire", "Viewport.swift", "    public var screenHz: Int?\n", "    public var screenHz: Int? { get { nil } set {} }\n"),
    ("the overtaken under another name", "Viewport.swift", "    public var overtaken: Int?\n",
     "    public var replaced: Int?\n    public var overtaken: Int? { get { replaced } set { replaced = newValue } }\n"),
    ("the time to the screen not on the wire", "Viewport.swift", "    public var showMs: Int?\n", "    public var showMs: Int? { get { nil } set {} }\n"),
    ("the worst of them not on the wire", "Viewport.swift", "    public var showMaxMs: Int?\n", "    public var showMaxMs: Int? { get { nil } set {} }\n"),
    ("a frame count shown when none came", "Viewport.swift", "        if let shown { words += \", shown \\(shown)\" }\n",
     "        words += \", shown \\(shown ?? 0)\"\n"),
    ("the worst time never said", "Viewport.swift", "(showMaxMs.map { \"/\\($0)\" } ?? \"\")", "\"\""),
    # Recording the stream (#284): ClientStats' `recording` and the window list's `recordings`.
    ("recording never kept", "Viewport.swift", "        self.recording = recording\n", "        self.recording = nil\n"),
    ("recording true by default", "Viewport.swift", "                recording: Bool? = nil, name: String? = nil) {",
     "                recording: Bool? = true, name: String? = nil) {"),
    ("recording false by default (a device not recording sends no key)", "Viewport.swift",
     "                recording: Bool? = nil, name: String? = nil) {", "                recording: Bool? = false, name: String? = nil) {"),
    ("recording true by default", "Viewport.swift", "                recording: Bool? = nil) {", "                recording: Bool? = true) {"),
    ("recording false by default (a device not recording sends no key)", "Viewport.swift", "                recording: Bool? = nil) {",
     "                recording: Bool? = false) {"),
    # The app icon a device shows (issue #495): the hello's and the stats' `appIcon`.
    ("appIcon not in the hello", "Compatibility.swift", "    public var appIcon: String?\n", "    public var appIcon: String? { get { nil } set {} }\n"),
    ("appIcon not in the stats", "Viewport.swift", "    public var appIcon: String?\n", "    public var appIcon: String? { get { nil } set {} }\n"),
    ("a hello always says an icon", "Compatibility.swift", "    public var appIcon: String?\n", "    public var appIcon: String? = \"original\"\n"),
    ("recordings not on the wire", "Switcher.swift", "    public var recordings: Int?\n", "    public var recordings: Int? { get { nil } set {} }\n"),
    ("kind 34 as 36", "StreamMessage.swift", "case fileChunk = 34", "case fileChunk = 36"),
    ("FileChunk offset read at wrong byte", "Files.swift", "let offset = d.readBigEndian(UInt64.self, at: 14 + n)", "let offset = d.readBigEndian(UInt64.self, at: 6 + n)"),
    ("kind 49 as 251 (46 is the camera's)", "StreamMessage.swift", "case fileTransfer = 49", "case fileTransfer = 251"),
    ("frame rates: 30 not a choice", "HostSettings.swift", "public static let maxFPS = [30, 60, 120]", "public static let maxFPS = [60, 120]"),
    ("frame rates: a Mac that says nothing offered 30", "HostSettings.swift", "let takes = Set(offered ?? maxFPSBefore080)", "let takes = Set(offered ?? maxFPS)"),
    ("frame rates: a Mac's own list offered whole", "HostSettings.swift", "return maxFPS.filter(takes.contains)", "return offered ?? maxFPSBefore080"),
    ("frame rates: the key never sent", "HostSettings.swift", "    public var frameRates: [Int]?\n", "    public var frameRates: [Int]? { get { nil } set {} }\n"),
    # Bring Windows to the Desktop (DesktopPick): kind 54, the list's and the hello's desktopPick, kind 54's payload.
    ("kind 54 as 52 (#486's)", "StreamMessage.swift", "case bringToDesktop = 54", "case bringToDesktop = 52"),
    ("desktopPick not on the wire", "Switcher.swift", "    public var desktopPick: Int?\n", "    public var desktopPick: Int? { get { nil } set {} }\n"),
    ("the hello's desktopPick not on the wire", "Compatibility.swift", "    public var desktopPick: Int?\n",
     "    public var desktopPick: Int? { get { nil } set {} }\n"),
    # Start on the Virtual Desktop (DesktopDisplays): the list's and the hello's desktopStart.
    ("desktopStart not on the wire", "Switcher.swift", "    public var desktopStart: Int?\n", "    public var desktopStart: Int? { get { nil } set {} }\n"),
    ("the hello's desktopStart not on the wire", "Compatibility.swift", "    public var desktopStart: Int?\n",
     "    public var desktopStart: Int? { get { nil } set {} }\n"),
    ("desktopStart's generation 2", "DesktopDisplays.swift", "    public static let startGeneration = 1\n", "    public static let startGeneration = 2\n"),
    ("desktopPick's generation 2", "DesktopPick.swift", "    public static let generation = 1\n", "    public static let generation = 2\n"),
    ("kind 54 with both taken", "DesktopPick.swift", "        case (.some, nil): return self\n", "        case (.some, _): return self\n"),
    ("kind 54 with an empty app taken", "DesktopPick.swift", "where !a.isEmpty && a.count <= 255: return self", "where a.count <= 255: return self"),
    ("kind 54 with any app taken", "DesktopPick.swift", "where !a.isEmpty && a.count <= 255: return self", "where !a.isEmpty: return self"),
    # Text focus (kind 64, TextFocus): the hello's and the list's textFocus, the host's message, the device's switch.
    ("kind 64 as 65", "StreamMessage.swift", "    case textFocus = 64", "    case textFocus = 65"),
    ("the hello's textFocus not on the wire", "Compatibility.swift", "    public var textFocus: Int?\n", "    public var textFocus: Int? { get { nil } set {} }\n"),
    ("the list's textFocus not on the wire", "Switcher.swift", "    public var textFocus: Int?\n", "    public var textFocus: Int? { get { nil } set {} }\n"),
    ("textFocus' generation 2", "TextFocus.swift", "    public static let generation = 1\n", "    public static let generation = 2\n"),
    ("a password's field that takes no text", "TextFocus.swift", "        self.secure = editable && secure\n", "        self.secure = secure\n"),
    ("a tap where no text goes", "TextFocus.swift", "        self.tap = editable && tap ? true : nil", "        self.tap = tap ? true : nil"),
    ("a tap said as false", "TextFocus.swift", "        self.tap = editable && tap ? true : nil", "        self.tap = editable && tap"),
    ("the state of a tap a tap", "TextFocus.swift", "    public var state: TextFocus { TextFocus(editable: editable, secure: secure) }", "    public var state: TextFocus { self }"),
    ("a tap forgets the password", "TextFocus.swift", "    public var tapped: TextFocus { TextFocus(editable: editable, secure: secure, tap: true) }",
     "    public var tapped: TextFocus { TextFocus(editable: editable, tap: true) }"),
    ("a message without secure refused", "TextFocus.swift", "try c.decodeIfPresent(Bool.self, forKey: .secure) ?? false", "try c.decode(Bool.self, forKey: .secure)"),
    ("a message without a tap refused", "TextFocus.swift", "try c.decodeIfPresent(Bool.self, forKey: .tap) ?? false", "try c.decode(Bool.self, forKey: .tap)"),
    ("the tap never read", "TextFocus.swift", "try c.decodeIfPresent(Bool.self, forKey: .tap) ?? false", "false"),
    ("an older host taken for one that says it", "TextFocus.swift", "{ (listTextFocus ?? 0) >= generation }", "{ (listTextFocus ?? 1) >= generation }"),
    ("a later host taken for an older one", "TextFocus.swift", "{ (listTextFocus ?? 0) >= generation }", "{ listTextFocus == generation }"),
    ("text focus' stop read as on", "TextFocus.swift", "        return ask.stop != true\n", "        return true\n"),
    ("text focus' ask's cap ignored", "TextFocus.swift", "guard payload.count <= maxPayload, let ask", "guard let ask"),
    ("text focus' stop of false sent", "TextFocus.swift", "{ self.stop = stop == true ? true : nil }", "{ self.stop = stop }"),
]
caught = 0
for name, file, old, new in MUTANTS:
    with tempfile.TemporaryDirectory() as t:
        src = os.path.join(t, "StreamProtocol"); shutil.copytree(os.path.join(WT, "Sources/StreamProtocol"), src)
        path = os.path.join(src, file); text = open(path).read()
        if text.count(old) != 1:
            print(f"{name}: NOT APPLIED (pattern found {text.count(old)} times)"); continue
        open(path, "w").write(text.replace(old, new, 1))
        files = [os.path.join(src, f) for f in sorted(os.listdir(src)) if f.endswith(".swift")]
        exe = os.path.join(t, "check")
        c = subprocess.run(["swiftc", "-O", *files, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile\n{c.stderr[:400]}"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=300)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({failed[0][:90] if failed else f'exit status {r.returncode}'})")
        else:
            print(f"{name}: NOT CAUGHT")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
