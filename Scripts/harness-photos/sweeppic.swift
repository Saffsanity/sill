// The sweep's pictures (sweep.py): reads one JSON object a line, writes one a line, in the same order, until its input
// ends. Each names a photo and says what to do with it: turn it back, cut out the fake screen, write it small, compare it
// with the baseline's small one, read its words. Nothing here knows Sill: the rules about what is wrong are sweep.py's.
//
//   swiftc -O sweeppic.swift -o sweeppic
//   {"photo":P, "small":OUT.png, "points":[w,h], "perPoint":1.5, "turned":false, "crop":[x,y,w,h] in pixels of the photo as
//    it reads upright, "before":OLD.png, "difference":OUT.png, "ignore":[[x,y,w,h]…] in points, "tolerance":24, "read":true}
//
// What changed (`changed`): a pixel counts when no pixel within one of it in the other picture is within the tolerance on
// every channel, looked at both ways, so an edge drawn half a pixel over or smoothed otherwise is the same; and a place
// counts when `least` such pixels lie in one square of `cell`, so a few stray ones are no change.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

struct Bitmap {
    let width: Int, height: Int
    var bytes: [UInt8]
    subscript(x: Int, y: Int, c: Int) -> Int { Int(bytes[(y * width + x) * 4 + c]) }
}

struct Failure: Error { let text: String }

func load(_ path: String) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure(text: "cannot read \(path)") }
    return image
}

func context(_ w: Int, _ h: Int, _ data: UnsafeMutableRawPointer? = nil) throws -> CGContext {
    guard w > 0, h > 0, let c = CGContext(data: data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Failure(text: "no bitmap of \(w)x\(h)") }
    c.interpolationQuality = .high
    return c
}

func bitmap(_ image: CGImage, _ w: Int, _ h: Int) throws -> Bitmap {
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    try bytes.withUnsafeMutableBytes { try context(w, h, $0.baseAddress).draw(image, in: CGRect(x: 0, y: 0, width: w, height: h)) }
    return Bitmap(width: w, height: h, bytes: bytes)
}

func write(_ image: CGImage, _ path: String) throws {
    guard let to = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw Failure(text: "cannot make \(path)") }
    CGImageDestinationAddImage(to, image, nil)
    if !CGImageDestinationFinalize(to) { throw Failure(text: "cannot write \(path)") }
}

/// A photo of a screen the harness drew a quarter turn round (clockwise), turned back: what `sips -r 270` does.
func turnedBack(_ image: CGImage) throws -> CGImage {
    let c = try context(image.height, image.width)
    c.translateBy(x: CGFloat(image.height), y: 0)
    c.rotate(by: .pi / 2)
    c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return c.makeImage()!
}

// MARK: What changed

let cell = 16, least = 8

/// Whether some pixel of `other` within one of (x, y) is what `one` has there, to the tolerance on every channel.
@inline(__always) func near(_ one: Bitmap, _ other: Bitmap, _ x: Int, _ y: Int, _ tolerance: Int) -> Bool {
    for v in max(0, y - 1)...min(one.height - 1, y + 1) {
        for u in max(0, x - 1)...min(one.width - 1, x + 1)
        where abs(one[x, y, 0] - other[u, v, 0]) <= tolerance && abs(one[x, y, 1] - other[u, v, 1]) <= tolerance
            && abs(one[x, y, 2] - other[u, v, 2]) <= tolerance { return true }
    }
    return false
}

/// The pixels that changed, in the squares that have enough of them; `ignore` in pixels.
func changed(_ a: Bitmap, _ b: Bitmap, ignore: [CGRect], tolerance: Int) -> [Bool] {
    var marks = [Bool](repeating: false, count: a.width * a.height)
    var counts: [Int: Int] = [:]
    let across = a.width / cell + 1
    for y in 0..<a.height {
        for x in 0..<a.width {
            if a[x, y, 0] == b[x, y, 0] && a[x, y, 1] == b[x, y, 1] && a[x, y, 2] == b[x, y, 2] { continue }
            if ignore.contains(where: { $0.contains(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)) }) { continue }
            if near(a, b, x, y, tolerance) && near(b, a, x, y, tolerance) { continue }
            marks[y * a.width + x] = true
            counts[y / cell * across + x / cell, default: 0] += 1
        }
    }
    for y in 0..<a.height { for x in 0..<a.width where marks[y * a.width + x] {
        if counts[y / cell * across + x / cell]! < least { marks[y * a.width + x] = false }
    } }
    return marks
}

