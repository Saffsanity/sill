import Foundation

/// A meter on screen (MicrophoneMeterLayers). Main thread.
protocol MicrophoneMeterSink: AnyObject {
    /// A buffer's levels (MicrophoneLevel), `seconds` of sound.
    func hear(_ levels: [Float], after seconds: Double)
}

/// One capture's word to Stats for Nerds (docs/stats-plan.md, "The microphone"): how loud it is and what it sends. While no meter is on screen a buffer costs one look at a lock and nothing is
/// measured; while one is, its five levels are measured on the capture's queue (some microseconds for each 100 ms) and handed
/// to the meters on the main thread, ten times a second, past SwiftUI: no view's body runs for them.
///
/// Threads: `heard`, `sent` and `ended` on the capture's queue; the rest on the main thread; the counts under the lock.
final class MicrophoneMeter {
    private let lock = NSLock()
    private var watched = false
    private var packets = 0
    private var dropped = 0
    /// The packets in the message going out now (`sending`). Only on the capture's queue.
    private var carried = 0
    /// The meters on screen. Main thread.
    private let views = NSHashTable<AnyObject>.weakObjects()

    // MARK: From the capture's queue

    /// A capture buffer, 48 kHz mono.
    func heard(_ samples: [Float]) {
        guard lock.withLock({ watched }) else { return }
        show(MicrophoneLevel.levels(samples), after: Double(samples.count) / 48_000)
    }

    /// The next message carries this many packets; then whether the link took it.
    func sending(_ count: Int) { carried = count }
    func sent(_ taken: Bool) {
        lock.withLock { if taken { packets += carried } else { dropped += carried } }
    }

    /// The recording ended: the meters fall to nothing.
    func ended() {
        guard lock.withLock({ watched }) else { return }
        show(Array(repeating: 0, count: MicrophoneLevel.slices), after: 0.1)
    }

    /// Levels to the meters on screen; the harness's script calls it too.
    func show(_ levels: [Float], after seconds: Double) {
        DispatchQueue.main.async { [self] in for case let view as MicrophoneMeterSink in views.allObjects { view.hear(levels, after: seconds) } }
    }

    // MARK: From the main thread

    /// The packets sent and dropped since the last read.
    func taken() -> (packets: Int, dropped: Int) {
        lock.withLock {
            defer { packets = 0; dropped = 0 }
            return (packets, dropped)
        }
    }

    /// A meter came on screen or left it: the levels are measured only while one is there.
    func watch(_ view: MicrophoneMeterSink, _ on: Bool) {
        if on { views.add(view) } else { views.remove(view) }
        let any = !views.allObjects.isEmpty
        lock.withLock { watched = any }
    }
}
