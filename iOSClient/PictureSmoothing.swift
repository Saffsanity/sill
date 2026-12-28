import Foundation
import CoreGraphics

/// How the picture is scaled to the screen (Picture Smoothing; issue #106, built on addhumal's #107), a
/// setting of this device's own, never sent. Automatic is the system's video layer, as Sill has always drawn
/// it, and the default; every other level decodes the stream itself and draws it with Metal
/// (MetalStreamRenderer), scaled with that level's filter. Pure: the levels, which layer gets the frames
/// (`route`, Picture in Picture included), where the renderer draws (`plan`, pinch zoom included), the
/// shader's filters and the weights it uses (so a check can hold the shader to them).
enum PictureSmoothing: String, CaseIterable {
    case automatic, none, low, medium, high

    static let defaultsKey = "Sill.pictureSmoothing"

    /// Posted on main after the stored level changed (the Settings row, the harness): every window's client
    /// reads it again (`StreamClient.setSmoothing`).
    static let changed = Notification.Name("SillPictureSmoothingChanged")

    /// Stores `level` as this device's and tells every window. Main thread.
    static func store(_ level: PictureSmoothing) {
        UserDefaults.standard.set(level.rawValue, forKey: defaultsKey)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// The stored value, Automatic for nothing or a value this build does not know.
    static func stored(_ raw: String?) -> PictureSmoothing { raw.flatMap(PictureSmoothing.init(rawValue:)) ?? .automatic }

    var title: String {
        switch self {
        case .automatic: return String(localized: "Automatic (Picture Smoothing)", defaultValue: "Automatic", comment: "A choice of Picture Smoothing: Sill’s own")
        case .none: return String(localized: "None (Picture Smoothing)", defaultValue: "None", comment: "A choice of Picture Smoothing: no smoothing")
        case .low: return String(localized: "Low (Picture Smoothing)", defaultValue: "Low", comment: "A choice of Picture Smoothing: a little smoothing")
        case .medium: return String(localized: "Medium (Picture Smoothing)", defaultValue: "Medium", comment: "A choice of Picture Smoothing")
        case .high: return String(localized: "High (Picture Smoothing)", defaultValue: "High", comment: "A choice of Picture Smoothing: the most smoothing")
        }
    }

    static let title = String(localized: "Picture Smoothing")

    static let footnote = String(localized: "How the picture is scaled to fit. Automatic is how Sill has always drawn it. None keeps pixels sharp; Low, Medium and High smooth it more and use a little more battery.")

    var usesOwnRenderer: Bool { self != .automatic }

    enum Filter: Equatable {
        case nearest, bilinear, bicubic, lanczos
        /// The fragment shader's `mode`, in order of cost.
        var shaderMode: Int32 {
            switch self {
            case .nearest: return 0
            case .bilinear: return 1
            case .bicubic: return 2
            case .lanczos: return 3
            }
        }
    }

    var filter: Filter? {
        switch self {
        case .automatic: return nil
        case .none: return .nearest
        case .low: return .bilinear
        case .medium: return .bicubic
        case .high: return .lanczos
        }
    }

    /// True when VideoToolbox's status says the decompression session itself is gone or broken
    /// (iOS invalidates a hardware session in the background: kVTInvalidSessionErr = -12903,
    /// kVTVideoDecoderMalfunctionErr = -12911), so it must be made again from the format description.
    static func sessionBroken(_ status: Int32) -> Bool {
        status == -12903 || status == -12911
    }

    /// What becomes of a frame at Sill's renderer.
    enum Feed: Equatable {
        /// To the decoder there is.
        case decode
        /// Thrown away: the decoder is gone, and nothing but a keyframe can start a new one.
        case wait
        /// A keyframe with the decoder gone: a new one is made and starts at it, and the picture is back.
        case restart
    }

    /// iOS takes the decoder away while Sill is in the background, where the frames go on coming for a while with Stay
    /// Connected in the Background on. Made again at the next frame of any kind, as it was until 2026-12-21, a decoder was
    /// made for every frame, each failing in its turn; and back in front the first ones got frames that build on others
    /// they never had. So a new one starts at a keyframe alone, which the client asks the Mac for once Sill is back
    /// (KeyframeRecovery), and hears that the picture is back with it.
    static func feed(decoderGone: Bool, isKeyframe: Bool) -> Feed {
        guard decoderGone else { return .decode }
        return isKeyframe ? .restart : .wait
    }
}

extension PictureSmoothing.Filter {
    /// How far the filter reaches, in source pixels, when it does not shrink.
    var support: Double {
        switch self {
        case .nearest: return 0.5
        case .bilinear: return 1
        case .bicubic: return 2
        case .lanczos: return 3
        }
    }
}

extension PictureSmoothing {
    /// A filter's weight at a distance `x` from a sample, in source pixels: a tent (bilinear),
    /// Catmull-Rom (bicubic) and Lanczos-3, as StreamShader computes them.
    static func kernel(_ filter: Filter, _ x: Double) -> Double {
        let x = abs(x)
        switch filter {
        case .nearest: return x < 0.5 ? 1 : 0
        case .bilinear: return max(0, 1 - x)
        case .bicubic:
            if x < 1 { return 1.5 * x * x * x - 2.5 * x * x + 1 }
            if x < 2 { return -0.5 * x * x * x + 2.5 * x * x - 4 * x + 2 }
            return 0
        case .lanczos:
            guard x < 3 else { return 0 }
            guard x > 0 else { return 1 }
            let px = Double.pi * x
            return 3 * sin(px) * sin(px / 3) / (px * px)
        }
    }

