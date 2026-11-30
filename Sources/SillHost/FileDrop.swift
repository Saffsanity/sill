import AppKit
import CoreGraphics
import StreamProtocol

/// Synthesizes a macOS file drag-and-drop onto `point` (CG global points, top-left origin) from an 8×8
/// non-activating panel of Sill's own, reporting whether the receiving window accepted the session
/// (docs/files-plan.md §7.4). Main actor only.
@MainActor
final class FileDrop: NSObject, NSDraggingSource {
    private struct QueuedJob {
        let urls: [URL]
        let point: CGPoint
        let done: (Bool) -> Void
    }

    private var runID: UInt64 = 0
    private var panel: NSPanel?
    private var pendingURLs: [URL] = []
    private var completion: ((Bool) -> Void)?
    private var safetyTimer: DispatchWorkItem?
    private var mouseDownPosted = false
    private var mouseUpPosted = false
    private var lastPostedPoint: CGPoint = .zero
    private var waitingJobs: [QueuedJob] = []

    var onSillMotion: (() -> Void)?
    var canPost: () -> Bool = { true }

    /// Inspects the frontmost on-screen window at `point` (CG global coordinates, top-left origin),
    /// ignoring Sill's own windows, transparent shims, wallpaper/desktop layers (`layer < 0`), and
    /// Window Server cursor/overlay layers (`layer >= popUpMenuWindow`).
    static func topmostWindow(at point: CGPoint) -> FileDropPolicy.TopWindow? {
        let selfPID = getpid()
        let ceiling = Int(CGWindowLevelForKey(.popUpMenuWindow))
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else {
            return nil
        }
        let running = NSWorkspace.shared.runningApplications
        var bundleByPID: [Int32: String] = [:]
        for app in running {
            if let bid = app.bundleIdentifier {
                bundleByPID[app.processIdentifier] = bid
            }
        }
        for entry in list {
            guard let pidNum = entry[kCGWindowOwnerPID as String] as? NSNumber else { continue }
            let pid = pidNum.int32Value
            if pid == selfPID { continue }
            let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            if layer < 0 || layer >= ceiling { continue }
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            if alpha <= 0.01 { continue }
            guard let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: boundsDict),
                  rect.width > 1, rect.height > 1,
                  rect.contains(point) else {
                continue
            }
            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            let bundleID = bundleByPID[pid]
            if ownerName == "Window Server" && bundleID == nil { continue }
            if layer == 0 && ownerName.isEmpty && (bundleID ?? "").isEmpty { continue }
            let wid = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value ?? 0
            return FileDropPolicy.TopWindow(windowID: wid, ownerName: ownerName, bundleID: bundleID, pid: pid, layer: layer)
        }
        return nil
    }

    /// Cancels any active and queued drops (e.g. when the Mac locks), balancing any held left button.
    func cancelAll() {
        let queued = waitingJobs
        waitingJobs = []
        finishCurrent(forRun: runID, took: false, startNext: false)
        for job in queued {
            job.done(false)
        }
    }

    /// Enqueues or starts the synthetic drag of `urls` onto `point`, calling `done(true)` when a target
    /// window accepts the drop (`operation != []`), or `done(false)` when rejected or cancelled.
    func perform(urls: [URL], at point: CGPoint, done: @escaping (Bool) -> Void) {
        guard !urls.isEmpty, canPost() else { done(false); return }
        if completion != nil {
            waitingJobs.append(QueuedJob(urls: urls, point: point, done: done))
            return
        }
        startJob(QueuedJob(urls: urls, point: point, done: done))
    }

    private func startJob(_ job: QueuedJob) {
        guard canPost() else {
            job.done(false)
            startNextIfAny()
            return
        }
        runID &+= 1
        let thisRun = runID
        pendingURLs = job.urls
        completion = job.done
        mouseDownPosted = false
        mouseUpPosted = false
        lastPostedPoint = job.point

        let zeroHeight = NSScreen.screens.first?.frame.height ?? CGDisplayBounds(CGMainDisplayID()).height
        let appKitFrame = NSRect(x: job.point.x - 4, y: zeroHeight - job.point.y - 4, width: 8, height: 8)
        let p = UnclampedDropPanel(contentRect: appKitFrame,
                                   styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered,
                                   defer: false)
        p.level = .screenSaver
        p.sharingType = .none
        p.isOpaque = false
        p.backgroundColor = NSColor.black.withAlphaComponent(0.01)
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.setFrame(appKitFrame, display: true)

        let view = FileDropStartView(frame: NSRect(x: 0, y: 0, width: 8, height: 8))
        view.onPress = { [weak self, weak view] event in
            guard let self, let view, self.runID == thisRun, self.completion != nil else { return }
            self.beginSession(from: view, event: event, forRun: thisRun)
        }
        p.contentView = view
        p.orderFrontRegardless()
        panel = p

        let source = CGEventSource(stateID: .hidSystemState)
        func post(_ type: CGEventType, at pos: CGPoint, after: Double) {
            DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
                guard let self, self.runID == thisRun, self.completion != nil else { return }
                guard self.canPost() else {
                    self.finishCurrent(forRun: thisRun, took: false, startNext: true)
                    return
                }
                self.onSillMotion?()
                self.lastPostedPoint = pos
                if type == .leftMouseDown { self.mouseDownPosted = true }
                if type == .leftMouseUp { self.mouseUpPosted = true }
                CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: pos, mouseButton: .left)?
                    .post(tap: .cghidEventTap)
            }
        }

        let point = job.point
        post(.mouseMoved, at: point, after: 0.04)
        post(.leftMouseDown, at: point, after: 0.09)
        post(.leftMouseDragged, at: CGPoint(x: point.x + 6, y: point.y + 6), after: 0.18)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, self.runID == thisRun else { return }
            self.panel?.orderOut(nil)
        }
        post(.leftMouseDragged, at: CGPoint(x: point.x + 2, y: point.y + 2), after: 0.36)
        post(.leftMouseDragged, at: point, after: 0.50)
        post(.leftMouseUp, at: point, after: 0.68)

        let timeout = DispatchWorkItem { [weak self] in
            self?.finishCurrent(forRun: thisRun, took: false, startNext: true)
        }
        safetyTimer = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: timeout)
    }

    private func beginSession(from view: NSView, event: NSEvent, forRun thisRun: UInt64) {
        guard canPost() else {
            finishCurrent(forRun: thisRun, took: false, startNext: true)
            return
        }
        let items = pendingURLs.map { url -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            item.setDraggingFrame(NSRect(x: 0, y: 0, width: 8, height: 8),
                                  contents: NSWorkspace.shared.icon(forFile: url.path))
            return item
        }
        guard !items.isEmpty else {
            finishCurrent(forRun: thisRun, took: false, startNext: true)
            return
        }
        view.beginDraggingSession(with: items, event: event, source: self)
    }

    nonisolated func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .generic]
    }

    nonisolated func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let took = !operation.isEmpty
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.finishCurrent(forRun: self.runID, took: took, startNext: true)
        }
    }

    private func finishCurrent(forRun targetRun: UInt64, took: Bool, startNext: Bool) {
        guard runID == targetRun, let cb = completion else { return }
        completion = nil
        safetyTimer?.cancel()
        safetyTimer = nil
        panel?.close()
        panel = nil
        pendingURLs = []

        if mouseDownPosted && !mouseUpPosted {
            mouseUpPosted = true
            onSillMotion?()
            let source = CGEventSource(stateID: .hidSystemState)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: lastPostedPoint, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }

        cb(took)
        if startNext { startNextIfAny() }
    }

    private func startNextIfAny() {
        guard completion == nil, !waitingJobs.isEmpty else { return }
        let next = waitingJobs.removeFirst()
        startJob(next)
    }
}

private final class UnclampedDropPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class FileDropStartView: NSView {
    var onPress: ((NSEvent) -> Void)?
    override func mouseDown(with event: NSEvent) { onPress?(event) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
