import AppKit
import CoreVideo

/// The picture that `-SillHDRCompare` holds two drawings of side by side (Noah, 2026-12-24: "Show the same pattern through the
/// virtual desktop, line them up. They should be the same correct?"). The device has it as a frame of Sill's own encoder
/// (HDRTestFrames.compare, written by run.sh --write), and a Mac shows it on the Virtual Desktop with a program that compiles
/// this very file, so both sides draw the same numbers. PQ, in nits, on black:
/// - six bars right across the middle, 100, 203, 400, 1,000, 2,000 and 4,000 nits, each with its number at both ends;
/// - four squares of 203 nits (an HDR video's white), the two inner ones meeting at the middle, with the letters HDR in them at 2 and
///   5 times that white (400 and 1,000 nits).
/// Everything is the same left and right of the middle, so the two halves can be told apart by their light alone.
enum ComparePicture {
    static let width = 1920, height = 1200
    static let bars: [Double] = [100, 203, 400, 1000, 2000, 4000]
    static let white = 203.0, letters = [400.0, 1000.0]

    // Fractions of the picture, from its top left; the left half's, the right half's being the same from the right.
    static let squares: [(x: ClosedRange<Double>, letters: Int)] = [(0.04 ... 0.26, 0), (0.28 ... 0.50, 1)]
    static let squareY = 0.06 ... 0.50, barX = 0.15 ... 0.85
    static func barY(_ i: Int) -> ClosedRange<Double> { let top = 0.60 + 0.06 * Double(i); return top ... top + 0.048 }

