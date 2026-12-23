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
                                                   takes: MicrophonePolicy.macTakes(client.microphoneInputs)
                                                       && (client.sharesMicrophone || !MicrophoneSwitch.shared.on), lastUsedAt: used))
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
        d.switchOn = sharesMicrophone      // on, and on for this session's Mac (SharedWith)
        d.permission = sw.permission
        d.connected = connected
        d.list = hostMicrophone
        d.locked = lockWhy != nil
        d.state = micState
        d.foreground = sceneInFront
        d.chosen = micChosen
        d.interrupted = micHold.interrupted
        d.inputAvailable = !micHold.failed && !micHold.rests && (MicrophoneCapture.source == .tone || AVAudioSession.sharedInstance().isInputAvailable)
        #if DEBUG
        if MicrophoneHub.debugNoInput { d.inputAvailable = false }
        if MicrophoneHub.debugOtherWindow { d.chosen = false }
        #endif
        return d
    }

    /// The hub's word, at each look (a scene in front or not, the switch, a window used): this window is the one
    /// the microphone goes from, or another window of Sill's is. The rule steps every time, since a scene leaving
    /// the front changes no choice but stops the recording.
    func microphoneChosen(_ chosen: Bool, otherWindow: Bool) {
        if micChosen != chosen { micChosen = chosen }
        if micOtherWindow != otherWindow { micOtherWindow = otherWindow }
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
        if micState != state { micState = state }
        microphoneUpdate()
    }

    /// A new session connection (not a move): what the last one offered and said is over, and so is a call or a failure
    /// it knew of: its microphone is tried afresh.
    func microphoneSessionStarted() {
        micDeviceLink = MicrophonePolicy.DeviceLink()
        micState = nil
        micStarts = DeviceMicrophone.Starts()
        _ = micHold.lookAgain()
        microphoneUpdate()
    }

    /// A move's hand-over: the new connection starts its link afresh, so the offer goes again on it, with the
    /// recording's epoch when one runs (the Mac goes on with it); kind 16 stays as the last connection said until
    /// the new one says, so the recording goes on through the move.
    func microphoneMoved() {
        micDeviceLink = MicrophonePolicy.DeviceLink()
        #if DEBUG
        if micRecording { print("mic: format again after the move (epoch \(micCapture?.format?.format.epoch ?? -1))") }
        #endif
        microphoneUpdate()
    }

    /// The session ended: no recording, nothing more sent.
    func microphoneSessionEnded() {
        if micRecording { stopMicrophone(why: "the session ended") }
        micDeviceLink = MicrophonePolicy.DeviceLink()
        micState = nil
        hostMicrophone = nil
    }

    /// The device rule's inputs as the offer and the row say them (DeviceMicrophone.Hold.told): `microphoneInputs`, with
    /// a call that is only being tried again still said while its engine starts.
    private func microphoneTold(starting: Bool) -> MicrophonePolicy.Device {
        var d = microphoneInputs
        switch micHold.told(starting: starting) {
        case .call?: d.interrupted = true
        case .noMicrophone?, .restless?: d.inputAvailable = false
        case nil: break
        }
        return d
    }

    /// The rule, stepped: this connection's offers and ends go out, and the recording starts or stops. Main thread.
    func microphoneUpdate() {
        let d = microphoneInputs
        let records = MicrophonePolicy.records(d)
        if records, !micRecording, !micStarts.start(at: ProcessInfo.processInfo.systemUptime) {
            // The Mac stopped and started it over and over: it rests, the Mac hears a pause, and it is tried again later.
            #if DEBUG
            print("mic: started \(DeviceMicrophone.Starts.limit) times in \(Int(DeviceMicrophone.Starts.span)) s at the Mac's word: it rests \(Int(DeviceMicrophone.Starts.rest)) s")
            #endif
            micHold.startedTooOften()
            microphoneUpdate()
            microphoneLooksLater()
            return
        }
        let step = micDeviceLink.step(microphoneTold(starting: records && !micRuns), claimOwed: MicrophoneSwitch.shared.claimOwed)
        if step.claimed { MicrophoneSwitch.shared.claimSpent() }
        for m in step.send { sendMicrophone(m) }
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
            message = .format(MicrophoneFormat(format: current.format, claim: f.claim, pause: f.pause))
        }
        guard let payload = message.serialized() else { return }
        send(.microphone, payload: payload)
        #if DEBUG
        switch message {
        case .format(let f): print("mic: offer\(f.claim == true ? " (claim)" : "")\(f.pause.map { " paused: \($0)" } ?? "")\(f.isEpoch ? " with epoch \(f.format.epoch ?? -1)" : "")")
        case .end: print("mic: end")
        case .packets: break
        }
        #endif
    }

    /// This window's capture, made at its first recording. Its way out is set here, once, before its queue first runs:
    /// set again at each start, it was written on the main thread while a last buffer of the recording before could still
    /// be going out through it on the capture's queue.
    private func microphoneCapture() -> MicrophoneCapture {
        if let made = micCapture { return made }
        let capture = MicrophoneCapture()
        micCapture = capture
        let link = sessionLink, meter = capture.meter
        capture.onMessage = { message, kind in
            switch kind {
            case .format: link.send(message.serialized())          // in order, as every type 1 goes
            case .packets:
                let sent = link.sendMicrophone(message.serialized(), unsentAtMost: MicrophonePolicy.maxUnsentMessages)
                #if DEBUG
                if sent == .behind { print("mic: skipped a message (\(Int(MicrophonePolicy.maxUnsentSeconds * 1000)) ms unsent)") }
                #endif
                meter.sent(sent == .sent)
            }
        }
        return capture
    }

    /// Asks for the voice engine; the recording begins once it runs (`microphoneRunning`), so a start that fails (a call
    /// still on) sends the Mac nothing and shows no sign.
    private func startMicrophone() {
        let capture = microphoneCapture()
        micRecording = true
        if MicrophoneCapture.source == .microphone { sound.setMicrophone(capture.tap) } else { microphoneRunning() }
    }

    /// The voice engine runs (the test tone needs none), or runs again in a new configuration: the capture begins its epoch,
    /// whose format goes first, and the device stays awake from here on (DeviceMicrophone.lastUse). Whatever call held the
    /// microphone is over, and the Mac hears so before the epoch. Main thread.
    private func microphoneRunning() {
        guard micRecording else { return }
        micLookWork?.cancel(); micLookWork = nil
        guard !micRuns else { return }
        micRuns = true
        if micHold.why != nil {
            micHold.started()
            microphoneUpdate()
            guard micRecording else { return }
        }
        DeviceIdleTimer.shared.used()
        micCapture?.start()
    }

    /// When the microphone last counted as the person's use (DeviceIdlePolicy.Uses.microphone). Main thread.
    func microphoneHoldsAwake(now: Double) -> Double? {
        DeviceMicrophone.lastUse(recording: micRuns, stoppedAt: micStoppedAt, now: now)
    }

    private func stopMicrophone(why: String) {
        micRecording = false
        if micRuns { micRuns = false; micStoppedAt = ProcessInfo.processInfo.systemUptime }
        if MicrophoneCapture.source == .microphone { sound.setMicrophone(nil) }
        micCapture?.stop()
        #if DEBUG
        print("mic: off (\(why))")
        #endif
    }

    /// The session's audio interruptions, for the microphone's pause, the voice engine's failure to start, and what has
    /// it tried again (DeviceMicrophone.Hold). From init.
    func observeMicrophoneInterruptions() {
        sound.onMicrophoneFailed = { [weak self] reason in
            guard let self else { return }
            self.micHold.startFailed()
            #if DEBUG
            print("mic: " + (self.micHold.interrupted ? "still held by a call" : "no microphone to record from") + " (\(reason))")
            #endif
            self.microphoneUpdate()
            self.microphoneLooksLater()
        }
        sound.onMicrophoneStarted = { [weak self] in self?.microphoneRunning() }
        // iOS may never say that an interruption ended (a call, Siri), so the microphone is tried again whenever it may
        // be free: the switch turned on, Sill back in front, a headset come or gone; a new session does it itself
        // (`microphoneSessionStarted`); and every now and then while Sill stays in front (`microphoneLooksLater`).
        let center = NotificationCenter.default
        center.addObserver(forName: MicrophoneSwitch.changed, object: nil, queue: .main) { [weak self] _ in
            if MicrophoneSwitch.shared.on { self?.microphoneLookAgain(why: "the switch turned on") }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.microphoneLookAgain(why: "Sill is in front")
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            // A device come or gone only: Sill's own change of category changes the route too.
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .newDeviceAvailable || reason == .oldDeviceUnavailable else { return }
            self?.microphoneLookAgain(why: "the sound's route changed")
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            self?.microphoneInterrupted(type == .began)
        }
    }

    /// An audio interruption (a call, another app's recording) pauses the microphone until it ends, or until it is tried
    /// again (`microphoneLookAgain`). Main thread.
    func microphoneInterrupted(_ began: Bool) {
        guard began ? !micHold.interrupted : micHold.why != nil else { return }
        if began { micHold.began() } else { micHold.ended() }
        #if DEBUG
        print(began ? "mic: paused (interruption)" : "mic: interruption over")
        #endif
        microphoneUpdate()
        microphoneLooksLater()
    }

    /// While a call holds the microphone, the next look, `Hold.lookEvery` seconds on: a try only where the recording would
    /// follow (Sill in front, the switch on, the Mac's app using it); while it rests (DeviceMicrophone.Starts), the rest's
    /// end; none once nothing holds it. Main thread.
    private func microphoneLooksLater() {
        micLookWork?.cancel()
        micLookWork = nil
        guard micHold.interrupted || micHold.rests else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.micHold.interrupted || self.micHold.rests else { return }
            guard !self.micHold.rests else {
                self.microphoneLookAgain(why: "it has rested")
                return
            }
            var free = self.microphoneInputs
            free.interrupted = false
            if MicrophonePolicy.records(free) { self.microphoneLookAgain(why: "\(Int(DeviceMicrophone.Hold.lookEvery)) s on") }
            // Not wanted now: again later. A try that is under way says itself how it went.
            if self.micHold.interrupted { self.microphoneLooksLater() }
        }
        micLookWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (micHold.rests ? DeviceMicrophone.Starts.rest : DeviceMicrophone.Hold.lookEvery), execute: work)
    }

    /// The microphone tried again after a call whose end iOS never said, or an engine that would not start
    /// (DeviceMicrophone.Hold.lookAgain). Main thread.
    private func microphoneLookAgain(why: String) {
        #if DEBUG
        if mockDiscovery { return }        // the harness's case stays
        #endif
        micStarts = DeviceMicrophone.Starts()
        guard micHold.lookAgain() else { return }
        #if DEBUG
        print("mic: tried again (\(why))")
        #endif
        microphoneUpdate()
    }

    /// The row as the rules word it, for the Settings panel: MicrophonePolicy's, a call it is being tried again after
    /// still said until the engine runs, and that this device stays awake while the Mac hears it
    /// (DeviceMicrophone.footnote). Main thread.
    var microphoneRow: MicrophonePolicy.Row {
        let row = MicrophonePolicy.row(microphoneTold(starting: micRecording && !micRuns), hostVersion: hostVersion,
                                       mac: macName.isEmpty ? "the Mac" : macName,
                                       device: StreamClient.deviceWord, otherWindow: micOtherWindow)
        guard case .shown(let enabled, let words) = row else { return row }
        if enabled, sharesMicrophone, micHold.told(starting: micRecording && !micRuns) == .restless {
            return .shown(enabled: true, footnote: DeviceMicrophone.restless(mac: macName.isEmpty ? "The Mac" : macName))
        }
        return .shown(enabled: enabled, footnote: DeviceMicrophone.footnote(words, heard: MicrophoneLight.shows(self),
                                                                            device: StreamClient.deviceWord))
    }
}

