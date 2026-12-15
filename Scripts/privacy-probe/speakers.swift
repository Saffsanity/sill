// TEST ONLY, NOAH ONLY (Scripts/privacy-probe/speakers.sh runs it): run 9's question about Silence this Mac's speakers
// too (PR #459, known defect 2 of PR #400). A sound plays (afplay, a system sound, in a loop) while ScreenCaptureKit
// captures this Mac's sound as Send Audio does, 4 s without a tap, then 4 s with a muted tap of every app's sound made as
// Sill's SpeakerTap makes it, then 4 s without. It prints the capture's loudness in each spell and System Audio
// Recording as TCC says it; the person says whether the speakers went quiet in the middle spell.
import AVFoundation
import CoreAudio
import Foundation
import ScreenCaptureKit

final class Loudness: NSObject, SCStreamOutput, @unchecked Sendable {
    private let lock = NSLock()
    private var sum = 0.0, count = 0
    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let block = CMSampleBufferGetDataBuffer(buffer) else { return }
        var length = 0
        var pointer: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer) == noErr,
              let pointer else { return }
        let floats = UnsafeBufferPointer(start: UnsafeRawPointer(pointer).assumingMemoryBound(to: Float.self), count: length / 4)
        var s = 0.0
        for f in floats { s += Double(f * f) }
        lock.lock(); sum += s; count += floats.count; lock.unlock()
    }
    func take() -> Double {
        lock.lock(); defer { sum = 0; count = 0; lock.unlock() }
        return count == 0 ? -1 : (sum / Double(count)).squareRoot()
    }
}

func tcc() -> String {
    guard let h = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW),
          let p = dlsym(h, "TCCAccessPreflight") else { return "not readable (TCCAccessPreflight not found)" }
    typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int
    return "TCCAccessPreflight says \(unsafeBitCast(p, to: Preflight.self)("kTCCServiceAudioCapture" as CFString, nil)) (0 allowed, 1 denied, else not asked)"
}

@available(macOS 14.2, *)
func makeTap() -> (AudioObjectID, AudioObjectID, AudioDeviceIOProcID?)? {
    let d = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
    d.name = "Sill probe"; d.isPrivate = true; d.muteBehavior = .mutedWhenTapped
    var tap = AudioObjectID(kAudioObjectUnknown), dev = AudioObjectID(kAudioObjectUnknown)
    var st = AudioHardwareCreateProcessTap(d, &tap)
    guard st == noErr else { print("tap: error \(st)"); return nil }
    let agg: [String: Any] = [kAudioAggregateDeviceNameKey: "Sill probe", kAudioAggregateDeviceUIDKey: "me.saffer.sill.probe.\(UUID().uuidString)",
                              kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false,
                              kAudioAggregateDeviceTapAutoStartKey: true,
                              kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]]]
    st = AudioHardwareCreateAggregateDevice(agg as CFDictionary, &dev)
    guard st == noErr else { print("aggregate: error \(st)"); AudioHardwareDestroyProcessTap(tap); return nil }
    var proc: AudioDeviceIOProcID?
    st = AudioDeviceCreateIOProcIDWithBlock(&proc, dev, DispatchQueue(label: "probe")) { _, _, _, _, _ in }
    if st == noErr, let proc { st = AudioDeviceStart(dev, proc) }
    print("tap made, its reader started: \(st == noErr ? "yes" : "error \(st)")")
    return (tap, dev, proc)
}

guard #available(macOS 14.2, *) else { print("macOS 14.2 or later is needed (no process taps before it)."); exit(0) }
print("System Audio Recording for this Terminal: \(tcc())")
let player = Process()
player.executableURL = URL(fileURLWithPath: "/bin/zsh")
player.arguments = ["-c", "while true; do afplay /System/Library/Sounds/Submarine.aiff; done"]
try player.run()
let loud = Loudness()
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
guard let display = content.displays.first else { print("no display"); player.terminate(); exit(1) }
let config = SCStreamConfiguration()
config.capturesAudio = true; config.excludesCurrentProcessAudio = true; config.width = 64; config.height = 64
let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: config, delegate: nil)
try stream.addStreamOutput(loud, type: .audio, sampleHandlerQueue: DispatchQueue(label: "audio"))
try await stream.startCapture()
func spell(_ name: String) async {
    _ = loud.take()
    try? await Task.sleep(for: .seconds(4))
    print(String(format: "%@: the capture's loudness (RMS) %.4f", name, loud.take()))
}
await spell("1. no tap (the sound should play)")
let made = makeTap()
await spell("2. the muted tap (the speakers should be quiet; does the capture still hear it?)")
if let (tap, dev, proc) = made {
    if let proc { AudioDeviceStop(dev, proc); AudioDeviceDestroyIOProcID(dev, proc) }
    AudioHardwareDestroyAggregateDevice(dev); AudioHardwareDestroyProcessTap(tap)
    print("tap gone")
}
await spell("3. no tap again (the sound should play again)")
try? await stream.stopCapture()
player.terminate()
print("Did the speakers go quiet in spell 2 only? Answer in the report: yes or no.")
