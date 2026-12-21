import AVFAudio
import Foundation
import StreamProtocol
import SwiftUI
import UIKit

// MARK: - This device's microphone as Sill Microphone on the Mac (docs/microphone-plan.md §3.3, §3.5)
//
// The glue between MicrophonePolicy's device rule and what reads the microphone: each change that bears on it
// (the switch, the permission, the Mac's list and kind 16, this window in front or not and chosen or not, a call)
// runs `microphoneUpdate`, which steps this connection's DeviceLink (the offers, the claim, the end) and starts or
// stops the recording (MicrophoneCapture, and the window's sound engine in its voice mode). The switch is the
// app's (MicrophoneSwitch), off at every launch; the window it records from is MicrophoneHub's choice.

/// Share Microphone: the app's one switch, off at every launch, kept through reconnects and moves while Sill runs
/// and never stored (the plan's open question 5); the microphone's permission as iOS reports it; and whether the
/// person's turning it on still owes the Mac a claim. Main thread.
final class MicrophoneSwitch: ObservableObject {
    static let shared = MicrophoneSwitch()
    static let changed = Notification.Name("SillMicrophoneSwitchChanged")

    @Published private(set) var on = false
    @Published private(set) var permission: MicrophonePolicy.Permission
    /// The person turned the switch on and no offer has gone since: the next one claims the Mac's microphone.
    private(set) var claimOwed = false
    /// The permission is being asked: the switch shows on meanwhile.
    @Published private(set) var asking = false

    private init() {
        permission = Self.readPermission()
        #if DEBUG
        // `-SillMicPermission granted|denied`: the permission as if iOS said it, with no prompt (the harness).
        switch UserDefaults.standard.string(forKey: "SillMicPermission") {
        case "granted"?: permission = .granted
        case "denied"?: permission = .denied
        default: break
        }
        // `-SillMicOn 1`: the switch on at launch, as if the person had turned it on.
        if UserDefaults.standard.bool(forKey: "SillMicOn"), permission == .granted { on = true; claimOwed = true }
        #endif
    }

    static func readPermission() -> MicrophonePolicy.Permission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return .granted
        case .denied: return .denied
        default: return .undetermined
        }
    }

    /// The row's switch. On: asks for the permission the first time (only here, never at launch or at a
    /// connection: the plan's rule 4); refused, it goes back off and the row says why with a button to Settings.
    func set(_ wanted: Bool) {
        guard wanted != on || asking else { return }
        if !wanted {
            on = false; claimOwed = false; asking = false
            announce()
            return
        }
        #if DEBUG
        let standIn = UserDefaults.standard.string(forKey: "SillMicPermission") != nil
        #else
        let standIn = false
        #endif
        if !standIn { permission = Self.readPermission() }
        switch permission {
        case .granted:
            on = true; claimOwed = true
            announce()
        case .denied:
            on = false
            announce()
        case .undetermined:
            asking = true
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async { [self] in
                    asking = false
                    permission = granted ? .granted : .denied
                    on = granted
                    claimOwed = granted
                    #if DEBUG
                    print("mic: the permission \(granted ? "granted" : "refused")")
                    #endif
                    announce()
                }
            }
        }
    }

    /// The claim went with an offer.
    func claimSpent() { claimOwed = false }

    #if DEBUG
    /// The harness's photos (`-SillMicCase`): the switch and the permission as the case has them, nothing asked.
    func debugSet(on: Bool, permission: MicrophonePolicy.Permission) {
        self.permission = permission
        self.on = on && permission == .granted
        claimOwed = false
        announce()
    }
    #endif

    /// Sill came back to the front: the permission may have changed in Settings meanwhile.
    func reread() {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "SillMicPermission") != nil { return }
        #endif
        let p = Self.readPermission()
        guard p != permission else { return }
        permission = p
        if p == .denied, on { on = false; claimOwed = false }
        announce()
    }

    private func announce() {
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }
}

/// Which of Sill's windows the microphone goes from (MicrophonePolicy.chosen: the one used last among those in
/// front whose Mac takes it), so two Macs never both get it and one session never has two engines; and each
/// window told when anything bearing on its microphone changed. One per process, as PictureInPictureHub is.
/// Main thread.
final class MicrophoneHub {
    static let shared = MicrophoneHub()
    #if DEBUG
    /// The harness's photos (`-SillMicCase window|noinput`): every window hears that another sends the microphone,
    /// or that no microphone is there.
    static var debugOtherWindow = false
    static var debugNoInput = false
    #endif