    /// One row resampled to `n` pixels as one pass of the shader does it: the output pixel's centre
    /// in source pixels, then nearest takes the source pixel under it; the others weigh the source
    /// pixels within the filter's reach, widened by the shrink when the row gets shorter (so finer
    /// detail than the output averages out instead of aliasing), the edges clamped and the weights
    /// normalized. The reference the GPU check holds the shader to.
    static func resample(_ row: [Double], to n: Int, filter: Filter) -> [Double] {
        let m = row.count
        guard m > 0, n > 0 else { return [] }
        let scale = Double(n) / Double(m)
        return (0..<n).map { i in
            if filter == .nearest { return row[min(m - 1, Int((Double(i) + 0.5) / scale))] }
            let c = (Double(i) + 0.5) / scale - 0.5
            let s = min(scale, 1), r = filter.support / s
            var acc = 0.0, sum = 0.0
            var k = Int((c - r).rounded(.down)) + 1
            while Double(k) <= c + r {
                let w = kernel(filter, (Double(k) - c) * s)
                acc += row[min(m - 1, max(0, k))] * w
                sum += w
                k += 1
            }
            return sum == 0 ? row[min(m - 1, max(0, Int(c.rounded())))] : acc / sum
        }
    }
}

// MARK: - Which layer gets the frames

extension PictureSmoothing {
    /// Who is fed the stream's frames: the system's video layer (`system`), Sill's own renderer (`own`), or
    /// both. Never neither.
    struct Route: Equatable {
        var system: Bool
        var own: Bool
        static let systemOnly = Route(system: true, own: false)
        /// Whether the picture on screen is the system layer's. While Sill's renderer draws over it, fed or not, the
        /// layer's own count of the frames it showed and dropped (Stats for Nerds) says nothing of what is seen.
        var systemDraws: Bool { !own }
    }

    /// Automatic, or no Metal here (`metal`: the renderer could be made): the system's layer alone, today's
    /// path exactly. Otherwise Sill's renderer, and the system's layer too while Picture in Picture is offered
    /// (iOS takes the system layer's picture into Picture in Picture as Sill leaves, so it must have one) and
    /// the system's layer alone while Picture in Picture shows (Sill's own view is not on screen then).
    /// `hdr`: an HDR picture is the system layer's too, since Sill's renderer draws in 8 bits.
    static func route(_ level: PictureSmoothing, metal: Bool, pipOffered: Bool, pipActive: Bool, hdr: Bool = false) -> Route {
        guard level.usesOwnRenderer, metal, !hdr else { return .systemOnly }
        if pipActive { return .systemOnly }
        return Route(system: pipOffered, own: true)
    }

    /// What a change of route does with the picture on screen: the path that stops being fed keeps its last picture
    /// up until the one that starts has its first frame (the next keyframe, up to 2 s away for a still window), never
    /// black meanwhile. `keepSystem`: the system layer's picture stays (not flushed) until Sill's renderer has drawn;
    /// `keepOwn`: the renderer's layer stays, its last frame on it, until the system's layer shows one, and is cleared
    /// then. A path that goes on being fed, or was fed beside the other already (Picture in Picture offered), has its
    /// picture up anyway: nothing is kept for it.
    struct Handover: Equatable {
        var keepSystem: Bool
        var keepOwn: Bool
    }

