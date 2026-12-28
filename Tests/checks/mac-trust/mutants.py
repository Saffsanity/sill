"""Mutants of MacTrust (iOSClient/MacTrust.swift) and of the door it stands at (iOSClient/SessionLink.swift): each must
compile and make mac-trust/main.swift fail. usage: mutants.py ROOT"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import module
T = "iOSClient/MacTrust.swift"
L = "iOSClient/SessionLink.swift"
S = "Sources/StreamProtocol/SyncPlanner.swift"
PROVEN = "        return paired.first { !$0.revoked && $0.key == key }?.macID\n"
M = [
    # Which Mac it is.
    ("any Mac proven once one is paired", T, PROVEN, "        return paired.first { !$0.revoked && $0.key != nil }?.macID\n"),
    ("a Mac that removed this device proven", T, PROVEN, "        return paired.first { $0.key == key }?.macID\n"),
    ("no key matches a record without one", T, "        guard let key = connectionKey, key.count == 32 else { return nil }\n", "        let key = connectionKey\n"),
    ("a short key matches", T, "        guard let key = connectionKey, key.count == 32 else { return nil }\n", "        guard let key = connectionKey else { return nil }\n"),
    # The doors, out.
    ("the password to any Mac", T, "        case .unlockTyping, .camera, .microphone, .fileTransfer, .fileChunk:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends.",
     "        case .unlockTyping: return .any\n        case .camera, .microphone, .fileTransfer, .fileChunk:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends."),
    ("the camera to any Mac", T, "        case .unlockTyping, .camera, .microphone, .fileTransfer, .fileChunk:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends.",
     "        case .camera: return .any\n        case .unlockTyping, .microphone, .fileTransfer, .fileChunk:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends."),
    ("the microphone to any Mac", T, "        case .unlockTyping, .camera, .microphone, .fileTransfer, .fileChunk:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends.",
     "        case .microphone: return .any\n        case .unlockTyping, .camera, .fileTransfer, .fileChunk:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends."),
    ("files to any Mac", T, "        case .unlockTyping, .camera, .microphone, .fileTransfer, .fileChunk:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends.",
     "        case .fileTransfer, .fileChunk: return .any\n        case .unlockTyping, .camera, .microphone:\n            return .proven\n        // Pairing has a connection of its own; the rest only a Mac sends."),
    ("the person's input only to a proven Mac", T, "        case .selectSource, .launchApp, .bringToDesktop, .nextDisplay, .windowCommand, .input, .pen, .touches, .gesture, .gamepad,\n             .dictatedBreak, .fetchMenu, .pressMenuItem, .changeSettings, .pairingWanted:\n            return .any",
     "        case .selectSource, .launchApp, .bringToDesktop, .nextDisplay, .windowCommand, .input, .pen, .touches, .gesture, .gamepad,\n             .dictatedBreak, .fetchMenu, .pressMenuItem, .changeSettings, .pairingWanted:\n            return .proven"),
    ("a kind only a Mac sends goes out", T, ".audio, .unknown:\n            return .never\n        }\n    }\n\n    /// What of a Mac's messages is heard.",
     ".audio, .unknown:\n            return .any\n        }\n    }\n\n    /// What of a Mac's messages is heard."),
    ("a message of no known kind goes out", T, "        guard let first, let kind = StreamMessageKind(rawValue: first) else { return false }", "        guard let first, let kind = StreamMessageKind(rawValue: first) else { return true }"),
    ("the doors open to any", T, "        case .proven: return proven()\n", "        case .proven: return true\n"),
    ("the doors shut to all", T, "        case .proven: return proven()\n", "        case .proven: return false\n"),
    # In.
    ("a key's shortcut or address to any Mac", T, "        case .identityProof, .macKey:\n            return .proven\n        // This device's own", "        case .macKey:\n            return .any\n        case .identityProof:\n            return .proven\n        // This device's own"),
    ("any Mac's answers to the keys heard", T, "        case .macKey:\n            return .proven\n        // Pairing", "        case .macKey:\n            return .any\n        // Pairing"),
    ("any Mac's copies heard", T, "        case .clipboard, .fileTransfer, .fileChunk, .camera, .unlockTyping:\n            return .proven\n", "        case .clipboard: return .any\n        case .fileTransfer, .fileChunk, .camera, .unlockTyping:\n            return .proven\n"),
    ("any Mac's files and plan heard", T, "        case .clipboard, .fileTransfer, .fileChunk, .camera, .unlockTyping:\n            return .proven\n", "        case .fileTransfer, .fileChunk: return .any\n        case .clipboard, .camera, .unlockTyping:\n            return .proven\n"),
    ("any Mac's wish for the camera heard", T, "        case .clipboard, .fileTransfer, .fileChunk, .camera, .unlockTyping:\n            return .proven\n", "        case .camera: return .any\n        case .clipboard, .fileTransfer, .fileChunk, .unlockTyping:\n            return .proven\n"),
    ("the goodbye heard only from a proven Mac", T, "        case .hostSettings, .macInfo, .goodbye, .gamepad, .dictatedBreak:\n            return .any", "        case .goodbye: return .proven\n        case .hostSettings, .macInfo, .gamepad, .dictatedBreak:\n            return .any"),
    # The Mac's word.
    ("its word that it is paired believed", T, "        if s.sessionPaired != nil { s.sessionPaired = false }\n", ""),
    ("an older Mac's silence read as unpaired", T, "        if s.sessionPaired != nil { s.sessionPaired = false }\n", "        s.sessionPaired = false\n"),
    ("its wish for the camera believed", T, "        s.camera = CameraState(state: CameraState.unpaired)\n", ""),
    ("its wish for the microphone believed", T, "        s.microphone = MicrophoneState(state: MicrophoneState.unpaired)\n", ""),
    ("the camera read as off, not unpaired", T, "        s.camera = CameraState(state: CameraState.unpaired)\n", "        s.camera = CameraState(state: CameraState.off)\n"),
    ("a proven Mac read as unpaired", T, "        guard !proven else { return state }\n", ""),
    ("the camera offered before its word", T, "proven ? nil : CameraState(state: CameraState.unpaired)", "nil"),
    ("the microphone offered before its word", T, "proven ? nil : MicrophoneState(state: MicrophoneState.unpaired)", "nil"),
    ("the folder's row never says to pair", S, "        guard paired else { return .refused(FileReason.notPaired.rawValue) }\n", ""),
    # The camera's and the microphone's Mac.
    ("on for every Mac", T, "    func isFor(_ key: Data?) -> Bool { key != nil && self.key == key }", "    func isFor(_ key: Data?) -> Bool { self.key != nil }"),
    ("off reads as on for no Mac", T, "    func isFor(_ key: Data?) -> Bool { key != nil && self.key == key }", "    func isFor(_ key: Data?) -> Bool { self.key == key }"),
    ("stays on at another Mac", T, "        guard let key, key != started, !live.contains(key) else { return false }\n        self.key = nil\n        return true", "        return false"),
    ("goes off at the same Mac", T, "        guard let key, key != started, !live.contains(key) else { return false }", "        guard let key, !live.contains(key) else { return false }"),
    ("another window's session does not keep it", T, "        guard let key, key != started, !live.contains(key) else { return false }", "        guard let key, key != started else { return false }"),
    ("off, but still on for it", T, "        self.key = nil\n        return true", "        return true"),
    ("turned off, but still on", T, "{ self.key = on ? key : nil }", "{ self.key = key }"),
    # SessionLink's door.
    ("every connection proven", L, "    private var provenLocked: Bool { current.map { c in provenOn.contains { $0 === c } } ?? false }", "    private var provenLocked: Bool { true }"),
    ("proven once, proven for every connection", L, "    private var provenLocked: Bool { current.map { c in provenOn.contains { $0 === c } } ?? false }", "    private var provenLocked: Bool { !provenOn.isEmpty }"),
    ("no longer proven, still served", L, "        provenOn.removeAll { $0 === c || $0 !== current }\n        if yes", "        if yes"),
    ("a move drops the proof before it takes over", L, "        provenOn.removeAll { $0 === c || $0 !== current }\n", "        provenOn = []\n"),
    ("a connection set again keeps its old proof", L, "            provenOn.removeAll { $0 !== newValue }\n", ""),
    ("the door open for what send carries", L, "        lock.lock(); defer { lock.unlock() }\n        guard mayGoLocked(data) else { return }\n", "        lock.lock(); defer { lock.unlock() }\n"),
    ("the door open for a camera frame", L, "        guard fences.isEmpty, holding == nil, let c = current, mayGoLocked(data) else { return false }\n        handLocked(data, .camera, to: c)", "        guard fences.isEmpty, holding == nil, let c = current else { return false }\n        handLocked(data, .camera, to: c)"),
    ("the door open for the microphone", L, "        guard let c = current, mayGoLocked(data) else { return .noConnection }\n", "        guard let c = current else { return .noConnection }\n"),
    ("the door open for a file", L, "        guard current === c, mayGoLocked(data) else { return .gone }\n", "        guard current === c else { return .gone }\n"),
    ("the door open for the identity's proof", L, "guard MacTrust.sends(data.first, proven: provenOn.contains { $0 === c }) else { return }", "guard data.first != nil else { return }"),
    ("the identity's proof waits for the next connection", L, "guard MacTrust.sends(data.first, proven: provenOn.contains { $0 === c }) else { return }", "guard MacTrust.sends(data.first, proven: provenOn.contains { $0 === c }) else { return }\n        if holding != nil { waiting.append(data); return }"),
    ("the identity's proof to any Mac", T, "        case .identityProof, .macKey:\n            return .proven\n", "        case .identityProof:\n            return .any\n        case .macKey:\n            return .proven\n"),
    ("what waited not asked again", L, "for data in out where mayGoLocked(data) {", "for data in out {"),
]
sys.exit(0 if module.mutate("mac-trust", M, sys.argv[1]) else 1)
