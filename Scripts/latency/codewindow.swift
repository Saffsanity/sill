import AppKit
import QuartzCore

// The Mac's half of the latency test (docs/latency-plan.md): a small window that draws this Mac's clock, at every refresh of the
// display it is on, as black and white squares the device reads back (iOSClient/LatencyCode.swift), with the same time in
// digits under them for a camera. A click inside it turns the band under the squares and counts in the code, so a tap on the device can be
// timed there and back. Not part of Sill.app: a tool to start by hand. It posts no event, captures nothing, makes no display,
// asks for no permission and never comes to the front: it only draws, and hears clicks in its own window.
//
// usage: codewindow [--display NAME|ID | --main] [--at X,Y] [--side POINTS] [--seconds N]
//        codewindow --list                       the displays there are
//        codewindow --png FILE [--size WxH]      one picture of the window as a file, and no window (for tests)
//   --display   part of a display's name, or its number (without it: a display of Sill's own, and no other)
//   --main      the main display, for the check with a camera
//   --at        its top left corner in points from the display's (the middle)
//   --side      a square's side in points (24)
//   --seconds   how long it stays (900); Ctrl-C ends it sooner
// Every five seconds it says how many times a second it drew, and the clicks it had.

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func value(_ name: String) -> String? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
if args.contains("--help") || args.contains("-h") { print("usage: codewindow [--display NAME|ID | --main] [--at X,Y] [--side POINTS] [--seconds N] | --list | --png FILE [--size WxH]"); exit(0) }
let side = max(8, value("--side").flatMap(Double.init) ?? 24)

/// The squares as an image of one pixel each, with the white round them.
func image(_ r: LatencyCode.Reading) -> CGImage {
    let width = LatencyCode.columns + 2, height = LatencyCode.rows + 2
    var pixels = [UInt8](repeating: 255, count: width * height)
    for (y, row) in LatencyCode.squares(r).enumerated() { for (x, black) in row.enumerated() where black { pixels[(y + 1) * width + x + 1] = 0 } }
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                   bitmapInfo: CGBitmapInfo(rawValue: 0), provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}

