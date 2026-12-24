import CoreGraphics
import Foundation

/// The HDR test's steps, its picture and what its readings mean (`-SillHDRTest 1`, HDRTest.swift; Noah, 2026-12-23: "I can't
/// see the HDR in the right square"). Two parts. First each picture alone, from a screen with no room left, with the most room iOS
/// says the screen has. Then all of them at once, beside a plain one, for a person to tap those that shine: iOS's number has never
/// been seen to move on that iPhone, in Sill's pictures or in iOS's own, so nothing is concluded from it alone.
/// Pure: no UIKit (Tests/checks/hdr, Scripts/hdr-check).
enum HDRTestPlan {
    enum Step: Int, CaseIterable {
        case bare, sill, stream, streamHLG, timed, own, metal, file, player

        var name: String {
            switch self {
            case .bare: return "Sill's frames in iOS's video layer"
            case .sill: return "Sill's picture, PQ"
            case .stream: return "Sill's picture in the stream's screen"
            case .streamHLG: return "Sill's picture, HLG"
            case .timed: return "Sill's frames, each with its time"
            case .own: return "An HDR image"
            case .metal: return "Light drawn straight to the screen"
            case .file: return "A video file's frames in iOS's video layer"
            case .player: return "A video file in iOS's video player"
            }
        }

        /// Nothing of Sill's is in it: made and shown as Apple documents it.
        var isReference: Bool { rawValue >= Step.own.rawValue }
    }

    /// The boxes of the second part, by their numbers from 1; nil is the plain one, white at its brightest, which can't shine.
    static let boxes: [Step?] = [.stream, .sill, .streamHLG, .bare, .timed, nil, .own, .metal, .file, .player]

    /// Seconds a picture shows alone, how long it goes on once the screen has room, and how long the screen is waited for to lose it.
    static let shows = 3.0, afterRoom = 1.0, rests = 2.8, leastRest = 0.5
    /// Pictures a second, in both parts.
    static let rate = 20.0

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
        "\(step.name): iOS says \(times(r.most))× white" + (r.tells ? "" : " (\(times(r.before))× was there before)")
    }

    static func times(_ v: Double) -> String { String(format: "%.1f", v) }

    /// The boxes a person tapped, by number.
    static func seen(_ tapped: Set<Int>) -> String {
        tapped.isEmpty ? "Shining boxes: none" : "Shining boxes: " + tapped.sorted().map(String.init).joined(separator: ", ")
    }

    /// What the taps and the readings say together, for a person and for whoever looks at the screenshot. `tapped`: the boxes'
    /// numbers; `most`: the most room iOS said the screen had while the boxes showed. What a person sees goes before iOS's number.
    static func verdict(_ r: [Step: Reading], tapped: Set<Int>, most: Double, lowPower: Bool) -> String {
        guard Step.allCases.allSatisfy({ r[$0] != nil }) else { return "Not finished." }
        let plain = boxes.firstIndex(of: nil)! + 1
        if tapped.contains(plain) { return "Unclear: box \(plain) is plain white and can't shine. Run it again, the brightness at the middle." }
        let shone = Set(tapped.compactMap { boxes.indices.contains($0 - 1) ? boxes[$0 - 1] : nil })
        let moved = most >= given || r.values.contains(where: \.got)
        func saw(_ s: Step) -> Bool { shone.contains(s) }
        let number = moved || shone.isEmpty ? "" : " iOS's number is wrong here: it says 1× while HDR shows."
        if shone.isEmpty {
            if moved { return "iOS says the screen has room, and nothing shone. Run it again, the brightness at the middle." }
            return lowPower ? "Nothing gets room over white, iOS's own video neither: Low Power Mode is on."
                : "Nothing gets room over white in Sill's app, iOS's own video neither. If HDR shines in another app now, it is something of this app as a whole, or this test: not proven to be the iPhone."
        }
        if !shone.contains(where: \.isReference) { return "Sill's picture shines and no reference does: the references are broken, not Sill." + number }
        if !shone.contains(where: { !$0.isReference }) {
            return "HDR works in Sill's app, and Sill's frames get none, whatever shows them: the frames." + number
        }
        if !saw(.bare), !saw(.sill), !saw(.stream), saw(.timed) { return "Sill's frames shine only with a time on each: that is what is missing." + number }
        if !saw(.sill), saw(.bare) { return "Sill's frames shine in iOS's layer and not in Sill's picture view: the view is in the way." + number }
        if saw(.sill), !saw(.stream) { return "Sill's picture shines alone and not in the stream's screen: something round it is in the way." + number }
        if saw(.sill) != saw(.streamHLG) { return "One curve shines and the other does not: \(saw(.sill) ? "HLG" : "PQ") gets none." + number }
        return "Sill's picture shows HDR on this iPhone. What was missing is in what the Mac sent." + number
    }

    /// How a code (0 to 1) of each curve is made from times ordinary white: white at PQ's 100 nits and HLG's 75 in 100, as the Mac's
    /// HDRPolicy.code; HDRPicture.timesWhite is the way back.
    static func pq(_ times: Double) -> Double {
        let y = pow(max(0, times) * 100 / 10_000, 2610.0 / 16384)
        return pow((3424.0 / 4096 + 2413.0 / 128 * y) / (1 + 2392.0 / 128 * y), 2523.0 / 32)
    }
    static func hlg(_ times: Double) -> Double {
        let white = (exp((0.75 - 0.55991073) / 0.17883277) + 0.28466892) / 12
        let e = min(1, white * pow(max(0, times), 1 / 1.2))
        return e <= 1.0 / 12 ? (3 * e).squareRoot() : 0.17883277 * log(12 * e - 0.28466892) + 0.55991073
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
