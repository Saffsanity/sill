import BackgroundTasks
import Foundation

/// Files that go on after Sill has left the screen, with iOS's own card (iOS 26, BGContinuedProcessingTask): iOS runs the task
/// and the card together and ends them together, so the card is never there for a transfer that is not. LiveActivities says
/// when it is asked for and what it says; StreamClient+LiveActivities asks. On an older iOS nothing here does anything, and a
/// transfer has iOS's 30 seconds as before. One per window. Main thread.
final class ContinuedTransfer {
    /// What Info.plist's BGTaskSchedulerPermittedIdentifiers allows, each task with a name of its own after it.
    static let prefix = (Bundle.main.bundleIdentifier ?? "me.saffer.sill") + ".files."

    /// The person stopped it on the card, or iOS did: the transfer stops with it.
    var onStopped: (() -> Void)?
    /// iOS began to carry the transfer, or stopped.
    var onChange: (() -> Void)?

    private enum State {
        case none
        case asked(String)
        case carried(String, BGTask)
    }
    private var state = State.none
    private var words: LiveActivities.Words?
    private var toldAt = 0.0

    /// iOS lets the transfer go on, whatever is on the screen.
    var carries: Bool { if case .carried = state { return true } else { return false } }
    var idle: Bool { if case .none = state { return true } else { return false } }

    /// Asks iOS, once a transfer. Refused (too many tasks, too little power), nothing is owed: iOS's 30 seconds stand.
    func ask(_ first: LiveActivities.Words) {
        guard idle, #available(iOS 26.0, *) else { return }
        let id = Self.prefix + UUID().uuidString
        let known = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] task in
            guard let self, case .asked(id) = self.state else {
                task.setTaskCompleted(success: true)        // over before iOS came to it
                return
            }
            self.begin(id, task)
        }
        guard known else { return }
        let request = BGContinuedProcessingTaskRequest(identifier: id, title: first.title, subtitle: first.detail)
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
            state = .asked(id)
            words = first
        } catch {
            #if DEBUG
            print("files: iOS lets this transfer go on for its 30 seconds only (\(error.localizedDescription))")
            #endif
        }
    }

    private func begin(_ id: String, _ task: BGTask) {
        state = .carried(id, task)
        task.expirationHandler = { [weak self] in
            DispatchQueue.main.async {
                guard let self, case .carried(id, _) = self.state else { return }
                #if DEBUG
                print("files: stopped on iOS's card")
                #endif
                self.onStopped?()
                self.end(success: false)
            }
        }
        if let words { say(words) }
        #if DEBUG
        print("files: iOS lets this transfer go on after Sill leaves")
        #endif
        onChange?()
    }

    /// How far it is, as often as LiveActivities.tells.
    func tell(_ new: LiveActivities.Words, now: Double = ProcessInfo.processInfo.systemUptime) {
        guard !idle, LiveActivities.tells(new, last: words, at: toldAt, now: now) else { return }
        words = new
        toldAt = now
        say(new)
    }

    private func say(_ w: LiveActivities.Words) {
        guard #available(iOS 26.0, *), case .carried(_, let task) = state, let task = task as? BGContinuedProcessingTask else { return }
        task.progress.totalUnitCount = w.total
        task.progress.completedUnitCount = w.moved
        task.updateTitle(w.title, subtitle: w.detail)
    }

    /// The transfer is over: the card goes with it.
    func end(success: Bool) {
        let was = state
        state = .none
        words = nil
        toldAt = 0
        switch was {
        case .none: return
        case .asked(let id): BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id)
        case .carried(_, let task):
            if success, #available(iOS 26.0, *), let task = task as? BGContinuedProcessingTask {
                task.progress.completedUnitCount = task.progress.totalUnitCount
            }
            task.setTaskCompleted(success: success)
            onChange?()
        }
    }
}