    /// The picture's light in nits, row by row from the top.
    static func nits() -> [Float] {
        let w = CGFloat(width), h = CGFloat(height)
        let levels = [0, white, letters[0], letters[1]] + bars
        let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                          bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        c.setShouldAntialias(false)
        c.setFillColor(gray: 0, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        func grey(_ level: Int) -> CGColor { CGColor(gray: CGFloat(level * 20) / 255, alpha: 1) }
        func fill(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>, _ level: Int) {
            c.setFillColor(grey(level))
            // CoreGraphics counts up from the bottom; the bitmap's first row is its top.
            let r = CGRect(x: (w * x.lowerBound).rounded(), y: (h * (1 - y.upperBound)).rounded(), width: 0, height: 0)
            c.fill(CGRect(origin: r.origin, size: CGSize(width: (w * x.upperBound).rounded() - r.minX, height: (h * (1 - y.lowerBound)).rounded() - r.minY)))
        }
        /// A line of words with its middle at `at`, half the height of a capital above and below.
        func words(_ s: String, _ size: CGFloat, at: (x: Double, y: Double), _ level: Int) {
            let font = NSFont.systemFont(ofSize: size, weight: .heavy)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: font, .init(kCTForegroundColorAttributeName as String): grey(level)]))
            c.textPosition = CGPoint(x: w * at.x - CTLineGetTypographicBounds(line, nil, nil, nil) / 2, y: h * (1 - at.y) - font.capHeight / 2)
            CTLineDraw(line, c)
        }
        for mirrored in [false, true] {
            func side(_ x: ClosedRange<Double>) -> ClosedRange<Double> { mirrored ? 1 - x.upperBound ... 1 - x.lowerBound : x }
            func middle(_ x: ClosedRange<Double>) -> Double { (side(x).lowerBound + side(x).upperBound) / 2 }
            for s in squares {
                fill(side(s.x), squareY, 1)
                words("HDR", 170, at: (middle(s.x), (squareY.lowerBound + squareY.upperBound) / 2), 2 + s.letters)
                words("letters at \(s.letters == 0 ? 2 : 5)× this white", 26, at: (middle(s.x), squareY.upperBound + 0.035), 1)
            }
            for (i, nits) in bars.enumerated() {
                let y = barY(i)
                words("\(Int(nits)) nits", 30, at: (middle(0 ... barX.lowerBound), (y.lowerBound + y.upperBound) / 2), 1)
            }
        }
        for i in bars.indices { fill(barX, barY(i), 4 + i) }
        let mask = c.data!.assumingMemoryBound(to: UInt8.self), row = c.bytesPerRow
        return (0 ..< width * height).map { Float(levels[Int(mask[$0 / width * row + $0 % width]) / 20]) }
    }

    /// PQ's code, 0 to 1, of a light in nits, and the way back.
    static func code(_ nits: Double) -> Double {
        let y = pow(min(max(nits, 0), 10_000) / 10_000, 2610.0 / 16384)
        return pow((3424.0 / 4096 + 2413.0 / 128 * y) / (1 + 2392.0 / 128 * y), 2523.0 / 32)
    }
    static func nits(_ code: Double) -> Double {
        let p = pow(min(max(code, 0), 1), 32.0 / 2523)
        return 10_000 * pow(max(0, p - 3424.0 / 4096) / (2413.0 / 128 - 2392.0 / 128 * p), 16384.0 / 2610)
    }

    /// The picture as a PQ frame, 10 bits and video range, saying so.
    static func frame() -> CVPixelBuffer {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &made)
        let b = made!, light = nits()
        for (key, value) in [(kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_2020), (kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ),
                             (kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_2020)] { CVBufferSetAttachment(b, key, value, .shouldPropagate) }
        var codes: [Float: UInt16] = [:]
        for n in Set(light) { codes[n] = UInt16((64 + 876 * code(Double(n))).rounded()) << 6 }
        CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
        for y in 0 ..< height {
            let line = (CVPixelBufferGetBaseAddressOfPlane(b, 0)! + y * CVPixelBufferGetBytesPerRowOfPlane(b, 0)).assumingMemoryBound(to: UInt16.self)
            for x in 0 ..< width { line[x] = codes[light[y * width + x]]! }
        }
        for y in 0 ..< height / 2 {
            let line = (CVPixelBufferGetBaseAddressOfPlane(b, 1)! + y * CVPixelBufferGetBytesPerRowOfPlane(b, 1)).assumingMemoryBound(to: UInt16.self)
            for x in 0 ..< width { line[x] = 512 << 6 }
        }
        return b
    }

    /// The light of a 10-bit PQ frame of the picture at the middle of each bar on one side, of a square's corner and of the
    /// brightest of its letters, in nits: `half` 0 the left, 1 the right.
    static func read(_ b: CVPixelBuffer, half: Int) -> (bars: [Double], white: Double, letters: [Double]) {
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        // Shown whole in a screen of another shape, as `resizeAspect` does.
        let w = Double(CVPixelBufferGetWidthOfPlane(b, 0)), h = Double(CVPixelBufferGetHeightOfPlane(b, 0))
        let scale = min(w / Double(width), h / Double(height)), left = (w - Double(width) * scale) / 2, top = (h - Double(height) * scale) / 2
        func at(_ x: Double, _ y: Double) -> Double {
            let px = Int(left + (half == 0 ? x : 1 - x) * Double(width) * scale), py = Int(top + y * Double(height) * scale)
            let row = CVPixelBufferGetBaseAddressOfPlane(b, 0)! + min(Int(h) - 1, max(0, py)) * CVPixelBufferGetBytesPerRowOfPlane(b, 0)
            return nits((Double(row.assumingMemoryBound(to: UInt16.self)[min(Int(w) - 1, max(0, px))] >> 6) - 64) / 876)
        }
        let middles = bars.indices.map { (barY($0).lowerBound + barY($0).upperBound) / 2 }
        let brightest = squares.map { s in
            (0 ..< 80).flatMap { i in (0 ..< 40).map { j in at(s.x.lowerBound + 0.22 * Double(i) / 80, 0.18 + 0.2 * Double(j) / 40) } }.max()!
        }
        return (middles.map { at(0.35, $0) }, at(squares[0].x.lowerBound + 0.01, squareY.lowerBound + 0.02), brightest)
    }
}
