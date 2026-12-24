import Foundation

/// How a device's picture goes into the frame an app takes (docs/camera-plan.md §24). Apps take wide pictures, 16 to 9. A
/// device held sideways sends one, which fits as it is. A device held upright sends a tall one, whichever of its cameras is
/// chosen, and an iPhone Duo open or closed the same: the picture stands as the world does (CameraCapture's rotation).
///
/// - `fill` (Crop an upright picture to fill the frame, on by default): the tall picture's middle fills the wide frame, as
///   Apple's Continuity Camera does with an iPhone that stands upright, and as every built-in camera's picture does. The
///   person is seen closer.
/// - `bars`: the whole tall picture in the middle of the frame, black at its sides: under a third of the frame is picture,
///   and a call's small tiles crop or shrink it again.
/// - Never turned to lie on its side: people in a call would see the person lying down.
package enum CameraFitPolicy {
    package enum Fit: Equatable { case fill, bars }

    /// `width` × `height` into an app's `into`: only a tall picture into a wide frame is ever cropped. Any other keeps its
    /// whole self, black around it where the shapes differ.
    package static func fit(width: Int, height: Int, into: (width: Int, height: Int), fillsUpright: Bool) -> Fit {
        fillsUpright && height > width && into.width > into.height ? .fill : .bars
    }

    /// The fit in the log's words, with the sizes.
    package static func words(width: Int, height: Int, into: (width: Int, height: Int), fillsUpright: Bool) -> String {
        let sizes = "\(width)×\(height)", frame = "\(into.width)×\(into.height)"
        if width * into.height == height * into.width { return width == into.width ? frame : "\(sizes) scaled to \(frame)" }
        switch fit(width: width, height: height, into: into, fillsUpright: fillsUpright) {
        case .fill: return "\(sizes) cropped to fill \(frame)"
        case .bars: return "\(sizes) whole in \(frame), black around it"
        }
    }

    package enum Copy {
        /// Settings › Streaming's second switch of the camera section, shown while the first is on, and its footnote.
        package static let toggle = "Crop an upright picture to fill the frame"
        package static let footnote = "An iPhone or iPad held upright sends a tall picture, and apps take wide ones. On, the middle of the picture fills the frame, as with Continuity Camera. Off, the whole picture shows, with black at its sides. Held sideways, the whole picture fills the frame either way."
    }
}
