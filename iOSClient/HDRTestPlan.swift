import CoreGraphics
import Foundation

/// The HDR test's steps, its picture and what its readings mean (`-SillHDRTest 1`, HDRTest.swift; Noah, 2026-12-23: "I can't
/// see the HDR in the right square"). iOS gives a screen room over white for the whole screen at once, so the pictures show one
/// after another, each from a screen without any; iOS's own comes last, so that its room helps no other. Pure: no UIKit
/// (Tests/checks/hdr, Scripts/hdr-check).
enum HDRTestPlan {
    enum Step: Int, CaseIterable {
        case before, bare, sill, stream, streamHLG, own

        var name: String {
            switch self {
            case .before: return "Sill's picture, as in the build before"
            case .bare: return "iOS's video layer, nothing asked"
            case .sill: return "Sill's picture, as now"
            case .stream: return "Sill's picture in the stream's screen"
            case .streamHLG: return "The same in HLG"
            case .own: return "iOS's own HDR picture"
            }
        }
    }

    /// Seconds a picture shows, and at most how long the screen is waited for to lose its room again between two.
    static let shows = 4.0, rests = 5.0, leastRest = 1.0

    /// How many times white a screen goes to for a step to count as given room: over what a reading of none may differ by.
    static let given = 1.1

    struct Reading: Equatable {
        /// Before the picture came, and the most while it showed.
        var before: Double, most: Double
        /// Room that was there already says nothing of this picture.
        var tells: Bool { before < HDRTestPlan.given }
        var got: Bool { most >= HDRTestPlan.given }
    }

    static func line(_ step: Step, _ r: Reading) -> String {
        "\(step.name): \(r.got ? "up to \(times(r.most))× white" : "NO ROOM")" + (r.tells ? "" : " (\(times(r.before))× was there before)")
    }

    static func times(_ v: Double) -> String { String(format: "%.1f", v) }

    /// What the readings say together, for a person and for whoever looks at the screenshot.
    static func verdict(_ r: [Step: Reading], lowPower: Bool) -> String {
        guard Step.allCases.allSatisfy({ r[$0] != nil }) else { return "Not finished." }
        guard r.values.allSatisfy(\.tells) else { return "Unclear: room was left from one picture to the next. Run it again." }
        func got(_ s: Step) -> Bool { r[s]?.got == true }
        if !Step.allCases.contains(where: got) {
            return lowPower ? "The iPhone gives no picture room over white, not even iOS's own: Low Power Mode is on."
                : "The iPhone gives no picture room over white, not even iOS's own. Not Sill: its brightness, heat or a display setting."
        }
        if !got(.own) { return "Unclear: a video got room and iOS's own picture did not." }
        if !got(.bare), !got(.sill) { return "The iPhone can, but gives none to Sill's frames, whatever shows them: the frames." }
        if !got(.sill) { return "The iPhone can, and iOS's video layer gets it: Sill's picture view is in the way." }
        if !got(.stream), !got(.streamHLG) { return "Sill's picture gets it alone, and not in the stream's screen: something round it is in the way." }
        if !got(.stream) || !got(.streamHLG) { return "One curve gets it and the other does not: \(got(.stream) ? "HLG" : "PQ") gets none." }
        if !got(.before) { return "It was how Sill asked for it: the build before gets none, this one does." }
        return "Everything gets room here, the build before too: what is different is in the Mac's stream."
    }

    // MARK: The picture

    /// The letters' light, and the ground's; the square is ordinary white, 1.
    static let letters = 4.0, ground = 0.02

    /// Fractions of the width, halfway down: inside the H's left bar, and in the white left of it.
    static let inLetter = 0.311, besideLetter = 0.22

    /// How many times ordinary white each pixel is, row by row from the top: a white square on dark grey with HDR in it.
    static func picture(width: Int, height: Int) -> [Double] {
        var mask = [UInt8](repeating: 0, count: width * height)
        let w = CGFloat(width), h = CGFloat(height)
        mask.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            c.setFillColor(gray: 0.5, alpha: 1)
            c.fill(CGRect(x: w * 0.2, y: h * 0.1, width: w * 0.6, height: h * 0.8))
            c.setFillColor(gray: 1, alpha: 1)
            // H, D and R as bars, so the picture is the same wherever it is drawn: no font.
            let top = h * 0.7, bottom = h * 0.3, tall = top - bottom, bar = w * 0.03
            func box(_ x: CGFloat, _ y: CGFloat, _ bw: CGFloat, _ bh: CGFloat) { c.fill(CGRect(x: w * x, y: y, width: bw, height: bh)) }
            box(0.296, bottom, bar, tall); box(0.376, bottom, bar, tall); box(0.296, bottom + tall / 2 - bar / 2, w * 0.11, bar)
            box(0.446, bottom, bar, tall); box(0.526, bottom + bar, bar, tall - 2 * bar); box(0.446, bottom, w * 0.09, bar); box(0.446, top - bar, w * 0.09, bar)
            box(0.596, bottom, bar, tall); box(0.676, bottom + tall / 2, bar, tall / 2 - bar); box(0.596, top - bar, w * 0.09, bar)
            box(0.596, bottom + tall / 2 - bar / 2, w * 0.09, bar); box(0.666, bottom, bar, tall / 2)
        }
        return mask.map { $0 > 192 ? letters : $0 > 64 ? 1 : ground }
    }
}