/// The new picture dimmed, what changed in red, a box round it all.
func marked(_ b: Bitmap, _ marks: [Bool], _ box: CGRect) throws -> CGImage {
    var out = b
    for i in 0..<marks.count {
        if marks[i] { out.bytes[i * 4] = 255; out.bytes[i * 4 + 1] = 40; out.bytes[i * 4 + 2] = 40 }
        else { for c in 0..<3 { out.bytes[i * 4 + c] = UInt8(Int(out.bytes[i * 4 + c]) * 2 / 5) } }
        out.bytes[i * 4 + 3] = 255
    }
    return try out.bytes.withUnsafeMutableBytes { raw in
        let c = try context(b.width, b.height, raw.baseAddress)
        c.setStrokeColor(CGColor(red: 1, green: 0.8, blue: 0, alpha: 1))
        c.setLineWidth(3)
        c.stroke(CGRect(x: box.minX, y: Double(b.height) - box.maxY, width: box.width, height: box.height).insetBy(dx: -4, dy: -4))
        return c.makeImage()!
    }
}

/// The share of the picture that is its commonest colour (to 4 of 256 on each channel).
func commonest(_ b: Bitmap) -> Double {
    var counts: [Int: Int] = [:]
    var i = 0
    while i < b.bytes.count { counts[Int(b.bytes[i] >> 2) << 12 | Int(b.bytes[i + 1] >> 2) << 6 | Int(b.bytes[i + 2] >> 2), default: 0] += 1; i += 4 }
    return Double(counts.values.max() ?? 0) / Double(max(1, b.width * b.height))
}

// MARK: Its words

func words(_ image: CGImage, _ points: CGSize, onCPU: Bool = false) throws -> [[String: Any]] {
    let request = VNRecognizeTextRequest()
    if onCPU, let devices = try? request.supportedComputeStageDevices {
        for (stage, able) in devices {
            if let cpu = able.first(where: { if case .cpu = $0 { return true } else { return false } }) { request.setComputeDevice(cpu, for: stage) }
        }
    }
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    request.minimumTextHeight = 0
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { line in
        guard let best = line.topCandidates(1).first else { return nil }
        let r = line.boundingBox
        let frame = [r.minX * points.width, (1 - r.maxY) * points.height, r.width * points.width, r.height * points.height]
        return ["text": best.string, "frame": frame.map { ($0 * 10).rounded() / 10 }]
    }
}

func rect(_ v: Any?) -> CGRect? {
    guard let n = v as? [Double], n.count == 4 else { return nil }
    return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
}

func answer(_ ask: [String: Any]) throws -> [String: Any] {
    guard let photo = ask["photo"] as? String, let small = ask["small"] as? String, let size = ask["points"] as? [Double], size.count == 2
    else { throw Failure(text: "no photo, small or points") }
    var image = try load(photo)
    if ask["turned"] as? Bool == true { image = try turnedBack(image) }
    if let r = rect(ask["crop"]) {
        guard let cut = image.cropping(to: r.integral) else { throw Failure(text: "nothing at \(r)") }
        image = cut
    }
    let scale = ask["perPoint"] as? Double ?? 1.5
    let new = try bitmap(image, Int((size[0] * scale).rounded()), Int((size[1] * scale).rounded()))
    var copy = new
    try write(try copy.bytes.withUnsafeMutableBytes { try context(new.width, new.height, $0.baseAddress).makeImage()! }, small)
    var out: [String: Any] = ["commonest": commonest(new)]
    if ask["read"] as? Bool == true {
        // The Neural Engine refuses now and then on a busy Mac: then on the processor. No words are no reason to lose the photo.
        let points = CGSize(width: size[0], height: size[1])
        do { out["words"] = try (try? words(image, points)) ?? words(image, points, onCPU: true) } catch { out["unread"] = "\(error)" }
    }
    if let path = ask["before"] as? String {
        let image = try load(path)
        guard image.width == new.width, image.height == new.height else { out["otherSize"] = [image.width, image.height]; return out }
        let old = try bitmap(image, image.width, image.height)
        let ignore = (ask["ignore"] as? [[Double]] ?? []).compactMap(rect).map { $0.applying(CGAffineTransform(scaleX: scale, y: scale)) }
        let marks = changed(old, new, ignore: ignore, tolerance: ask["tolerance"] as? Int ?? 24)
        let count = marks.lazy.filter { $0 }.count
        out["changedPixels"] = count
        out["pixels"] = marks.count
        if count > 0 {
            var (l, t, r, b) = (Int.max, Int.max, 0, 0)
            for y in 0..<new.height { for x in 0..<new.width where marks[y * new.width + x] { l = min(l, x); r = max(r, x + 1); t = min(t, y); b = max(b, y + 1) } }
            let box = CGRect(x: l, y: t, width: r - l, height: b - t)
            out["box"] = [l, t, r - l, b - t].map { (Double($0) / scale * 10).rounded() / 10 }
            if let path = ask["difference"] as? String { try write(try marked(new, marks, box), path) }
        }
    }
    return out
}

while let line = readLine() {
    guard !line.isEmpty else { continue }
    var out: [String: Any]
    do {
        guard let ask = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { throw Failure(text: "not an object") }
        out = try autoreleasepool { try answer(ask) }
    } catch let e as Failure { out = ["error": e.text] } catch { out = ["error": "\(error)"] }
    print(String(data: try! JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]), encoding: .utf8)!)
    fflush(stdout)
}