    static func handover(from: Route, to: Route) -> Handover {
        Handover(keepSystem: from.system && !from.own && to.own && !to.system,
                 keepOwn: from.own && !from.system && to.system && !to.own)
    }
}

// MARK: - Where the renderer draws

extension PictureSmoothing {
    /// Where MetalStreamRenderer draws, for one layout of the picture (`plan`). The renderer's layer covers
    /// `layerFrame` (the view's own points, before the zoom scales the view); its drawable is `drawable`
    /// pixels, so that after the zoom one drawable pixel is one screen pixel; the whole picture lies at
    /// `picture` in the drawable's pixels (zoomed, it reaches past the drawable); the drawable's columns
    /// `x0..<x1` and rows `y0..<y1` are the part of it that shows. The first pass resamples across into an
    /// intermediate texture of `x1 - x0` columns and the source's rows; the second down into the drawable.
    struct Plan: Equatable {
        var layerFrame: CGRect
        var drawable: CGSize
        var picture: CGRect
        var x0: Int, x1: Int, y0: Int, y1: Int

        /// The first pass, across: its viewport in the intermediate texture, and the shader's `origin` and
        /// `size` (StreamShader.Params): an intermediate column `x` is the drawable's column `x0 + x`.
        func across(sourceRows: Int) -> (viewport: CGRect, origin: CGPoint, size: CGSize) {
            (CGRect(x: 0, y: 0, width: x1 - x0, height: sourceRows),
             CGPoint(x: picture.minX - CGFloat(x0), y: 0),
             CGSize(width: picture.width, height: CGFloat(sourceRows)))
        }

        /// The second pass, down, into the drawable: its viewport (the part of the picture that shows), and
        /// the shader's `origin` and `size`: down from the picture's top, across from the intermediate's
        /// first column.
        func down() -> (viewport: CGRect, origin: CGPoint, size: CGSize) {
            (CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0),
             CGPoint(x: CGFloat(x0), y: picture.minY),
             CGSize(width: CGFloat(x1 - x0), height: picture.height))
        }

        /// Where a pass's output pixel `i` (its centre `i + 0.5`) samples the source, in source pixels, as the
        /// shader computes it (`along / scale - 0.5`): a whole number at one for one, so nothing is blurred.
        static func sourceCentre(_ i: Int, origin: CGFloat, size: CGFloat, sourcePixels: Int) -> Double {
            (Double(i) + 0.5 - Double(origin)) / (Double(size) / Double(sourcePixels)) - 0.5
        }
    }

    /// The renderer's plan for a view of `bounds` points on a screen of `screenScale` pixels a point, the
    /// picture drawn at `videoRect` in it (PictureFit's rect, the view's points), and the zoom (StreamZoom: the
    /// view scaled by `zoomScale`, `visible` the part of the view that shows, in its points). Unzoomed the
    /// layer is the whole view and the picture's edges fall on whole pixels, so a picture as large as its
    /// pixels is drawn one for one. Zoomed, the layer is the part that shows and the drawable as many pixels
    /// as it takes on screen, so the filter scales the picture to its zoomed size (None stays crisp at 5×)
    /// instead of the zoom stretching a picture already scaled to the pane. Nil when nothing would show.
    static func plan(bounds: CGSize, screenScale: CGFloat, videoRect: CGRect, zoomScale: CGFloat,
                     visible: CGRect) -> Plan? {
        guard bounds.width > 0, bounds.height > 0, screenScale > 0, videoRect.width > 0, videoRect.height > 0 else {
            return nil
        }
        let zoomed = zoomScale > 1
        let whole = CGRect(origin: .zero, size: bounds)
        let frame = zoomed ? visible.intersection(whole) : whole
        guard !frame.isNull, frame.width > 0, frame.height > 0 else { return nil }
        let k = screenScale * (zoomed ? zoomScale : 1)
        let drawable = CGSize(width: (frame.width * k).rounded(), height: (frame.height * k).rounded())
        var picture = CGRect(x: (videoRect.minX - frame.minX) * k, y: (videoRect.minY - frame.minY) * k,
                             width: videoRect.width * k, height: videoRect.height * k)
        if !zoomed {
            let left = picture.minX.rounded(), top = picture.minY.rounded()
            picture = CGRect(x: left, y: top, width: picture.maxX.rounded() - left, height: picture.maxY.rounded() - top)
        }
        let x0 = max(0, Int(picture.minX.rounded(.down))), x1 = min(Int(drawable.width), Int(picture.maxX.rounded(.up)))
        let y0 = max(0, Int(picture.minY.rounded(.down))), y1 = min(Int(drawable.height), Int(picture.maxY.rounded(.up)))
        guard drawable.width > 0, drawable.height > 0, x1 > x0, y1 > y0 else { return nil }
        return Plan(layerFrame: frame, drawable: drawable, picture: picture, x0: x0, x1: x1, y0: y0, y1: y1)
    }
}
