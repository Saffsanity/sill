// What a real HDR screen of a Mac gives Sill (the HDR trial's "like for like", 2026-12-23; HDRPolicy). For a person at a Mac that
// has one: a MacBook Pro's or MacBook Air's own, or a monitor with High Dynamic Range on in System Settings › Displays.
//
//   swiftc -O Scripts/hdr-screen.swift -o hdr-screen && ./hdr-screen go
//
// 1. Lists the screens and how many times ordinary white macOS says each goes to: what Sill tells an HDR screen by (1.20 or more).
// 2. On the one that goes highest, a small strip of greys for some seconds (ordinary white, 2, 4, 8 and 16 times white), captured
//    as Sill captures a screen and a window, in PQ and HLG, beside macOS's other way (`hdrLocalDisplay`). Only the strip is
//    captured, nothing of what is around it; nothing is saved or sent. It says where ordinary white came out: Sill counts on 100
//    nits in PQ and 0.75 in HLG, as on its own display. Another number means the device would show that Mac's white too bright or
//    too dark, and Sill has to allow for it.
// 3. For a minute, says each change of those numbers as it comes: turn High Dynamic Range off and on, move the brightness, turn on
//    Low Power Mode, close the lid beside a monitor.
// Needs macOS 15, Apple silicon and Screen Recording for the terminal. `./hdr-screen list` does 1 alone, and captures nothing.
import AppKit
import CoreMedia
import QuartzCore
import ScreenCaptureKit

setvbuf(stdout, nil, _IOLBF, 0)
let word = CommandLine.arguments.dropFirst().first
guard word == "go" || word == "list" else {
    print("usage: hdr-screen list | go     (go shows a strip of greys on the HDR screen, captures that strip alone, then watches for a minute)")
    exit(64)
}

@MainActor func number(_ s: NSScreen) -> CGDirectDisplayID { s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0 }
@MainActor func said(_ s: NSScreen) -> String {
    String(format: "%@: %.2f times white at most, %.2f now, reference %.2f, %@, %d bits", s.localizedName, s.maximumPotentialExtendedDynamicRangeColorComponentValue,
           s.maximumExtendedDynamicRangeColorComponentValue, s.maximumReferenceExtendedDynamicRangeColorComponentValue, s.canRepresent(.p3) ? "P3" : "not P3", s.depth.bitsPerSample)
}

let bright = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
let steps: [CGFloat] = [1, 2, 4, 8, 16, 0.18]
let strip = NSSize(width: 720, height: 90)

@MainActor func show(on s: NSScreen) -> NSWindow {
    let f = NSRect(x: (s.frame.midX - strip.width / 2).rounded(), y: (s.frame.midY - strip.height / 2).rounded(), width: strip.width, height: strip.height)
    let win = NSWindow(contentRect: f, styleMask: [.borderless], backing: .buffered, defer: false)
    win.isReleasedWhenClosed = false; win.level = .floating
    win.colorSpace = NSColorSpace(cgColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!)
    let view = NSView(frame: NSRect(origin: .zero, size: strip)); view.wantsLayer = true
    if #available(macOS 26, *) { view.layer?.preferredDynamicRange = .high } else { view.layer?.wantsExtendedDynamicRangeContent = true }
    win.contentView = view
    let w = strip.width / CGFloat(steps.count)
    for (i, t) in steps.enumerated() {
        let l = CALayer(); l.frame = CGRect(x: w * CGFloat(i), y: 0, width: w, height: strip.height)
        // The first is an ordinary app's white, in ordinary colours; the others go over it.
        l.backgroundColor = t == 1 ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) : CGColor(colorSpace: bright, components: [t, t, t, 1])!
        if #available(macOS 26, *) { l.preferredDynamicRange = .high } else { l.wantsExtendedDynamicRangeContent = true }
        view.layer?.addSublayer(l)
    }
    win.setFrame(f, display: true); win.orderFrontRegardless()
    return win
}

