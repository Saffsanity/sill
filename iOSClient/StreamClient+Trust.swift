import AVFoundation
import Foundation
import Network
import StreamProtocol

// Which Mac this session is with, by this device's own record, and everything that follows from it (MacTrust, the one
// rule; docs/COMPATIBILITY.md, "What a device does for a Mac it has not verified"). The key is the one the session's own
// connection showed in its handshake (`sessionKey`: set when a home connection is ready, when a remote dial's winner takes
// over and at a move's hand-over); the record, the saved Macs. Either changing runs `macTrustChanged`, which tells
// SessionLink (what may go out, and what `handle` hears) and has the last kind 16 read again (`MacTrust.heard`), so a
// pairing made over the stream turns everything on, and Forget turns it off, at once.
//
// Everything here is main thread.
extension StreamClient {
    /// The saved Mac this session is with (MacTrust.proven), nil for any other whatever it says of itself.
    var provenMacID: String? {
        #if DEBUG
        // `-SillTrustPlainDoor 1`: a session at a plain door (no TLS, so no key: a test host on this Mac, SillHost without
        // --pairing) counts as one with a paired Mac, for the gates that check what a paired session does.
        if session?.home == .plain, UserDefaults.standard.bool(forKey: "SillTrustPlainDoor") { return "PLAINDOORTEST000" }
        #endif
        return MacTrust.proven(connectionKey: sessionKey, paired: savedMacs.map {
            MacTrust.Paired(macID: $0.macID, key: $0.fingerprintData, revoked: $0.revoked == true)
        })
    }

    /// This session's Mac is one this device has not proven to be its own. False without a connection (none, or the
    /// harness's mock Mac, whose words the mock sets).
    var macUnproven: Bool { connection != nil && provenMacID == nil }

    /// The key a ready connection's Mac showed (RemoteTLS.peerFingerprint), dialed with `trust`: a pinned one is ready only
    /// with the key it pins, so that key stands in where the system gives the certificate back late.
    static func keyShown(on c: NWConnection, trust: DiscoveryPolicy.HomeTrust?) -> Data? {
        if let shown = RemoteTLS.peerFingerprint(c) { return shown }
        if let trust, case .key(let pinned) = DiscoveryPolicy.pin(trust) { return pinned }
        return nil
    }

    /// The key the session's connection showed, or the saved Macs, changed (`always`: a new connection, told again even
    /// when the Mac is the same). A Mac proven now has its last settings read again as they came; one no longer proven, as
    /// an unpaired one's.
    func macTrustChanged(always: Bool = false) {
        let now = provenMacID
        guard always || now != macTrustSaid else { return }
        let was = macTrustSaid
        macTrustSaid = now
        if let c = connection {
            sessionLink.prove(c, now != nil)
            // A connection that has just become the session's: what its own handshake agreed on.
            if always {
                keyExchange = TLSGroupObserver.keyExchange(of: c, dialed: true)
                quantumStanding = .none     // proved on each connection anew (StreamClient+QuantumIdentity)
            }
        }
        guard connection != nil else { return }
        #if DEBUG
        if now != was || always { print("trust: this session's Mac is \(now.map { "\($0), by its key" } ?? "not one this device paired with")") }
        #endif
        if let raw = settingsAsSent {
            var again = raw
            again.answering = nil
            receiveSettings(again)
        } else {
            cameraStateChanged(MacTrust.firstCamera(proven: now != nil))
            microphoneStateChanged(MacTrust.firstMicrophone(proven: now != nil))
        }
        updateClipboardSubscription()
        updateFilesContext()
        if !listedMacName.isEmpty { retitleSession() }
    }

    /// A new session's Mac is known by the key its connection showed in its handshake: from here on what it says is judged
    /// by it, and a camera or microphone shared with another Mac goes off (SharedWith).
    func sessionKeyKnown(_ key: Data?) {
        sessionKey = key
        SharedSwitches.sessionStarted(self, key: key)
        macTrustChanged(always: true)
    }

    /// The session is over, or another begins: nothing of its Mac is known.
    func sessionKeyForgotten() {
        sessionKey = nil
        keyExchange = nil
        quantumStanding = .none
        settingsAsSent = nil
        macTrustSaid = nil
        SharedSwitches.sessionEnded(self)
    }
}

/// Share Camera's and Share Microphone's Macs (SharedWith), and which Macs Sill's windows are with now, by key. The
/// switches are the app's (one camera, one microphone); each window asks whether they are on for its own Mac. Main thread.
enum SharedSwitches {
    static var camera = SharedWith()
    static var microphone = SharedWith()
    private struct Live { weak var client: StreamClient?; let key: Data }
    private static var live: [Live] = []

