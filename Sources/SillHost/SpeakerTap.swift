import CoreAudio
import Foundation

/// Run 9 of PR #400 (known defect 2): this Mac's speakers, silenced while dark with Silence this Mac's speakers too on
/// (DarkenPolicy.Speakers decides; PrivacyScreen follows it). Sill.app's seam is SpeakerTap; every other host's is
/// DrySpeakers, which says what it would do. On the main actor, as PrivacyScreen calls it.
protocol SpeakerSeam: AnyObject {
    /// Silence the speakers (true) or let them play again (false); each said once in Sill.log, and why it could not
    /// only with `saysWhy`. Whether they are silent now.
    func silence(_ on: Bool, saysWhy: Bool) -> Bool
}

/// Every host but Sill.app itself: the lines alone.
final class DrySpeakers: SpeakerSeam {
    func silence(_ on: Bool, saysWhy: Bool) -> Bool {
        print(on ? DarkenPolicy.Speakers.drySilence : DarkenPolicy.Speakers.dryPlay)
        return on
    }
}

/// Sill.app's: a process tap of every app's sound, private and muted while it is read (`mutedWhenTapped`), in a private
/// aggregate device clocked by the default output device, whose IOProc reads each buffer and drops it. Nothing is kept,
/// recorded or sent: the device's sound is still ScreenCaptureKit's, as before. The output device's own volume and mute
/// are never touched: when the IOProc stops, Sill quits or crashes, the tap goes with it and the speakers play again.
/// NEVER run by an agent (AGENT-RULES rule 6); Noah's probe, Scripts/privacy-probe/speakers.sh, answers what only a
/// real Mac can (the speakers silent, and whether ScreenCaptureKit still hears the apps a tap mutes).
@available(macOS 14.2, *)
final class SpeakerTap: SpeakerSeam {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "me.saffer.sill.speakers", qos: .userInitiated)

    func silence(_ on: Bool, saysWhy: Bool) -> Bool {
        guard on else { stop(say: true); return false }
        guard let (step, status) = start() else { return true }
        if saysWhy { print(DarkenPolicy.Speakers.couldNotSilence(step, status)) }
        stop(say: false)
        return false
    }

    /// Nil once the speakers are silent, else the step that failed and Core Audio's error; `silence` undoes the rest.
    private func start() -> (String, OSStatus)? {
        guard tap == kAudioObjectUnknown else { return nil }
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "Sill: this Mac’s speakers while its screen is dark"
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        var status = AudioHardwareCreateProcessTap(description, &tap)
        guard status == noErr else { return ("the tap", status) }
        var aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Sill speakers",
            kAudioAggregateDeviceUIDKey: "me.saffer.sill.speakers.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        if let output = Self.defaultOutputUID() {
            aggregate[kAudioAggregateDeviceMainSubDeviceKey] = output
            aggregate[kAudioAggregateDeviceSubDeviceListKey] = [[kAudioSubDeviceUIDKey: output]]
        }
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device)
        guard status == noErr else { return ("its device", status) }
        // Read and dropped: the tap mutes only while it is read.
        status = AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { _, _, _, _, _ in }
        guard status == noErr, let proc else { return ("its reader", status) }
        status = AudioDeviceStart(device, proc)
        guard status == noErr else { return ("its start", status) }
        print(DarkenPolicy.Speakers.silencing)
        return nil
    }

    private func stop(say: Bool) {
        let was = tap != kAudioObjectUnknown
        if let proc {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
            self.proc = nil
        }
        if device != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(device)
            device = AudioObjectID(kAudioObjectUnknown)
        }
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = AudioObjectID(kAudioObjectUnknown)
        }
        if say, was { print(DarkenPolicy.Speakers.playing) }
    }

    private static func defaultOutputUID() -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        address.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &uid) == noErr else { return nil }
        return uid?.takeRetainedValue() as String?
    }
}

/// System Audio Recording for Sill (TCC's kTCCServiceAudioCapture). macOS has no public call to read or ask for it, so
/// this reads TCC.framework's preflight and request where they are found (as Sill reads the window server's private
/// pointer calls), and says `unknown` where they are not; before macOS 14.2 it is `unavailable`. A read never prompts.
package enum AudioCaptureAccess {
    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int
    private typealias Request = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void
    private static let service = "kTCCServiceAudioCapture" as CFString
    private static let tcc: (preflight: Preflight?, request: Request?) = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW) else { return (nil, nil) }
        return (dlsym(handle, "TCCAccessPreflight").map { unsafeBitCast($0, to: Preflight.self) },
                dlsym(handle, "TCCAccessRequest").map { unsafeBitCast($0, to: Request.self) })
    }()

    package static func read() -> DarkenPolicy.Speakers.Access {
        guard #available(macOS 14.2, *) else { return .unavailable }
        guard let preflight = tcc.preflight else { return .unknown }
        switch preflight(service, nil) {
        case 0: return .allowed
        case 1: return .denied
        default: return .notAsked
        }
    }

    /// macOS's own alert, once; false where TCC's request is not found (the caller opens System Settings instead).
    package static func request(_ answered: @escaping @Sendable (Bool) -> Void) -> Bool {
        guard #available(macOS 14.2, *), let request = tcc.request else { return false }
        request(service, nil) { granted in answered(granted) }
        return true
    }
}