    private struct Entry {
        weak var client: StreamClient?
        weak var window: UIWindow?
        let id: Int
        var frontSince: Double?
    }
    private var entries: [Entry] = []
    private var nextID = 1
    private var chosen: Int?
    private var observers: [NSObjectProtocol] = []

    private init() {
        for name in [UIScene.willConnectNotification, UIScene.didDisconnectNotification, UIScene.didActivateNotification,
                     UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification,
                     UIScene.willEnterForegroundNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.async { self?.update() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: MicrophoneSwitch.changed, object: nil, queue: .main) { [weak self] _ in
            self?.update()
        })
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MicrophoneSwitch.shared.reread()
            self?.update()
        })
    }

    /// A session's screen moved into `window` (nil: out of every window).
    func session(_ client: StreamClient, window: UIWindow?) {
        let kept = entries.first { $0.client === client }
        entries.removeAll { $0.client == nil || $0.client === client }
        if let window {
            let id: Int
            if let kept { id = kept.id } else { id = nextID; nextID += 1 }
            entries.append(Entry(client: client, window: window, id: id, frontSince: kept?.window === window ? kept?.frontSince : nil))
        } else {
            client.microphoneChosen(false, otherWindow: false)
        }
        update()
    }

    /// The person used `client`'s window: with several windows the choice may move to it.
    func used(_ client: StreamClient) {
        guard entries.count > 1, let entry = entries.first(where: { $0.client === client }), entry.id != chosen else { return }
        update()
    }

    /// Lists the windows afresh, chooses, and tells each whether it is the one.
    func update() {
        let now = ProcessInfo.processInfo.systemUptime
        entries.removeAll { $0.client == nil || $0.window == nil }
        var windows: [MicrophonePolicy.Window] = []
        for i in entries.indices {
            guard let client = entries[i].client, let window = entries[i].window else { continue }
            let front = window.windowScene?.activationState == .foregroundActive
            if !front { entries[i].frontSince = nil } else if entries[i].frontSince == nil { entries[i].frontSince = now }
            let used = DeviceIdlePolicy.lastUse(.init(input: client.lastPersonInputAt, control: client.lastActionAt,
                                                      session: client.personSessionAt, front: entries[i].frontSince))
            windows.append(MicrophonePolicy.Window(id: entries[i].id, foregroundActive: front,
                                                   takes: MicrophonePolicy.macTakes(client.microphoneInputs), lastUsedAt: used))
        }
        #if DEBUG
        let was = chosen
        #endif
        chosen = MicrophonePolicy.chosen(windows, previous: chosen)
        #if DEBUG
        if chosen != was, entries.count > 1 { print("mic: window \(chosen.map(String.init) ?? "none") of \(entries.count) sends the microphone") }
        #endif
        let anyChosen = chosen != nil
        for entry in entries {
            // A window the hub never saw (the mock, a session not on screen yet) counts as chosen: it is alone.
            var other = anyChosen && entry.id != chosen
            #if DEBUG
            if Self.debugOtherWindow { other = true }
            #endif
            entry.client?.microphoneChosen(entry.id == chosen || !anyChosen && entries.count == 1, otherWindow: other)
        }
    }
}

extension StreamClient {
    /// The device rule's inputs as this session has them now (MicrophonePolicy.Device). Main thread.
    var microphoneInputs: MicrophonePolicy.Device {
        var d = MicrophonePolicy.Device()
        let sw = MicrophoneSwitch.shared
        d.switchOn = micButton.sharing(manual: sw.on)
        d.permission = sw.permission
        d.connected = connected
        d.list = hostMicrophone
        d.locked = lockWhy != nil
        d.state = micState
        d.foreground = sceneInFront
        d.chosen = micChosen
        d.interrupted = micInterrupted
        d.inputAvailable = !micInputFailed && (MicrophoneCapture.source == .tone || AVAudioSession.sharedInstance().isInputAvailable)
        #if DEBUG
        if MicrophoneHub.debugNoInput { d.inputAvailable = false }
        if MicrophoneHub.debugOtherWindow { d.chosen = false }
        #endif
        return d
    }

