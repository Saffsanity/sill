import ActivityKit
import SwiftUI
import UIKit

/// Sill's one Live Activity, carried out: LiveActivities.Board says when it starts, changes and ends, and this tells iOS. One for
/// the whole app, whatever number of windows it has. It asks for nothing while the kinds are unticked or the switch is off, and at
/// rest it runs nothing: a word a minute goes to iOS only while a card stands. Main thread.
final class LiveActivityKeeper: ObservableObject {
    static let shared = LiveActivityKeeper()

    /// iOS lets Sill show Live Activities: its own switch for Sill, in Settings.
    @Published private(set) var allowed = !StreamClient.liveActivityKinds.isEmpty && ActivityAuthorizationInfo().areActivitiesEnabled

    private struct Entry {
        weak var client: StreamClient?
        let id: Int
    }
    private var entries: [Entry] = []
    private var nextID = 1
    private var board = LiveActivities.Board()
    private var activity: Activity<SillActivity>?
    private var again: DispatchWorkItem?
    /// iOS's words in the order they were said.
    private var said: Task<Void, Never>?
    private var looking = false
    /// A card with its last word may still be on the Lock Screen.
    private var lastWord = false

    private init() {
        #if DEBUG
        // `-SillLiveAllowed 0`: as if iOS's own switch for Sill were off (a photo of the rows).
        if UserDefaults.standard.string(forKey: "SillLiveAllowed") == "0" { allowed = false; return }
        #endif
        guard !StreamClient.liveActivityKinds.isEmpty else { return }       // the iPad app on a Mac
        // What an earlier run of Sill left standing says nothing true any more.
        for old in Activity<SillActivity>.activities { tell { await old.end(nil, dismissalPolicy: .immediate) } }
        LiveActivityDoor.stopMicrophone = { [weak self] in self?.stopMicrophone() }
        Task { @MainActor [weak self] in
            for await on in ActivityAuthorizationInfo().activityEnablementUpdates {
                guard let self else { return }
                if self.allowed != on { self.allowed = on }
                self.look()
            }
        }
        for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                     UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.look()
                // Sill's state reads its new value only once the notification has gone out: about to be left it still reads as in
                // front, and the way back's card starts in no other moment.
                DispatchQueue.main.async { self?.look() }
            }
        }
    }

    /// Each window's client, as it is made.
    func add(_ client: StreamClient) {
        entries.removeAll { $0.client == nil }
        entries.append(Entry(client: client, id: nextID))
        nextID += 1
    }

    /// This window's microphone goes on although Sill is not in front.
    func goesOn(_ client: StreamClient) -> Bool {
        entries.first { $0.client === client }.map { board.goesOn($0.id) } ?? false
    }

    /// Anything a card depends on may have changed.
    func look() {
        guard !looking, !StreamClient.liveActivityKinds.isEmpty else { return }
        #if DEBUG
        if LayoutHarness.Spec.fromLaunchArguments != nil, !UserDefaults.standard.bool(forKey: "SillLive") { return }     // a photo's mock
        #endif
        looking = true
        if lastWord, UIApplication.shared.applicationState == .active {
            lastWord = false                // the person is back: "Your session has ended" goes too
            for old in Activity<SillActivity>.activities where old.id != activity?.id { tell { await old.end(nil, dismissalPolicy: .immediate) } }
        }
        let now = now
        carryOut(board.look(now))
        looking = false
        settle()
    }

    /// Where Sill is now.
    static var place: LiveActivities.Place {
        switch UIApplication.shared.applicationState {
        case .active: return .front
        case .inactive: return .leaving
        default: return .away
        }
    }

    private var now: LiveActivities.Now {
        entries.removeAll { $0.client == nil }
        let choice = StreamClient.liveActivities
        return LiveActivities.Now(
            windows: entries.compactMap { e in
                e.client.map { LiveActivities.Window(id: e.id, mac: $0.macName, kind: $0.liveMacKind, microphone: $0.liveMicrophone,
                                                       connected: $0.connected, waits: $0.liveWaits, until: $0.liveUntil, used: $0.lastActionAt ?? $0.personSessionAt) }
            },
            wanted: Set(StreamClient.liveActivityKinds.filter(choice.wants)), allowed: allowed,
            place: Self.place,
            device: StreamClient.deviceWord, at: Date())
    }

    private func carryOut(_ step: LiveActivities.Step) {
        switch step {
        case .none: return
        case .start(let card):
            do {
                let made = try Activity.request(attributes: SillActivity(), content: content(card.face), pushType: nil)
                activity = made
                watch(made)
                sayAgain()
                #if DEBUG
                print("live: a card (\(card.face.what.rawValue))")
                #endif
            } catch {
                board.refused()
                #if DEBUG
                print("live: iOS starts no card: \(error.localizedDescription)")
                #endif
            }
        case .change(let card):
            say(card.face)
            #if DEBUG
            print("live: the card says \(card.face.what.rawValue)")
            #endif
        case .finish(let card):
            guard let old = activity else { return }
            activity = nil
            again?.cancel(); again = nil
            lastWord = true
            let content = ActivityContent(state: SillActivity.ContentState(face: card.face), staleDate: nil)
            tell { await old.end(content, dismissalPolicy: .after(Date(timeIntervalSinceNow: LiveActivities.lastWordFor))) }
            #if DEBUG
            print("live: the card's last word: \(card.face.what.rawValue)")
            #endif
        case .end:
            guard let old = activity else { return }
            activity = nil
            again?.cancel(); again = nil
            tell { await old.end(nil, dismissalPolicy: .immediate) }
            #if DEBUG
            print("live: the card goes")
            #endif
        }
    }

    /// What goes on under the card began or ended with it: the windows' microphones and sessions follow.
    private func settle() {
        for e in entries {
            guard let client = e.client else { continue }
            client.liveCardChanged(board.goesOn(e.id))
            client.liveSoundChanged()
            client.liveKeepChanged()
        }
    }

    private func content(_ face: LiveFace) -> ActivityContent<SillActivity.ContentState> {
        ActivityContent(state: .init(face: face), staleDate: LiveActivities.stale(face, now: Date()))
    }

    private func say(_ face: LiveFace) {
        guard let activity else { return }
        let content = content(face)
        tell { await activity.update(content) }
        sayAgain()
    }

    /// Said again before it counts as old, for as long as it stands; a look first, so what stopped being true ends it.
    private func sayAgain() {
        again?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.look()
            if let face = self.board.card?.face { self.say(face) }
        }
        again = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LiveActivities.saidEvery, execute: work)
    }

    /// `then`, once iOS has heard everything said so far, or a second later: what lets Sill go to sleep waits for it.
    func afterWords(_ then: @escaping () -> Void) {
        var done = false
        let once = { if !done { done = true; then() } }
        Task { @MainActor [said] in await said?.value; once() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: once)
    }

    private func tell(_ word: @escaping () async -> Void) {
        let before = said
        said = Task { await before?.value; await word() }
    }

    /// The person swiped it away, or iOS ended it.
    private func watch(_ made: Activity<SillActivity>) {
        Task { @MainActor [weak self] in
            for await state in made.activityStateUpdates {
                guard state == .dismissed || state == .ended else { continue }
                guard let self, self.activity?.id == made.id else { return }        // Sill ended it itself
                self.activity = nil
                self.again?.cancel(); self.again = nil
                #if DEBUG
                print("live: the card went (\(state == .dismissed ? "swiped away" : "iOS ended it"))")
                #endif
                if state == .dismissed {
                    if self.board.swiped() { MicrophoneSwitch.shared.set(false) }
                } else {
                    self.board.refused()
                }
                self.settle()
                self.look()
                return
            }
        }
    }

    /// The card's button: Share Microphone off, as in Settings.
    private func stopMicrophone() {
        MicrophoneSwitch.shared.set(false)
        look()
    }
}
