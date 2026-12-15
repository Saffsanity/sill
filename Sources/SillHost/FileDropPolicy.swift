import Foundation
import CoreGraphics
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// Decides whether a transfer offered with a drop point (`FileTransfer.Point`) should synthesize a macOS
/// drag-and-drop onto the window under the finger or stay saved in `Downloads › Sill` with an explanation
/// (docs/files-plan.md §6.5). Pure, on plain values.
enum FileDropPolicy {
    enum Source: Equatable, Sendable {
        case none
        case desktop
        case window(id: UInt32, ownerPID: Int32?)
    }

    struct TopWindow: Equatable, Sendable {
        var windowID: UInt32
        var ownerName: String
        var bundleID: String?
        var pid: Int32
        var layer: Int

        init(windowID: UInt32, ownerName: String, bundleID: String?, pid: Int32, layer: Int) {
            self.windowID = windowID
            self.ownerName = ownerName
            self.bundleID = bundleID
            self.pid = pid
            self.layer = layer
        }
    }

    enum Refusal: String, Equatable, Sendable {
        case dryRun
        case locked
        case hostDisabled
        case noAccessibility
        case buttonHeld
        case nothingStreams
        case sourceChanged
        case outside
        case dock
        case systemUI
        case covered

        /// Human-readable clause after `"It wasn’t dropped: "` (`docs/files-plan.md §10`), or nil when
        /// silent (`dryRun`).
        func words(mac: String) -> String? {
            switch self {
            case .dryRun: return nil
            case .locked: return "\(mac) was locked"
            case .hostDisabled: return "“Let devices drop files into apps” is off in Sill’s Settings on this Mac"
            case .noAccessibility: return "\(mac) can’t click for Sill yet"
            case .buttonHeld: return "a mouse button was held"
            case .nothingStreams: return "nothing was on screen"
            case .sourceChanged: return "another window was chosen while it sent"
            case .outside: return "it landed outside the window"
            case .dock: return "the Dock was there"
            case .systemUI: return "macOS controls were there"
            case .covered: return "another window covers that spot"
            }
        }
    }

    enum Decision: Equatable, Sendable {
        case drop(at: CGPoint, appName: String)
        case save(Refusal)
    }

    static let notTakenReason = "the window there didn’t take it"
    /// Dock level (`kCGDockWindowLevel == 20`): app modal sheets (`3` / `8`) sit below it; Dock, menu bar
    /// and system HUDs sit at or above it.
    static let dockLayerFloor = 20

    private static func sameTarget(_ a: Source, _ b: Source) -> Bool {
        switch (a, b) {
        case (.desktop, .desktop): return true
        case (.window(let idA, _), .window(let idB, _)): return idA == idB
        default: return false
        }
    }

    static func decide(
        drop: FileTransfer.Point,
        active: Source,
        intendedSource: Source? = nil,
        sourceRect: CGRect?,
        displayScale: CGFloat?,
        topmost: (CGPoint) -> TopWindow?,
        buttonHeld: Bool,
        locked: Bool,
        accessibilityGranted: Bool,
        synthetic: Bool
    ) -> Decision {
        if synthetic { return .save(.dryRun) }
        if locked { return .save(.locked) }
        if !accessibilityGranted { return .save(.noAccessibility) }
        if buttonHeld { return .save(.buttonHeld) }

        switch active {
        case .none:
            return .save(.nothingStreams)
        case .desktop, .window:
            break
        }

        if let intendedSource, !sameTarget(intendedSource, active) {
            return .save(.sourceChanged)
        }

        guard let rect = sourceRect, !rect.isNull, rect.width > 0, rect.height > 0 else {
            return .save(.nothingStreams)
        }
        guard drop.x.isFinite, drop.y.isFinite,
              drop.x >= 0, drop.x <= 1, drop.y >= 0, drop.y <= 1 else {
            return .save(.outside)
        }

        let target = InputLanding.point(x: drop.x, y: drop.y, in: rect, displayScale: displayScale)
        let top = topmost(target)

        if let top {
            let bundle = (top.bundleID ?? "").lowercased()
            if bundle == "com.apple.dock" {
                return .save(.dock)
            }
            if CatalogWindows.systemInterface.contains(bundle) || top.layer >= dockLayerFloor {
                return .save(.systemUI)
            }
        }

        switch active {
        case .none:
            return .save(.nothingStreams)
        case .desktop:
            if let top {
                let isOpenSavePanel = (top.bundleID ?? "").lowercased().hasPrefix("com.apple.appkit.xpc.")
                guard top.layer == 0 || isOpenSavePanel else {
                    return .save(.systemUI)
                }
                let app = top.ownerName.trimmingCharacters(in: .whitespacesAndNewlines)
                return .drop(at: target, appName: app.isEmpty ? "Finder" : app)
            }
            return .drop(at: target, appName: "Finder")
        case .window(let streamedID, let ownerPID):
            guard let top else { return .save(.outside) }
            let sameWindow = top.windowID == streamedID && top.layer == 0
            let isOpenSavePanel = (top.bundleID ?? "").lowercased().hasPrefix("com.apple.appkit.xpc.")
            // `top.layer > 0` admits modal sheets/popovers of the streamed app without admitting a second
            // normal `layer == 0` window of the same app covering the streamed window.
            let sameAppChild = (ownerPID != nil && top.pid == ownerPID && top.layer > 0 && top.layer < dockLayerFloor)
                || (isOpenSavePanel && top.layer < dockLayerFloor)
            guard sameWindow || sameAppChild else {
                return top.layer != 0 ? .save(.systemUI) : .save(.covered)
            }
            let app = top.ownerName.trimmingCharacters(in: .whitespacesAndNewlines)
            return .drop(at: target, appName: app.isEmpty ? "the app" : app)
        }
    }
}
