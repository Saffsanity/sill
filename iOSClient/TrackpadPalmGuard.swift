import CoreGraphics

/// Trackpad Only's edge band: a finger that lands this near the pad's edge is the hand holding the phone, not a stroke.
/// Decided once, as it lands, for everything that watches the pad (`TrackpadSurface.gestureRecognizer(_:shouldReceive:)`),
/// so a rejected touch is no finger anywhere: it moves, clicks and scrolls nothing, and is no second finger of a stroke.
/// A stroke that began further in may run into the band.
///
/// By place alone. `UITouch.majorRadius` was tried for palms and says too little: the iPhone Duo reports two values
/// (11.34 and 22.68 pt), a light finger's among both.
///
/// Pure: CoreGraphics only, checked in Tests/checks/trackpad-stroke.
struct TrackpadPalmGuard: Equatable {
    /// The band's width in points; 0 rejects nothing.
    var edgeInset: CGFloat = 0

    /// Whether a finger landing at `point` is left out. Never while a button is held: a hand that shifts mid-drag must not
    /// lose the finger that carries it on.
    func rejects(_ point: CGPoint, in bounds: CGRect, holdingButton: Bool) -> Bool {
        guard !holdingButton, edgeInset > 0, !bounds.isEmpty else { return false }
        return point.x < bounds.minX + edgeInset || point.x > bounds.maxX - edgeInset
            || point.y < bounds.minY + edgeInset || point.y > bounds.maxY - edgeInset
    }
}