final class LastFrame: NSObject, SCStreamOutput, @unchecked Sendable {
    private let lock = NSLock(); private var frame: CVPixelBuffer?
    func stream(_ s: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let a = (CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              (a[.status] as? Int) == SCFrameStatus.complete.rawValue, let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        lock.lock(); frame = pb; lock.unlock()
    }
    func take() -> CVPixelBuffer? { lock.lock(); defer { lock.unlock() }; return frame }
}

/// A code, 0 to 1, in nits (PQ), or in times white with white at 0.75 (HLG on a screen of 1000 nits).
func nits(_ code: Double) -> Double {
    let p = pow(max(0, min(1, code)), 32.0 / 2523)
    return 10_000 * pow(max(0, p - 3424.0 / 4096) / (2413.0 / 128 - 2392.0 / 128 * p), 16384.0 / 2610)
}
func timesWhite(_ code: Double) -> Double {
    func scene(_ e: Double) -> Double { e <= 0.5 ? e * e / 3 : (exp((e - 0.55991073) / 0.17883277) + 0.28466892) / 12 }
    return pow(scene(code) / scene(0.75), 1.2)
}

@available(macOS 15.0, *)
func capture(_ filter: SCContentFilter, crop: CGRect?, scale: CGFloat, pq: Bool, canonical: Bool) async throws -> [Double]? {
    let c = SCStreamConfiguration(preset: canonical ? .captureHDRStreamCanonicalDisplay : .captureHDRStreamLocalDisplay)
    c.pixelFormat = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
    c.colorSpaceName = pq ? CGColorSpace.itur_2100_PQ : CGColorSpace.itur_2100_HLG
    c.colorMatrix = kCVImageBufferYCbCrMatrix_ITU_R_2020
    c.width = Int(strip.width * scale); c.height = Int(strip.height * scale); c.showsCursor = false; c.queueDepth = 5
    if let crop { c.sourceRect = crop }
    let sink = LastFrame(), stream = SCStream(filter: filter, configuration: c, delegate: nil)
    try stream.addStreamOutput(sink, type: .screen, sampleHandlerQueue: DispatchQueue(label: "hdr-screen.capture"))
    try await stream.startCapture()
    for _ in 0 ..< 40 where sink.take() == nil { try? await Task.sleep(nanoseconds: 50_000_000) }
    try? await Task.sleep(nanoseconds: 300_000_000)
    try? await stream.stopCapture()
    guard let pb = sink.take(), CVPixelBufferGetPixelFormatType(pb) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange else { return nil }
    CVPixelBufferLockBaseAddress(pb, .readOnly); defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    guard let l = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return nil }
    let w = CVPixelBufferGetWidth(pb), row = l + CVPixelBufferGetHeight(pb) / 2 * CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
    return steps.indices.map { i in
        (Double(row.loadUnaligned(fromByteOffset: 2 * ((2 * i + 1) * w / (2 * steps.count)), as: UInt16.self) >> 6) - 64) / 876
    }
}

@available(macOS 15.0, *) @MainActor
func measure(on s: NSScreen) async {
    let win = show(on: s)
    defer { win.close() }
    try? await Task.sleep(nanoseconds: 3_000_000_000)      // a screen takes a moment to go brighter
    print("with the strip up: \(said(s))")
    do {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let d = content.displays.first(where: { $0.displayID == number(s) }),
              let me = content.windows.first(where: { $0.windowID == CGWindowID(win.windowNumber) }) else { print("ScreenCaptureKit does not list the screen or the strip"); return }
        // The strip alone, in the screen's own points from its top left; and no other window even inside it.
        let crop = CGRect(x: win.frame.minX - s.frame.minX, y: s.frame.maxY - win.frame.maxY, width: strip.width, height: strip.height)
        print("sent, times white:        " + steps.map { String(format: "%8.2f", $0) }.joined())
        for (name, filter, at) in [("screen", SCContentFilter(display: d, including: [me]), Optional(crop)), ("window", SCContentFilter(desktopIndependentWindow: me), nil)] {
            for canonical in [true, false] { for pq in [true, false] {
                let way = "\(name), \(canonical ? "as Sill" : "local  "), \(pq ? "PQ " : "HLG")"
                guard let codes = try await capture(filter, crop: at, scale: s.backingScaleFactor, pq: pq, canonical: canonical) else { print("\(way): no frame"); continue }
                print("\(way): " + codes.map { String(format: pq ? "%8.1f" : "%8.3f", pq ? nits($0) : $0) }.joined() + (pq ? "  nits" : "  (times white with white at 0.75: " + codes.map { String(format: "%.2f", timesWhite($0)) }.joined(separator: " ") + ")"))
                if canonical {
                    let white = pq ? nits(codes[0]) / 100 : timesWhite(codes[0])
                    print(String(format: "  RESULT %@ %@: ordinary white is %.2f of where Sill takes it to be: %@", name, pq ? "PQ" : "HLG", white, abs(white - 1) < 0.03 ? "right" : "Sill has to allow for it"))
                }
            } }
        }
    } catch { print("the capture: \(error.localizedDescription)") }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
Task { @MainActor in
    print("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
    for s in NSScreen.screens { print("  \(said(s)): \(s.maximumPotentialExtendedDynamicRangeColorComponentValue >= 1.2 ? "HDR to Sill" : "an ordinary screen to Sill")") }
    if word == "list" { exit(0) }
    let best = NSScreen.screens.max { $0.maximumPotentialExtendedDynamicRangeColorComponentValue < $1.maximumPotentialExtendedDynamicRangeColorComponentValue }
    if let best, best.maximumPotentialExtendedDynamicRangeColorComponentValue >= 1.2 {
        if #available(macOS 15.0, *) { await measure(on: best) } else { print("macOS 15 or later captures HDR: nothing measured") }
    } else { print("No HDR screen here now, so nothing was captured. Turn on High Dynamic Range for one in System Settings › Displays.") }
    print("\nwatching for a minute: High Dynamic Range off and on, the brightness, Low Power Mode, the lid")
    var last: [String] = []; let start = Date()
    while Date().timeIntervalSince(start) < 60 {
        let now = NSScreen.screens.map(said)
        if now != last { print(String(format: "%5.1f s  ", Date().timeIntervalSince(start)) + now.joined(separator: " | ")); last = now }
        try? await Task.sleep(nanoseconds: 250_000_000)
    }
    print("done")
    exit(0)
}
app.run()
