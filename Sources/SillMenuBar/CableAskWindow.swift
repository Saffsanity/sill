import AppKit
import Observation
import SwiftUI
import SillHostCore

@MainActor @Observable
final class CableAskState {
    var question: RemoteStatus.CableQuestion?
}

/// "Allow “Den” to pair with this Mac?" (CableAsk): an iPhone or iPad plugged in with a USB cable asked to pair. A window of
/// Sill's own, as the pairing code's is: in front of every app's windows, over a full-screen app too, without activating
/// Sill or taking the keyboard (`WindowPlacement.showInFront`), so nothing typed in another app answers it, and neither
/// button is the default one. It stays until it is answered, the device is unplugged or the device no longer asks. Closing
/// it is Don't Allow. Screen Sharing shows it: it holds no code. Devices that stream this Mac never see it, as they see none
/// of Sill's windows.
@MainActor
final class CableAskWindowController: NSWindowController, NSWindowDelegate {
    private let model: AppModel
    private let state = CableAskState()
    private var shownAt = Date.distantPast

    init(model: AppModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 190), styleMask: [.titled, .closable],
                              backing: .buffered, defer: true)
        window.title = CableAsk.Words.title
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert([.moveToActiveSpace, .fullScreenAuxiliary])
        super.init(window: window)
        let host = NSHostingController(rootView: LiveCableAskView(state: state, answer: { [weak self] in self?.answer($0) }))
        host.sizingOptions = [.preferredContentSize]
        window.contentViewController = host
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not from a nib") }

    /// This question on screen, or the window away (nil). Arrives on a main-actor hop: it shows a window, no modal loop.
    func show(_ question: RemoteStatus.CableQuestion?) {
        guard let window else { return }
        state.question = question
        guard let question else { window.close(); return }
        shownAt = Date()
        if !window.isVisible { window.center() }
        WindowPlacement.showInFront(window)
        // Without the keyboard or focus VoiceOver would say nothing (the cable notice does the same).
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: CableAsk.Words.question(asker: question.asker, kind: question.kind),
                                        .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    /// The menu's "Click to answer.": forward and key.
    func bringForward() {
        guard let window, state.question != nil else { return }
        WindowPlacement.bringForward(window)
    }

    /// Why an allowed device was not saved; nil when the question is answered (the core then calls `show` with what is next).
    private func answer(_ allow: Bool) -> String? {
        guard let question = state.question else { return nil }
        guard CableAsk.takesClick(shownFor: Date().timeIntervalSince(shownAt)) else { return nil }
        return model.answerCableQuestion(question.id, allow: allow)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard state.question != nil else { return true }
        _ = answer(false)          // closes it, or shows the next question
        return false
    }
}

private struct LiveCableAskView: View {
    let state: CableAskState
    let answer: (Bool) -> String?

    var body: some View {
        if let question = state.question {
            CableAskView(question: question, answer: answer).id(question.id)
        }
    }
}

/// The question. Values in, the answer out, so the previews can draw it.
struct CableAskView: View {
    let question: RemoteStatus.CableQuestion
    var answer: (Bool) -> String? = { _ in nil }
    /// The keychain did not keep the last Allow (the previews set it).
    @State var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(CableAsk.Words.question(asker: question.asker, kind: question.kind))
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Text(CableAsk.Words.about(kind: question.kind))
                .fixedSize(horizontal: false, vertical: true)
            Text(CableAsk.Words.unsure(kind: question.kind))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let problem {
                Warning(CableAsk.Words.notSaved(kind: question.kind, reason: withoutFullStop(problem)))
            }
            HStack {
                Spacer()
                Button(CableAsk.Words.dontAllow) { problem = answer(false) }
                Button(CableAsk.Words.allow) { problem = answer(true) }
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
