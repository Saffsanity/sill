import CoreAudio
import Foundation

/// Sill Microphone as this Mac has it (docs/microphone-plan.md §3.2, §5.3), read-only: the plug-in's bundle in
/// /Library/Audio/Plug-Ins/HAL and its version against the copy inside this Sill.app, its two devices found by
/// UID (the hidden feed is found only that way), whether any app records from the microphone
/// (`kAudioDevicePropertyDeviceIsRunningSomewhere`), and listeners that say when any of it changes. It installs,
/// loads and plays nothing; SillMicrophoneFeed plays into the feed, Sill.app's Settings installs (MicrophoneSetup).
package enum SillMicrophoneDevice {
    package struct Reading: Equatable, Sendable {
        package var state: MicrophoneSetup.State
        package var feed: AudioObjectID?
        package var microphone: AudioObjectID?
        /// An app (Sill aside: it never reads the microphone) records from Sill Microphone now.
        package var appUses: Bool
    }

    /// Everything at once. `app`: the running Sill.app (nil for a host without one: the CLI, the bare binary).
    package static func read(app: URL?) -> Reading {
        let installed = version(URL(fileURLWithPath: MicrophoneSetup.installedPath))
        let bundled = app.flatMap { version($0.appendingPathComponent(MicrophoneSetup.bundledSubpath)) }
        let feed = device(uid: MicrophoneSetup.feedUID)
        let microphone = device(uid: MicrophoneSetup.microphoneUID)
        let state = MicrophoneSetup.state(installed: installed, bundled: bundled, feedFound: feed != nil)
        return Reading(state: state, feed: feed, microphone: microphone, appUses: microphone.map(runningSomewhere) ?? false)
    }

    /// What the two bundles alone say, with nothing asked of the Mac's sound service, whose answer has no time limit: before
    /// the first `read`, on the main thread. Installed reads as not started until that says the feed is there.
    package static func stateByFiles(app: URL?) -> MicrophoneSetup.State {
        MicrophoneSetup.state(installed: version(URL(fileURLWithPath: MicrophoneSetup.installedPath)),
                              bundled: app.flatMap { version($0.appendingPathComponent(MicrophoneSetup.bundledSubpath)) }, feedFound: false)
    }

    /// A plug-in bundle's CFBundleVersion as a build number; nil when it is not there or says none.
    package static func version(_ bundle: URL) -> Int? {
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return MicrophoneSetup.buildNumber(dict["CFBundleVersion"])
    }

    /// The device with `uid`, hidden or not; nil when the audio server has none.
    package static func device(uid: String) -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var cf: CFString = uid as CFString
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = withUnsafeMutablePointer(to: &cf) { q in
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                       UInt32(MemoryLayout<CFString>.size), q, &size, &id)
        }
        return status == noErr && id != kAudioObjectUnknown ? id : nil
    }

    /// Whether any process runs IO on `device`.
    package static func runningSomewhere(_ device: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr && running != 0
    }

    /// The feed's IO buffer, in frames.
    package static func bufferFrames(_ device: AudioObjectID) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyBufferFrameSize,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var frames: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &frames) == noErr ? frames : nil
    }

    /// Calls `changed` on `queue` whenever the system's device list changes (Sill Microphone installed, loaded or
    /// removed) and while the microphone exists, whenever whether an app records from it changes. Kept until
    /// `stop`. The listeners themselves are CoreAudio's; nothing polls.
    package final class Watcher: @unchecked Sendable {
        private let queue: DispatchQueue
        private let changed: () -> Void
        private var listening: AudioObjectID?
        private var block: AudioObjectPropertyListenerBlock?
        private var deviceBlock: AudioObjectPropertyListenerBlock?
        private static let devices = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        private static let running = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                                                                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

        /// `queue`: where `changed` runs, and every call of this watcher is made.
        package init(queue: DispatchQueue, changed: @escaping () -> Void) {
            self.queue = queue
            self.changed = changed
        }

        package func start() {
            guard block == nil else { return }
            let b: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.devicesChanged() }
            block = b
            var a = Self.devices
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, queue, b)
            follow(SillMicrophoneDevice.device(uid: MicrophoneSetup.microphoneUID))
        }

        package func stop() {
            var a = Self.devices
            if let b = block { AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, queue, b) }
            block = nil
            follow(nil)
        }

        private func devicesChanged() {
            follow(SillMicrophoneDevice.device(uid: MicrophoneSetup.microphoneUID))
            changed()
        }

        /// Listens to the microphone device's apps (and to nothing once it is gone).
        private func follow(_ device: AudioObjectID?) {
            guard device != listening else { return }
            var r = Self.running
            if let old = listening, let b = deviceBlock { AudioObjectRemovePropertyListenerBlock(old, &r, queue, b) }
            listening = nil
            deviceBlock = nil
            guard let device else { return }
            let b: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.changed() }
            if AudioObjectAddPropertyListenerBlock(device, &r, queue, b) == noErr {
                listening = device
                deviceBlock = b
            }
        }
    }
}
