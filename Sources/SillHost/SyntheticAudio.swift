import Foundation
import SillAudio

/// A synthetic host's sound (`--synthetic`, docs/audio-plan.md §4.2): the test tone (TestTone), paced
/// as a capture would deliver it, so the whole path from the source to the device runs without
/// ScreenCaptureKit, a permission, or anything a person hears on the Mac. Foundation only.
///
/// A 10 ms timer on the pipeline's queue makes 480-frame chunks of 48 kHz stereo. A chunk's host time
/// is the first chunk's plus the frames made before it ÷ 48 kHz, never the timer's firing time, and a
/// chunk goes out once the clock has passed its last frame (as a capture delivers a buffer): a late
/// timer makes two chunks at once, never a gap. The samples follow the frame index (TestTone), and the
/// wall clock's second for each frame is taken from one mapping made as the tone starts, so every
/// click is at a whole second of the stamps the pipeline puts on it.
///
/// TEST ONLY, read once, honoured wherever this source runs (a synthetic host, the harness), which
/// no device finds: `SILL_TEST_AUDIO_CHUNK=1024` makes 1024-frame chunks every 21.3 ms (the 512-frame
/// packets, headless); `SILL_TEST_AUDIO_PAUSE=S@T[,S@T…]` makes nothing for S seconds from T seconds
/// after the tone starts, then goes on from where the clock is (a gap: a new segment);
/// `SILL_TEST_AUDIO_SILENT=S@T[,S@T…]` keeps the chunks coming with every sample zero for S seconds from T seconds on, as
/// an app that plays nothing does (AudioQuiet);
/// `SILL_TEST_AUDIO_END=S[,S…]` ends the n-th start of a tone in this process by itself S seconds after
/// it starts, as the system stops a capture (0: that start fails, as "Start stream fail" does), and the
/// starts after the list run on: the pipeline's own retry, headless (issue #365);
/// `SILL_TEST_AUDIO_ANSWER=A[,A…]` says how macOS would answer the n-th start of a tone in this process: `never`, a number of
/// seconds after which it does (past `AudioStart.answer`: too late), or `ok`, at once, as the starts after the list (#706).
/// Each prints one line as the tone starts; a value that does not parse is ignored with one line.
final class SyntheticAudio: AudioSource, @unchecked Sendable {   // its state is confined to `queue`
    var onPCM: ((PCMChunk) -> Void)?
    var onStopped: ((String) -> Void)?
    var onAnsweredLate: ((TimeInterval) -> Void)?

    static let sampleRate = 48_000.0

    private let queue: DispatchQueue
    private let pitch: Double
    private let chunkFrames: Int
    private let pauses: [(at: Double, seconds: Double)]
    private let silences: [(at: Double, seconds: Double)]
    /// SILL_TEST_AUDIO_END's seconds, one for each start of a tone in this process, in order.
    private let ends: [Double]
    /// SILL_TEST_AUDIO_ANSWER's answers, one for each start of a tone in this process, in order: seconds, 0 for at once,
    /// infinity for never.
    private let answers: [Double]
    private let testLines: [String]
    /// The starts of a tone in this process so far, for SILL_TEST_AUDIO_END and SILL_TEST_AUDIO_ANSWER.
    private static let startsLock = NSLock()
    private static var starts = 0
    // On `queue`.
    private var timer: DispatchSourceTimer?
    private var tone: TestTone?
    private var hostAtFrame0 = 0.0
    private var startHost = 0.0
    private var nextFrame = 0
    private var pausing = false
    private var endAfter: Double?

    /// SILL_TEST_AUDIO_END's refusal of a start.
    private struct Refused: AudioSourceFailure {
        let description = "the test tone was refused at its start (TEST ONLY: SILL_TEST_AUDIO_END)"
    }