if let file = value("--png") {
    let size = (value("--size") ?? "1402x850").split(separator: "x").compactMap { Int($0) }
    guard size.count == 2, let context = CGContext(data: nil, width: size[0], height: size[1], bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { print("--size WxH"); exit(2) }
    context.setFillColor(CGColor(red: 0.2, green: 0.35, blue: 0.5, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: size[0], height: size[1]))
    let r = LatencyCode.reading(at: Date().timeIntervalSince1970, taps: 0, tapAge: nil, toRefresh: 0.004), code = image(r)
    context.interpolationQuality = .none
    let w = Double(code.width) * side, h = Double(code.height) * side
    context.draw(code, in: CGRect(x: ((Double(size[0]) - w) / 2).rounded(), y: ((Double(size[1]) - h) / 2).rounded(), width: w, height: h))
    guard let made = context.makeImage(), let data = NSBitmapImageRep(cgImage: made).representation(using: .png, properties: [:]) else { exit(1) }
    try data.write(to: URL(fileURLWithPath: file))
    print("\(file): time \(r.time)")
    exit(0)
}

func number(_ s: NSScreen) -> CGDirectDisplayID { s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0 }
func words(_ s: NSScreen) -> String { "\(number(s))  \(s.localizedName), \(Int(s.frame.width))×\(Int(s.frame.height)) points, \(s.maximumFramesPerSecond) Hz" + (s == NSScreen.screens.first ? " (main)" : "") }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if args.contains("--list") { NSScreen.screens.forEach { print(words($0)) }; exit(0) }
/// Sill's own displays, by its maker's number and names (SillDisplayRole), unless another is asked for.
let screen: NSScreen? = {
    if args.contains("--main") { return NSScreen.screens.first }
    if let asked = value("--display") { return NSScreen.screens.first { String(number($0)) == asked } ?? NSScreen.screens.first { $0.localizedName.localizedCaseInsensitiveContains(asked) } }
    let own = NSScreen.screens.filter { CGDisplayVendorNumber(number($0)) == 0x5111 || $0.localizedName.hasPrefix("Sill") }
    return own.first { $0.localizedName.contains("Desktop") } ?? own.first
}()
guard let screen else {
    print("codewindow: " + (value("--display").map { "no display called \($0)" } ?? "Sill has no display of its own now: pick Virtual on the device first, or say --display") + ". There are:")
    NSScreen.screens.forEach { print("  " + words($0)) }
    exit(3)
}

/// The window's view: hears a click whatever app is in front, and draws at each refresh.
final class CodeView: NSView {
    private let code = CALayer(), band = CALayer()
    private var digits: [CALayer] = [], glyphs: [CGImage] = []
    private var link: CADisplayLink?
    private var clicks = 0, clickedAt: Double?
    private var drawn = 0, since = CACurrentMediaTime(), waits: [Double] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = .white
        code.frame = CGRect(x: 0, y: frame.height - 7 * side, width: 19 * side, height: 7 * side)
        code.magnificationFilter = .nearest
        band.frame = CGRect(x: side, y: frame.height - 7.6 * side, width: 17 * side, height: 0.6 * side)
        band.backgroundColor = NSColor.systemBlue.cgColor
        layer?.addSublayer(code); layer?.addSublayer(band)
        // Seconds and milliseconds, 12.345, each digit drawn once.
        glyphs = (0..<10).compactMap { Self.glyph("\($0)") }
        let width = 2.4 * side, left = (19 * side - 5 * width) / 2
        for i in 0..<5 {
            let d = CALayer()
            d.frame = CGRect(x: left + Double(i) * width + (i > 1 ? side / 2 : -side / 2), y: 0.2 * side, width: width, height: 3.2 * side)
            d.contentsGravity = .resizeAspect
            layer?.addSublayer(d); digits.append(d)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private static func glyph(_ s: String) -> CGImage? {
        let text = NSAttributedString(string: s, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 120, weight: .bold), .foregroundColor: NSColor.black])
        let size = text.size(), image = NSImage(size: size, flipped: false) { text.draw(in: $0); return true }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    func start() {
        let l = displayLink(target: self, selector: #selector(draw(link:)))
        let hz = Float(max(60, window?.screen?.maximumFramesPerSecond ?? 60))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: hz, maximum: hz, preferred: hz)
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func draw(link: CADisplayLink) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let now = CACurrentMediaTime(), wall = Date().timeIntervalSince1970
        let wait = link.targetTimestamp - now
        code.contents = image(LatencyCode.reading(at: wall, taps: clicks, tapAge: clickedAt.map { now - $0 }, toRefresh: wait))
        var ms = Int((wall * 1000).truncatingRemainder(dividingBy: 100_000))
        for d in digits.reversed() { d.contents = glyphs[ms % 10]; ms /= 10 }
        band.backgroundColor = (clicks % 2 == 0 ? NSColor.systemBlue : NSColor.systemOrange).cgColor
        CATransaction.commit()
        CATransaction.flush()       // to the window server now, not when this pass of the run loop ends
        drawn += 1; waits.append(wait)
        guard now - since >= 5 else { return }
        let middle = waits.sorted()[waits.count / 2] * 1000
        print("codewindow: drew \(Int((Double(drawn) / (now - since)).rounded())) a second, \(String(format: "%.1f", middle)) ms ahead of the display's refresh; \(clicks) clicks")
        drawn = 0; since = now; waits = []
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { clickedAt = CACurrentMediaTime(); clicks += 1 }
}

let size = NSSize(width: 19 * side, height: 11.2 * side), room = screen.frame
var corner = NSPoint(x: room.midX - size.width / 2, y: room.midY - size.height / 2)
if let at = value("--at")?.split(separator: ",").compactMap({ Double($0) }), at.count == 2 { corner = NSPoint(x: room.minX + at[0], y: room.maxY - at[1] - size.height) }
// A panel that takes a click without its app coming to the front, over the windows there.
let window = NSPanel(contentRect: NSRect(origin: corner, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
window.level = .floating
window.isReleasedWhenClosed = false
window.hidesOnDeactivate = false
window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
let view = CodeView(frame: NSRect(origin: .zero, size: size))
window.contentView = view
window.setFrame(NSRect(origin: corner, size: size), display: true)
window.orderFrontRegardless()
view.start()
print("codewindow: on \(words(screen))")
let seconds = value("--seconds").flatMap(Double.init) ?? 900
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { print("codewindow: \(Int(seconds)) seconds are over"); exit(0) }
app.run()