/// The sign over the stream while the Mac hears this device's microphone (docs/microphone-plan.md §8): while this
/// window records and the Mac says `inUse`, a small capsule with the microphone and its word, over both stream screens
/// and Full Screen. Placed by StreamScreen with Share Camera's in the chips' corner (LiveSigns): in one stack with the
/// chips, so none of them can cover it. Never hidden by a setting: it is how the person sees, in Sill itself, that their
/// microphone is live on the Mac (iOS's own dot is gone in Full Screen).
struct MicrophoneLight: View {
    @ObservedObject var client: StreamClient
    /// The symbol alone (a panel open over the picture: LiveSigns.compact).
    var compact = false

    /// The harness's photos (`-SillMicCase inuse`): the mock records nothing, so the sign is shown as if it did.
    #if DEBUG
    static var debugShown = false
    #else
    static let debugShown = false
    #endif

    /// Whether the Mac hears this window's microphone now: it runs, and the Mac says an app uses it.
    static func shows(_ client: StreamClient) -> Bool {
        (client.micRuns || debugShown) && client.micState?.state == MicrophoneState.inUse
    }

    var body: some View {
        if Self.shows(client) {
            HStack(spacing: 5) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(minHeight: 16)
                if !compact {
                    Text(MicrophonePolicy.Copy.light)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.black.opacity(0.55), in: Capsule())
            .statsKeepOff()     // Stats for Nerds never covers it (StatsOverlay)
            .foregroundStyle(Color.orange)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(MicrophonePolicy.Copy.lightSpoken(mac: client.macName.isEmpty ? "Your Mac" : client.macName))
            .allowsHitTesting(false)
        }
    }
}