    /// `queue`: the pipeline's, where the chunks are delivered. `pitch`: 440 Hz, or another for a
    /// second source in the harness.
    init(queue: DispatchQueue, pitch: Double = TestTone.pitch, environment env: [String: String] = ProcessInfo.processInfo.environment) {
        self.queue = queue
        self.pitch = pitch
        var lines: [String] = []
        var chunk = 480
        if let raw = env["SILL_TEST_AUDIO_CHUNK"], !raw.isEmpty {
            if raw == "1024" {
                chunk = 1024
                lines.append("Test audio: 1024-frame chunks every 21.3 ms (SILL_TEST_AUDIO_CHUNK).")
            } else {
                lines.append("SILL_TEST_AUDIO_CHUNK=\(raw) ignored: 1024 is the one other chunk.")
            }
        }
        chunkFrames = chunk
        func spells(_ key: String, _ does: String) -> [(at: Double, seconds: Double)] {
            guard let raw = env[key], !raw.isEmpty else { return [] }
            let parsed = raw.split(separator: ",").map { part -> (at: Double, seconds: Double)? in
                let p = part.split(separator: "@")
                guard p.count == 2, let s = Double(p[0]), let t = Double(p[1]), s > 0, s.isFinite, t >= 0, t.isFinite else { return nil }
                return (at: t, seconds: s)
            }
            if parsed.contains(where: { $0 == nil }) {
                lines.append("\(key)=\(raw) ignored: S@T[,S@T…], seconds.")
                return []
            }
            let spells = parsed.compactMap { $0 }.sorted { $0.at < $1.at }
            lines.append("Test audio: the tone \(does) " + spells.map { "\(Self.seconds($0.seconds)) s at \(Self.seconds($0.at)) s" }.joined(separator: ", ")
                         + " (\(key)).")
            return spells
        }
        pauses = spells("SILL_TEST_AUDIO_PAUSE", "pauses")
        silences = spells("SILL_TEST_AUDIO_SILENT", "is silent")
        var ends: [Double] = []
        if let raw = env["SILL_TEST_AUDIO_END"], !raw.isEmpty {
            let parsed = raw.split(separator: ",").map { Double($0).flatMap { $0 >= 0 && $0.isFinite ? $0 : nil } }
            if parsed.isEmpty || parsed.contains(where: { $0 == nil }) {
                lines.append("SILL_TEST_AUDIO_END=\(raw) ignored: S[,S…], seconds, 0 for a start that fails.")
            } else {
                ends = parsed.compactMap { $0 }
            }
        }
        self.ends = ends
        var answers: [Double] = []
        if let raw = env["SILL_TEST_AUDIO_ANSWER"], !raw.isEmpty {
            let parsed = raw.split(separator: ",").map { part -> Double? in
                if part == "never" { return .infinity }
                if part == "ok" { return 0 }
                return Double(part).flatMap { $0 > 0 && $0.isFinite ? $0 : nil }
            }
            if parsed.isEmpty || parsed.contains(where: { $0 == nil }) {
                lines.append("SILL_TEST_AUDIO_ANSWER=\(raw) ignored: A[,A…], each never, ok or seconds.")
            } else {
                answers = parsed.compactMap { $0 }
            }
        }
        self.answers = answers
        testLines = lines
    }

    private static func seconds(_ s: Double) -> String { s == s.rounded() ? "\(Int(s))" : "\(s)" }

    /// This start's number among the starts of a tone in this process, from 1.
    private static func countStart() -> Int { startsLock.withLock { starts += 1; return starts } }

    func start() async throws {
        let n = Self.countStart()
        let end = n <= ends.count ? ends[n - 1] : nil
        if end == 0 {
            for line in testLines { print(line) }
            print("Test audio: start \(n) of the tone fails (SILL_TEST_AUDIO_END).")
            throw Refused()
        }
        if n <= answers.count, answers[n - 1] > 0 {
            let after = answers[n - 1]
            print("Test audio: start \(n) of the tone is answered \(after.isFinite ? "after \(Self.seconds(after)) s" : "never") (SILL_TEST_AUDIO_ANSWER).")
            try await AudioStart.ask(late: onAnsweredLate) { answer in
                if after.isFinite { queue.asyncAfter(deadline: .now() + after) { answer(nil) } }
            } stopLate: {}
        }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            queue.async { [self] in
                for line in testLines { print(line) }
                if let end { print("Test audio: start \(n) of the tone ends by itself after \(Self.seconds(end)) s (SILL_TEST_AUDIO_END).") }
                endAfter = end
                // The host time ↔ wall clock mapping, taken once: frame 0 is now on both.
                let host = HostClock.now()
                let wall = Date().timeIntervalSince1970
                hostAtFrame0 = host
                startHost = host
                nextFrame = 0
                pausing = false
                tone = TestTone(sampleRate: Self.sampleRate, wallAtFrame0: wall, pitch: pitch)
                let t = DispatchSource.makeTimerSource(queue: queue)
                let every = Double(chunkFrames) / Self.sampleRate
                t.schedule(deadline: .now() + every, repeating: every, leeway: .milliseconds(1))
                t.setEventHandler { [weak self] in self?.tick() }
                t.resume()
                timer = t
                c.resume()
            }
        }
    }

    /// Returns once no chunk is being made or delivered.
    func stop() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            queue.async { [self] in
                timer?.cancel()
                timer = nil
                tone = nil
                c.resume()
            }
        }
    }

    /// On `queue`: every chunk whose last frame the clock has passed, unless a pause holds them, or
    /// the tone's end (SILL_TEST_AUDIO_END): no chunk from then on, and the pipeline told once.
    private func tick() {
        guard let tone else { return }
        let now = HostClock.now()
        let since = now - startHost
        if let endAfter, since >= endAfter {
            timer?.cancel()
            timer = nil
            self.tone = nil
            onStopped?("the test tone ended by itself after \(Self.seconds(endAfter)) s (TEST ONLY: SILL_TEST_AUDIO_END)")
            return
        }
        if pauses.contains(where: { since >= $0.at && since < $0.at + $0.seconds }) {
            pausing = true
            return
        }
        if pausing {
            // From where the clock is: the next chunk starts now.
            pausing = false
            nextFrame = Int(((now - hostAtFrame0) * Self.sampleRate).rounded(.up))
        }
        while hostAtFrame0 + Double(nextFrame + chunkFrames) / Self.sampleRate <= now {
            let at = Double(nextFrame) / Self.sampleRate
            let silent = silences.contains { at >= $0.at && at < $0.at + $0.seconds }
            let chunk = PCMChunk(samples: silent ? [Float](repeating: 0, count: chunkFrames * 2) : tone.samples(from: nextFrame, frames: chunkFrames),
                                 channels: 2, sampleRate: Self.sampleRate, hostTime: hostAtFrame0 + Double(nextFrame) / Self.sampleRate)
            nextFrame += chunkFrames
            onPCM?(chunk)
        }
    }
}