    /// `client`'s session is with the Mac of `key` from now on: a switch on for another Mac, one no other window is with,
    /// goes off.
    static func sessionStarted(_ client: StreamClient, key: Data?) {
        sessionEnded(client)
        let others = live.map(\.key)
        if let key { live.append(Live(client: client, key: key)) }
        if camera.sessionStarted(with: key, live: others) {
            #if DEBUG
            print("camera: Share Camera off: this is another Mac than the one it was turned on for")
            #endif
            client.shareCamera(false)
        }
        if microphone.sessionStarted(with: key, live: others) {
            #if DEBUG
            print("mic: Share Microphone off: this is another Mac than the one it was turned on for")
            #endif
            client.shareMicrophone(false)
        }
    }

    static func sessionEnded(_ client: StreamClient) { live.removeAll { $0.client == nil || $0.client === client } }

    /// Sill's other windows with a session now.
    static func others(than client: StreamClient) -> [StreamClient] { live.compactMap(\.client).filter { $0 !== client } }
}

extension StreamClient {
    // MARK: The camera and the microphone, for the Mac they were turned on for

    /// Share Camera is on, and on for this session's Mac.
    var sharesCamera: Bool {
        guard Self.shareCameraOn else { return false }
        #if DEBUG
        // A launch argument's (`-Sill.shareCamera 1`, the harness and the gates), or the harness's mock Mac (no
        // connection): for whichever Mac.
        if connection == nil || UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)[Self.shareCameraKey] != nil { return true }
        #endif
        return SharedSwitches.camera.isFor(sessionKey)
    }

    /// The switch, moved in this window: on for this session's Mac alone, so off for any other window's.
    func shareCamera(_ on: Bool) {
        SharedSwitches.camera.turned(on: on, with: sessionKey)
        UserDefaults.standard.set(on, forKey: Self.shareCameraKey)
        cameraSwitchChanged()
        objectWillChange.send()
        for other in SharedSwitches.others(than: self) {
            other.updateCamera(why: "the switch, in another window")
            other.objectWillChange.send()
        }
    }

    /// Share Microphone is on, and on for this session's Mac.
    var sharesMicrophone: Bool {
        guard MicrophoneSwitch.shared.on else { return false }
        #if DEBUG
        // On at launch (`-SillMicOn 1`), or the harness's mock (no connection): for whichever Mac.
        if connection == nil || UserDefaults.standard.bool(forKey: "SillMicOn") { return true }
        #endif
        return SharedSwitches.microphone.isFor(sessionKey)
    }

    func shareMicrophone(_ on: Bool) {
        // On for another window's Mac: off there first (its offer ends), then on here, claiming this Mac's.
        if on, MicrophoneSwitch.shared.on, !sharesMicrophone { MicrophoneSwitch.shared.set(false) }
        SharedSwitches.microphone.turned(on: on, with: sessionKey)
        MicrophoneSwitch.shared.set(on)
    }
}

/// Mic, Sound, Camera and Flip in the key row (PhoneKeyRow.Toggle; Noah, 2026-12-23): which this Mac takes from this device now, which are
/// on, and what a tap does: the switch, as Settings' own row turns it, and on from off where iOS refuses the microphone or the
/// camera, Settings at that row, where Open Settings is. And Flip beside Camera, live while this device shares its camera: Settings'
/// Camera: Front | Back, the other one; grey and without a tap while it does not. Sound (SoundKey; Noah, 2026-12-27): this device's
/// Mute, and in its menu Send Audio for every device; its switch in Settings, Sound Key, is the row's to read. Made afresh by the screen that draws the row; empty, there are none.
@MainActor struct ShareKeys {
    private(set) var shown: [PhoneKeyRow.Toggle] = []
    private(set) var on: Set<PhoneKeyRow.Toggle> = []
    /// Sound's state; nil for a Mac without sound, and in the mockups' rows.
    private(set) var sound: SoundKey.State?
    private var client: StreamClient?
    private var openSettingsAt: (SettingsMenus.Row) -> Void = { _ in }

    nonisolated init() {}

