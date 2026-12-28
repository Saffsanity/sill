import AudioToolbox
import CoreAudio
import Foundation

/// The Mac's sound devices as the key row's Sound Output and Mute Mac Mic need them (MacKeyPolicy.Sound and Mics decide):
/// which there are, which plays, a microphone's mute and level, through Core Audio's public properties. It asks macOS for
/// no permission: nothing here hears or plays a sound.
///
/// Everything on a queue of its own and waited for at most `within` seconds: Core Audio's service (coreaudiod) has been
/// seen not to answer for minutes, and a call to it returns only when it does. While one is out, no other is started.
final class MacSound: @unchecked Sendable {
    static let within = 3.0
    private let queue = DispatchQueue(label: "me.saffer.sill.mac-sound", qos: .userInitiated)
    private let lock = NSLock()
    private var out = false

    /// `work` on the queue, or nil when macOS did not answer in time or still owes the last answer.
    func ask<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T? {
        guard begin() else { return nil }
        return try? await AnswerWithin.wait(seconds: Self.within, what: "about its sound", { (answer: @escaping (Result<T, Error>) -> Void) in
            self.queue.async {
                let got = work()
                self.lock.lock(); self.out = false; self.lock.unlock()
                answer(.success(got))
            }
        }, late: { _, behind in
            print("Sound: macOS answered a key of a device's key row \(AnswerWithin.words(Self.within + behind.rounded())) after it was asked; the device had been told it didn't.")
        })
    }

    private func begin() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if out { return false }
        out = true
        return true
    }

    // MARK: On the queue

    static func outputs() -> (ports: [MacKeyPolicy.Sound.Port], now: String?) {
        let ports = devices().compactMap { id -> MacKeyPolicy.Sound.Port? in
            guard let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
            let plays = hasStreams(id, kAudioObjectPropertyScopeOutput)
                && number(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeOutput) == 1
            return MacKeyPolicy.Sound.Port(uid: uid, name: string(id, kAudioObjectPropertyName) ?? "", plays: plays,
                                           hidden: number(id, kAudioDevicePropertyIsHidden) == 1)
        }
        return (ports, defaultOutput().flatMap { string($0, kAudioDevicePropertyDeviceUID) })
    }

    /// Makes the device of `uid` the Mac's output, as a choice in the Sound menu does. True once macOS says it is.
    static func play(on uid: String) -> Bool {
        guard var id = devices().first(where: { string($0, kAudioDevicePropertyDeviceUID) == uid }) else { return false }
        var address = property(kAudioHardwarePropertyDefaultOutputDevice)
        guard AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                         UInt32(MemoryLayout<AudioObjectID>.size), &id) == noErr else { return false }
        // The change is made by the service a moment later.
        for _ in 0..<20 {
            if defaultOutput() == id { return true }
            usleep(50_000)
        }
        return false
    }

    static func microphones() -> [MacKeyPolicy.Mics.Mic] {
        devices().compactMap { id in
            guard hasStreams(id, kAudioObjectPropertyScopeInput), number(id, kAudioDevicePropertyIsHidden) != 1,
                  let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
            let input = kAudioObjectPropertyScopeInput
            let mute = settable(id, kAudioDevicePropertyMute, input) ? number(id, kAudioDevicePropertyMute, input).map { $0 != 0 } : nil
            return MacKeyPolicy.Mics.Mic(uid: uid, name: string(id, kAudioObjectPropertyName) ?? "", muted: mute, level: level(id))
        }
    }

    /// The steps done, and whether every one was taken.
    static func take(_ steps: [MacKeyPolicy.Mics.Step]) -> Bool {
        let all = devices()
        func device(_ uid: String) -> AudioObjectID? { all.first { string($0, kAudioDevicePropertyDeviceUID) == uid } }
        return steps.reduce(true) { done, step in
            var status: OSStatus = kAudioHardwareBadDeviceError
            switch step {
            case .mute(let uid, let on):
                guard let id = device(uid) else { break }
                var address = property(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput), value: UInt32 = on ? 1 : 0
                status = AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
            case .level(let uid, let level):
                guard let id = device(uid) else { break }
                var address = property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeInput), value = Float32(level)
                status = AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
            }
            return done && status == noErr
        }
    }

    // MARK: Core Audio's properties

    private static func property(_ selector: AudioObjectPropertySelector,
                                 _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func devices() -> [AudioObjectID] {
        var address = property(kAudioHardwarePropertyDevices), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func defaultOutput() -> AudioObjectID? {
        number(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice).flatMap { $0 == kAudioObjectUnknown ? nil : $0 }
    }

    private static func hasStreams(_ id: AudioObjectID, _ scope: AudioObjectPropertyScope) -> Bool {
        var address = property(kAudioDevicePropertyStreams, scope), size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func settable(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> Bool {
        var address = property(selector, scope), can = DarwinBoolean(false)
        return AudioObjectHasProperty(id, &address) && AudioObjectIsPropertySettable(id, &address, &can) == noErr && can.boolValue
    }

    private static func number(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var address = property(selector, scope), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectHasProperty(id, &address), AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func level(_ id: AudioObjectID) -> Double? {
        let selector = kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input = kAudioObjectPropertyScopeInput
        guard settable(id, selector, input) else { return nil }
        var address = property(selector, input), value: Float32 = 0, size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, value.isFinite else { return nil }
        return Double(value)
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = property(selector), value: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
