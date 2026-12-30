// PlayerStart (Sources/SillAudio/PlayerStart.swift) with a real AVAudioEngine that renders into memory (manual rendering:
// no output device is opened and nothing is heard). The change of the hardware that stops an engine is stood in for by
// `stop()`, which is what the engine does then (AVAudioEngine.h), and an output that stalls by a player that cannot start. usage: check AudioOutput.swift SillMicrophoneFeed.swift
import AVFAudio

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if ok { passes += 1; print("ok   \(what)") } else { failures += 1; print("FAIL \(what) (line \(line))") }
}
// What a person would see as Sill closing by itself: said as a failure, not left as a crash report.
NSSetUncaughtExceptionHandler { e in
    print("FAIL the app would have ended: \(e.name.rawValue), \(e.reason ?? "")")
    fflush(stdout)
    _exit(1)
}

let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!

final class Rig {
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    init() throws {
        engine.attach(player)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try engine.start()
    }
    /// The loudest sample of 4,096 rendered with a constant sound scheduled.
    func heard() -> Float {
        let sound = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        sound.frameLength = 4096
        for c in 0..<2 { for i in 0..<4096 { sound.floatChannelData![c][i] = 0.5 } }
        player.scheduleBuffer(sound, completionHandler: nil)
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096)!
        // The player takes what is scheduled on a thread of its own: asked for up to 120 times.
        for _ in 0..<120 {
            guard (try? engine.renderOffline(4096, to: out)) == .success else { return 0 }
            let loudest = (0..<Int(out.frameLength)).map { abs(out.floatChannelData![0][$0]) }.max() ?? 0
            if loudest > 0.4 { return loudest }
            usleep(1_000)
        }
        return 0
    }
}

var ways: [(String, (AVAudioPlayerNode, AVAudioEngine) -> String?)] = [
    ("as the apps call it", { PlayerStart.play($0, on: $1) }),
    ("before iOS 27", { PlayerStart.looked($0, on: $1) }),
]
if #available(macOS 27, *) { ways.append(("from iOS 27", { PlayerStart.asked($0, on: $1) })) }

for (way, play) in ways {
    let whole = try Rig()
    check(play(whole.player, whole.engine) == nil && whole.player.isPlaying && whole.heard() > 0.4, "\(way): an engine that runs plays")

    let stopped = try Rig()
    stopped.engine.stop()       // headphones came or went between the engine's start and the player's
    check(play(stopped.player, stopped.engine) == "the engine stopped as it started", "\(way): an engine that stopped as it started is said")
    try stopped.engine.start()
    check(play(stopped.player, stopped.engine) == nil && stopped.heard() > 0.4, "\(way): and started again, it plays")
}
if #available(macOS 27, *) {
    // An engine that runs and a player that cannot start on it: `play()` raises, as it does when the output stalls under it
    // ("player did not see an IO cycle."), which nothing here can bring about. This player is connected to nothing.
    let rig = try Rig()
    let loose = AVAudioPlayerNode()
    rig.engine.attach(loose)
    check(PlayerStart.play(loose, on: rig.engine)?.hasPrefix("the player, error -") == true, "where play() would end the app, the apps' call says so and ends nothing")
}

// The places that start a player.
let sources = CommandLine.arguments.dropFirst().map { path in
    (path.split(separator: "/").last.map(String.init) ?? path,
     (try? String(contentsOfFile: path, encoding: .utf8))?.split(separator: "\n", omittingEmptySubsequences: false)
        .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n") ?? "")
}
check(sources.count == 2, "both files that have a player are read")
for (name, text) in sources {
    check(text.contains("AVAudioPlayerNode()") && !text.contains("player.play()"), "\(name) never calls play() itself")
}
if let out = sources.first?.1, let feed = sources.last?.1 {
    check(out.components(separatedBy: "if let failed = PlayerStart.play(player, on: engine) {").count == 4, "the device's three starts go through it")
    check(feed.components(separatedBy: "if let failed = PlayerStart.play(player, on: engine) {").count == 3, "and the Mac's two")
}

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
