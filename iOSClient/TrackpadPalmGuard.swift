import Foundation
import CoreGraphics

// Conservative palm & bezel-edge rejection guard for large trackpad surfaces (Phase 3).
//
// Pure Foundation + CoreGraphics — no UIKit or SwiftUI imports.
//
// Design invariants:
// 1. Active drags (`holdingDrag == true`) are never rejected on landing, and any touch already
//    accepted stays accepted for its entire lifetime even if contact radius broadens mid-drag.
// 2. Touches landing with a reliable `majorRadius > maxFingerRadius` are immediately rejected as
//    palms and excluded from `acceptedCount` before gesture finger counting.
// 3. Touches landing within `edgeInset` of any bezel edge are held (`.holdEdge`) until they move
//    deliberately inward past `edgeInset + inwardCommit` or travel `>= inwardCommit` toward the
//    interior, at which point they are rescued to `.accept`.

struct TrackpadPalmGuard: Equatable {
    struct Config: Equatable {
        var edgeInset: CGFloat
        var inwardCommit: CGFloat
        var maxFingerRadius: CGFloat

        init(edgeInset: CGFloat = 14, inwardCommit: CGFloat = 18, maxFingerRadius: CGFloat = 38) {
            self.edgeInset = max(0, edgeInset)
            self.inwardCommit = max(0, inwardCommit)
            self.maxFingerRadius = max(0, maxFingerRadius)
        }
    }

    struct TouchSample: Equatable {
        var id: Int
        var point: CGPoint
        var majorRadius: CGFloat
        var radiusReliable: Bool

        init(id: Int, point: CGPoint, majorRadius: CGFloat = 0, radiusReliable: Bool = false) {
            self.id = id
            self.point = point
            self.majorRadius = majorRadius
            self.radiusReliable = radiusReliable
        }
    }

    enum Decision: String, Equatable {
        case accept
        case holdEdge
        case rejectPalm
    }

    private struct TrackedTouch: Equatable {
        var decision: Decision
        var origin: CGPoint
    }

    var config: Config
    private var touches: [Int: TrackedTouch] = [:]

    init(config: Config = Config()) {
        self.config = config
    }

    /// Evaluates a newly landed touch.
    @discardableResult
    mutating func began(_ touch: TouchSample, in bounds: CGRect, holdingDrag: Bool = false) -> Decision {
        if holdingDrag {
            touches[touch.id] = TrackedTouch(decision: .accept, origin: touch.point)
            return .accept
        }

        if touch.radiusReliable && touch.majorRadius > config.maxFingerRadius {
            touches[touch.id] = TrackedTouch(decision: .rejectPalm, origin: touch.point)
            return .rejectPalm
        }

        if isInEdgeBand(touch.point, in: bounds) {
            touches[touch.id] = TrackedTouch(decision: .holdEdge, origin: touch.point)
            return .holdEdge
        }

        touches[touch.id] = TrackedTouch(decision: .accept, origin: touch.point)
        return .accept
    }

    /// Evaluates a moving touch. Already-accepted touches remain accepted forever; rejected palms
    /// stay rejected; held edge touches promote to `.accept` on deliberate inward movement.
    @discardableResult
    mutating func moved(_ touch: TouchSample, in bounds: CGRect) -> Decision {
        guard var tracked = touches[touch.id] else {
            return began(touch, in: bounds, holdingDrag: false)
        }

        switch tracked.decision {
        case .accept:
            return .accept

        case .rejectPalm:
            return .rejectPalm

        case .holdEdge:
            if shouldRescueEdgeTouch(origin: tracked.origin, current: touch.point, in: bounds) {
                tracked.decision = .accept
                touches[touch.id] = tracked
                return .accept
            }
            return .holdEdge
        }
    }

    /// Removes a finished or cancelled touch from tracking.
    mutating func ended(_ id: Int) {
        touches.removeValue(forKey: id)
    }

    /// Clears all tracked touches (e.g. on posture/layout transition).
    mutating func reset() {
        touches.removeAll()
    }

    /// Whether `id` is currently accepted for pointer/gesture processing.
    func isAccepted(_ id: Int) -> Bool {
        touches[id]?.decision == .accept
    }

    /// Number of currently active accepted touches (excludes rejected palms and held edge touches).
    var acceptedCount: Int {
        touches.values.reduce(0) { $0 + ($1.decision == .accept ? 1 : 0) }
    }

    // MARK: - Geometry helpers

    private func isInEdgeBand(_ point: CGPoint, in bounds: CGRect) -> Bool {
        guard config.edgeInset > 0, !bounds.isNull, !bounds.isEmpty else { return false }
        let inset = config.edgeInset
        return point.x < bounds.minX + inset
            || point.x > bounds.maxX - inset
            || point.y < bounds.minY + inset
            || point.y > bounds.maxY - inset
    }

    private func shouldRescueEdgeTouch(origin: CGPoint, current: CGPoint, in bounds: CGRect) -> Bool {
        guard !bounds.isNull, !bounds.isEmpty else { return false }

        // Condition 1: moved past `edgeInset + inwardCommit` from all four bezel edges.
        let commitInset = config.edgeInset + config.inwardCommit
        if bounds.width >= 2 * commitInset, bounds.height >= 2 * commitInset {
            let deepInside = current.x >= bounds.minX + commitInset
                && current.x <= bounds.maxX - commitInset
                && current.y >= bounds.minY + commitInset
                && current.y <= bounds.maxY - commitInset
            if deepInside { return true }
        }

        // Condition 2: traveled at least `inwardCommit` toward the interior from the held edge(s).
        let inset = config.edgeInset
        var maxInwardTravel: CGFloat = 0
        if origin.x < bounds.minX + inset {
            maxInwardTravel = max(maxInwardTravel, current.x - origin.x)
        }
        if origin.x > bounds.maxX - inset {
            maxInwardTravel = max(maxInwardTravel, origin.x - current.x)
        }
        if origin.y < bounds.minY + inset {
            maxInwardTravel = max(maxInwardTravel, current.y - origin.y)
        }
        if origin.y > bounds.maxY - inset {
            maxInwardTravel = max(maxInwardTravel, origin.y - current.y)
        }
        return maxInwardTravel >= config.inwardCommit
    }
}