    // The desktop has no text size to adjust. Keep the same slot while on, even after picking a window.
    var showsMicButton: Bool {
        micTap != nil || (active == .desktop && !macLocked && micState?.defaultInput != nil)
    }
    var micButtonLabel: String {
        if skydiveTap, let micTap {
            return micTap.selected && micState?.skydive == "listening" && micRecording ? "Listening" : "Wait…"
        }
        if let micTap { return micTap.selected ? "Mic on" : "Wait…" }
        return micRecording ? "Shared" : "Mic"
    }
    var micButtonSymbol: String { micTap != nil || micRecording ? "mic.fill" : "mic" }
    var micButtonSpoken: String {
        if skydiveTap, micTap != nil { return "Stop talking to Skydive" }
        return micTap == nil ? "Use this microphone as the Mac’s default input" : "Stop sharing and restore the Mac’s microphone"
    }

    func toggleMicInput() {
        noteAction()
        if micTap != nil || micButton.permissionID != nil { endMicTap(); return }
        if micState?.skydive == "ready" { chooseMicAction = true }
        else { beginMicAction(skydive: false) }
    }

    func beginMicAction(skydive: Bool) {
        guard showsMicButton, micTap == nil, micButton.permissionID == nil,
              !skydive || micState?.skydive == "ready" else { return }
        let sw = MicrophoneSwitch.shared
        sw.reread()
        guard !sw.asking else { return }
        skydiveTap = skydive
        if sw.permission == .undetermined {
            let mark = micButton.ask()
            AVAudioApplication.requestRecordPermission { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.micButton.permissionID == mark else { return }
                    sw.reread()
                    self.micButton.answer(mark)
                    self.finishMicPermission()
                }
            }
        } else { beginMicTap() }
    }

    private func finishMicPermission() {
        if micButton.permissionID != nil, micButton.takeAnswer(foreground: sceneInFront) { beginMicTap() }
    }

    private func beginMicTap() {
        let sw = MicrophoneSwitch.shared
        guard sw.permission == .granted else {
            micTapError = "Allow Sill to use the microphone in Settings."
            return
        }
        guard !skydiveTap || micState?.skydive == "ready" else {
            skydiveTap = false
            micTapError = "Skydive is no longer available on the Mac."
            return
        }
        micInputFailed = false
        var d = microphoneInputs
        d.switchOn = true
        var tap = MicrophonePolicy.InputTap()
        guard tap.update(d, streaming: active != .none) == .keep else {
            micTapError = "The microphone isn’t available. Try again with Sill in front."
            return
        }
        micButton.begin(tap)
        // Only this user action claims the default. Even an existing manual offer needs a new claim.
        microphoneUpdate(tapped: true)
        if skydiveTap {
            DispatchQueue.main.asyncAfter(deadline: .now() + 14) { [weak self, token = tap.token] in
                guard let self, self.micTap?.token == token,
                      self.micState?.skydive != "listening" || !self.micRecording else { return }
                let detail = self.micRecording ? self.micCapture?.diagnostic : nil
                self.endMicTap()
                self.micTapError = detail ?? "Skydive didn’t start listening. Check its microphone and the Mac’s Sound settings."
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self, token = tap.token] in
            guard let self, self.micTap?.token == token, self.micTap?.selected == false else { return }
            self.endMicTap()
            self.micTapError = "The Mac didn’t confirm the microphone change."
        }
    }

    /// A lock or loss of microphone support can stop a tap without an end message.
    /// Cancel before clearing the button so resuming the same link cannot send it.
    private func clearMicTap() {
        chooseMicAction = false
        skydiveTap = false
        if micTap != nil { sessionLink.cancelWaitingMicTap() }
        micButton.stop(manual: MicrophoneSwitch.shared.on)
    }

    func endMicTap() {
        guard micTap != nil || micButton.permissionID != nil else { return }
        clearMicTap()
        microphoneUpdate()
    }

    /// The hub's word, at each look (a scene in front or not, the switch, a window used): this window is the one
    /// the microphone goes from, or another window of Sill's is. The rule steps every time, since a scene leaving
    /// the front changes no choice but stops the recording.
    func microphoneChosen(_ chosen: Bool, otherWindow: Bool) {
        if micChosen != chosen { micChosen = chosen }
        if micOtherWindow != otherWindow { micOtherWindow = otherWindow }
        if !MicrophoneSwitch.shared.on, micButton.manualPaused { micButton.resumeManual() }
        // Consume the reply on the first foreground activation, even if another
        // window won the microphone. A later click must not spend an earlier tap.
        finishMicPermission()
        microphoneUpdate()
    }

    /// Each window list's `microphone` and `locked`.
    func hostMicrophoneChanged(_ value: Int?) {
        if hostMicrophone != value { hostMicrophone = value }
        MicrophoneHub.shared.update()
        microphoneUpdate()
    }

    /// Each kind 16's `microphone` (nil from a Mac without one, and while the Mac is locked).
    func microphoneStateChanged(_ state: MicrophoneState?) {
        #if DEBUG
        if micState != state { print("mic: the Mac says \(state.map { $0.state + ($0.device.map { " (\($0))" } ?? "") } ?? "nothing")") }
        #endif
        let micStateBeforeUpdate = micState?.skydive
        if micState != state { micState = state }
        if skydiveTap, let tap = micTap, state?.inputRequest == tap.token, state?.skydive == "failed" {
            endMicTap()
            micTapError = "Check Skydive on the Mac. Open it in ChatGPT, check the microphone and verify the Control-Space shortcut."
            return
        }
        if state?.skydive == "check", micStateBeforeUpdate != "check" {
            micTapError = "Check Skydive’s microphone on the Mac. Sill couldn’t confirm mute and has paused input restoration."
        }
        microphoneUpdate()
    }

    /// A new session connection (not a move): what the last one offered and said is over.
    func microphoneSessionStarted() {
        clearMicTap()
        micDeviceLink = MicrophonePolicy.DeviceLink()
        micState = nil
        microphoneUpdate()
    }

    /// A move's hand-over: the new connection starts its link afresh, so the offer goes again on it, with the
    /// recording's epoch when one runs (the Mac goes on with it); kind 16 stays as the last connection said until
    /// the new one says, so the recording goes on through the move.
    func microphoneMoved() {
        // A hand-over is not a new tap. Keep manual sharing, but release a borrowed input.
        clearMicTap()
        micDeviceLink = MicrophonePolicy.DeviceLink()
        #if DEBUG
        if micRecording { print("mic: format again after the move (epoch \(micCapture?.format?.format.epoch ?? -1))") }
        #endif
        microphoneUpdate()
    }

    /// The session ended: no recording, nothing more sent.
    func microphoneSessionEnded() {
        clearMicTap()
        if micRecording { stopMicrophone(why: "the session ended") }
        micDeviceLink = MicrophonePolicy.DeviceLink()
        micState = nil
        hostMicrophone = nil
        // A late packet on the capture queue can only update the old session's time.
        microphoneActivity = MicrophoneActivity()
    }

    /// The rule, stepped: this connection's offers and ends go out, and the recording starts or stops. Main thread.
    func microphoneUpdate(tapped: Bool = false) {
        var d = microphoneInputs
        if var tap = micTap {
            switch tap.update(d, streaming: active != .none) {
            case .keep:
                if tap != micTap { micButton.begin(tap) }
            case .failed, .stop:
                if d.state?.inputRequest == tap.token, !tap.selected, d.state?.defaultInput == false {
                    micTapError = "The Mac couldn’t select Sill Microphone. Check Sound settings on the Mac."
                }
                clearMicTap()
                d = microphoneInputs
            }
        }
        let claim = tapped || (micTap == nil && MicrophoneSwitch.shared.claimOwed)
        let step = micDeviceLink.step(d, claimOwed: claim, inputRequest: tapped ? micTap?.token : nil)
        if step.claimed { MicrophoneSwitch.shared.claimSpent() }
        for m in step.send { sendMicrophone(m) }
        let records = MicrophonePolicy.records(d)
        if records, !micRecording {
            startMicrophone()
        } else if !records, micRecording {
            let why = d.foreground ? (d.interrupted ? "a call" : !d.switchOn ? "the switch" : "the Mac's word") : "in the background"
            stopMicrophone(why: why)
        }
    }

    /// A type 1 or 3 on the session's link, in order with everything else this device sends; an offer while a
    /// recording runs carries its epoch's format, so a move's new connection goes on with the same epoch.
    private func sendMicrophone(_ m: MicrophoneMessage) {
        var message = m
        if case .format(let f) = m, micRecording, let current = micCapture?.format {
            var offer = f
            offer.format = current.format
            message = .format(offer)
        }
        if skydiveTap, case .format(var offer) = message, offer.inputRequest != nil,
           micState?.skydive == "ready" {
            offer.skydive = true
            message = .format(offer)
        }
        guard let payload = message.serialized() else { return }
        if case .format(let offer) = message, offer.inputRequest != nil {
            let frame = StreamMessage(kind: .microphone, timestamp: Date().timeIntervalSince1970,
                                      isKeyframe: false, payload: payload)
            sessionLink.send(frame.serialized(), micTap: true)
        } else {
            if case .end = message { sessionLink.cancelWaitingMicTap() }
            send(.microphone, payload: payload)
        }
        #if DEBUG
        switch message {
        case .format(let f): print("mic: offer\(f.claim == true ? " (claim)" : "")\(f.pause.map { " paused: \($0)" } ?? "")\(f.isEpoch ? " with epoch \(f.format.epoch ?? -1)" : "")")
        case .end: print("mic: end")
        case .packets: break
        }
        #endif
    }

    private func startMicrophone() {
        let capture = micCapture ?? MicrophoneCapture()
        micCapture = capture
        let link = sessionLink
        let activity = microphoneActivity
        capture.onMessage = { message, kind in
            switch kind {
            case .format: link.send(message.serialized())          // in order, as every type 1 goes
            case .packets:
                let sent = link.sendMicrophone(message.serialized(), unsentAtMost: MicrophonePolicy.maxUnsentMessages)
                #if DEBUG
                if sent == .behind { print("mic: skipped a message (\(Int(MicrophonePolicy.maxUnsentSeconds * 1000)) ms unsent)") }
                #endif
                if sent == .sent, activity.sent(at: ProcessInfo.processInfo.systemUptime) {
                    DispatchQueue.main.async { DeviceIdleTimer.shared.used() }
                }
            }
        }
        micRecording = true
        if MicrophoneCapture.source == .microphone && !skydiveTap {
            sound.setMicrophone(capture.tap)
        }
        capture.start(independent: skydiveTap)
    }

    private func stopMicrophone(why: String) {
        micRecording = false
        if MicrophoneCapture.source == .microphone { sound.setMicrophone(nil) }
        micCapture?.stop()
        #if DEBUG
        print("mic: off (\(why))")
        #endif
    }

    /// The session's audio interruptions, for the microphone's pause, and the voice engine's failure to start. From
    /// init.
    func observeMicrophoneInterruptions() {
        sound.onMicrophoneFailed = { [weak self] reason in
            guard let self else { return }
            #if DEBUG
            print("mic: no microphone to record from (\(reason))")
            #endif
            self.micInputFailed = true
            self.microphoneUpdate()
        }
        // The failure is tried again when the switch is turned on again, when Sill comes back to the front, or after an
        // interruption ends.
        NotificationCenter.default.addObserver(forName: MicrophoneSwitch.changed, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.micInputFailed, MicrophoneSwitch.shared.on else { return }
            self.micInputFailed = false
            self.microphoneUpdate()
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.micInputFailed else { return }
            self.micInputFailed = false
            self.microphoneUpdate()
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            self?.microphoneInterrupted(type == .began)
        }
    }

    /// An audio interruption (a call, another app's recording) pauses the microphone until it ends. Main thread.
    func microphoneInterrupted(_ began: Bool) {
        guard micInterrupted != began else { return }
        micInterrupted = began
        if !began { micInputFailed = false }
        #if DEBUG
        print(began ? "mic: paused (interruption)" : "mic: interruption over")
        #endif
        microphoneUpdate()
    }

    /// The row as the rule words it, for the Settings panel. Main thread.
    var microphoneRow: MicrophonePolicy.Row {
        MicrophonePolicy.row(microphoneInputs, hostVersion: hostVersion, mac: macName.isEmpty ? "the Mac" : macName,
                             device: StreamClient.deviceWord, otherWindow: micOtherWindow)
    }
}

/// The sign over the stream while the Mac hears this device's microphone (docs/microphone-plan.md §8): while this
/// window records and the Mac says `inUse`, a small capsule with the microphone and its word in the corner across
/// from the recording light, over both stream screens and Full Screen. Never hidden by a setting: it is how the
/// person sees, in Sill itself, that their microphone is live on the Mac (iOS's own dot is gone in Full Screen).
struct MicrophoneLight: View {
    @ObservedObject var client: StreamClient

    /// The harness's photos (`-SillMicCase inuse`): the mock records nothing, so the sign is shown as if it did.
    #if DEBUG
    static var debugShown = false
    #else
    static let debugShown = false
    #endif

    var body: some View {
        if client.micRecording || Self.debugShown, client.micState?.state == MicrophoneState.inUse {
            HStack(spacing: 5) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(MicrophonePolicy.Copy.light)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.black.opacity(0.55), in: Capsule())
            .foregroundStyle(Color.orange)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(MicrophonePolicy.Copy.lightSpoken(mac: client.macName.isEmpty ? "Your Mac" : client.macName))
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .allowsHitTesting(false)
        }
    }
}
