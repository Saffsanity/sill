import Foundation
import os

@main
struct Check {
    @MainActor private static var watcher: CursorShapeWatcher!
    @MainActor private static var published = 0

    @MainActor static func main() {
        // The first read cannot finish until the main queue has stopped and restarted the watcher.
        // A blocked main queue, or no further polls, fails rather than hanging the test.
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
            print("FAIL: the watcher did not finish")
            exit(1)
        }
        let release = DispatchSemaphore(value: 0)
        let reads = OSAllocatedUnfairLock(initialState: 0)
        watcher = CursorShapeWatcher { previous in
            dispatchPrecondition(condition: .notOnQueue(.main))
            switch reads.withLock({ $0 += 1; return $0 }) {
            case 1:
                DispatchQueue.main.async {
                    watcher.running = false
                    watcher.running = true
                    release.signal()
                }
                release.wait()
                return .init(hash: 1, blob: Data([1]), standard: true)
            case 2:
                guard previous == nil else { print("FAIL: stale hash"); exit(1) }
                return .init(hash: 2, blob: Data([2]), standard: false)
            default:
                DispatchQueue.main.async {
                    guard previous == 2, published == 1 else { print("FAIL: queued reads or lost change"); exit(1) }
                    print("ok: input queue free, stale read discarded, next shape and hash delivered")
                    exit(0)
                }
                return nil
            }
        }
        watcher.onChange = { blob, standard in
            dispatchPrecondition(condition: .onQueue(.main))
            guard blob == Data([2]), !standard, watcher.current == blob, !watcher.currentIsStandard else {
                print("FAIL: published a stale shape or mismatched kind")
                exit(1)
            }
            published += 1
        }
        watcher.running = true
        dispatchMain()
    }
}