    init(_ client: StreamClient, openSettingsAt: @escaping (SettingsMenus.Row) -> Void) {
        self.client = client
        self.openSettingsAt = openSettingsAt
        let camera = CameraPolicy.row(hostCamera: client.hostCamera, hostVersion: client.hostVersion, locked: client.macLocked)
        sound = SoundKey.state(sendAudio: client.sendsSound, muted: client.soundMuted, note: client.settings.host?.audioNote)
        shown = PhoneKeyRow.toggles(microphone: MicrophonePolicy.offersKey(client.microphoneInputs), sound: sound != nil,
                                    camera: CameraPolicy.offersKey(row: camera, state: client.cameraState?.state))
        if client.sharesMicrophone || MicrophoneSwitch.shared.asking { on.insert(.microphone) }
        if client.sharesCamera { on.insert(.camera) }
        if sound == .on { on.insert(.sound) }
    }

    /// This device's name as the menu, VoiceOver and Settings say it.
    static var device: String { DuoLayout.phoneArrangement ? "iPhone" : "iPad" }
    private var mac: String { client.map { $0.macName.isEmpty ? String(localized: "the Mac") : $0.macName } ?? String(localized: "the Mac") }

    /// The two switches of Sound's menu, as Settings turns them: this device's Mute, and Send Audio for every device.
    var muted: Bool { client?.soundMuted ?? false }
    var sendsSound: Bool { client?.sendsSound ?? false }
    func mute(_ on: Bool) { client?.setSoundMuted(on) }
    func sendSound(_ on: Bool) {
        client?.changeSettings(HostSettingsChange(sendAudio: on))
        #if DEBUG
        print("sound key: Send Audio \(on ? "on" : "off") for every device")
        #endif
    }

    /// Whether a tap on it does something now (PhoneKeyRow.live): not Flip while Share Camera is off.
    func live(_ toggle: PhoneKeyRow.Toggle) -> Bool { PhoneKeyRow.live(toggle, sharing: on.contains(.camera)) }

    static func symbol(_ toggle: PhoneKeyRow.Toggle, on: Bool) -> String {
        switch toggle {
        case .microphone: return on ? "mic.fill" : "mic.slash"
        case .sound: return SoundKey.symbol(on ? .on : .off)     // drawn by its state (KeyRow.soundCap)
        case .camera: return on ? "video.fill" : "video.slash"
        case .flip: return "arrow.triangle.2.circlepath.camera"
        }
    }

    /// VoiceOver's name for the cap: the switch's own, as in Settings; Flip's, the camera a tap changes to.
    func label(_ toggle: PhoneKeyRow.Toggle) -> String {
        switch toggle {
        case .microphone: return MicrophonePolicy.Copy.rowTitle
        case .sound: return SoundKey.Copy.label(mac: mac)
        case .camera: return CameraPolicy.Copy.row
        case .flip: return CameraPolicy.Copy.flip(position: StreamClient.cameraPosition)
        }
    }

    /// And its state; none for Flip, a button.
    func value(_ toggle: PhoneKeyRow.Toggle) -> String {
        guard let client else { return "" }
        let lit = on.contains(toggle)
        switch toggle {
        case .microphone: return MicrophonePolicy.Copy.keySpoken(on: lit, heard: client.microphoneHeard, mac: mac)
        case .sound: return sound.map { SoundKey.Copy.spoken($0, note: client.settings.host?.audioNote, device: Self.device) } ?? ""
        case .camera: return CameraPolicy.Copy.keySpoken(on: lit, capturing: client.cameraLook.capturing, app: client.cameraState?.app, mac: mac)
        case .flip: return ""
        }
    }

    func tap(_ toggle: PhoneKeyRow.Toggle) {
        guard let client, live(toggle) else { return }
        client.noteAction()
        let turnOn = !on.contains(toggle)
        switch toggle {
        case .microphone:
            client.shareMicrophone(turnOn)
            if turnOn, MicrophoneSwitch.shared.permission == .denied { openSettingsAt(.microphone) }
        case .sound:
            tapSound()
            return
        case .camera:
            client.shareCamera(turnOn)
            if turnOn, [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video)) { openSettingsAt(.camera) }
        case .flip:
            client.flipCamera()
            #if DEBUG
            print("share: the \(StreamClient.cameraPosition) camera from the key row")
            #endif
            return
        }
        #if DEBUG
        print("share: \(toggle) \(turnOn ? "on" : "off") from the key row")
        #endif
    }

    /// A tap on Sound (SoundKey.tap).
    private func tapSound() {
        guard let sound else { return }
        switch SoundKey.tap(sound) {
        case .mute: mute(true)
        case .unmute: mute(false)
        case .turnOn:
            sendSound(true)
            mute(false)
        case .openSettings: openSettingsAt(.sendAudio)
        }
    }
}
