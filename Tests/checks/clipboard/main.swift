import Foundation
import ImageIO

// The clipboard's wire and rules (docs/clipboard-plan.md), against Sources/StreamProtocol compiled
// into this binary:
//   swiftc -O Sources/StreamProtocol/*.swift Tests/checks/clipboard/main.swift -o check
// Kind 32 and Clipboard's JSON both ways, the caps, what a device's message asks of the host, which
// change of the Mac's pasteboard the host sends (Universal Clipboard's never read), who a device's
// text goes to, the rate, the device's subscription, which text from the Mac it writes, the chip,
// every word; then two models: the device's subscription against a host's view of it, and a host
// with several devices against what each must receive.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias P = ClipboardPolicy
typealias C = ClipboardPolicy.Copy
let sorted = JSONEncoder(); sorted.outputFormatting = .sortedKeys
func json<T: Encodable>(_ x: T) -> String { String(decoding: try! sorted.encode(x), as: UTF8.self) }
func data(_ s: String) -> Data { Data(s.utf8) }
func text(of d: Data?) -> String? { d.flatMap { Wire.decode(Clipboard.self, from: $0)?.text } }

// MARK: - The kind and the window list

func header(_ kind: UInt8) -> StreamHeader? {
    StreamMessage.parseHeader(Data([kind]) + Data(count: 9) + Data([0, 0, 0, 2]))
}
check(StreamMessageKind.clipboard.rawValue == 32 && StreamMessageKind(rawValue: 32) == .clipboard, "kind 32 is clipboard")
check(header(32)?.kind == .clipboard && header(32)?.payloadLength == 2, "a kind 32 header parses")
check([29, 30, 31, 33].allSatisfy { StreamMessageKind(rawValue: $0) == nil && header($0)?.kind == .unknown },
      "29, 30 and 31 (#66's side streams) and 33 are not this build's (the sound, once planned at 29, is 43)")
check(StreamMessageKind(rawValue: 28) == .gesture, "28 is still the gesture")
let message = StreamMessage(kind: .clipboard, timestamp: 1, isKeyframe: false, payload: P.subscription(images: true)).serialized()
check(message.first == 32 && StreamMessage.parseHeader(message)?.kind == .clipboard && message.count == StreamMessage.headerLength + 13,
      "a subscription taking images is a header and {\"accepts\":2}")
let textOnly = StreamMessage(kind: .clipboard, timestamp: 1, isKeyframe: false, payload: P.subscription(images: false)).serialized()
check(textOnly.count == StreamMessage.headerLength + 2, "one taking text alone is a header and {}")

let takes = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", hostVersion: "0.6", protocol: 1,
                       gestures: TrackpadGesture.generation, clipboard: P.generation)
check(json(takes).contains(#""clipboard":2"#), "a list from a host that shares the clipboard says clipboard 2: \(json(takes))")
check(Wire.decode(WindowList.self, from: Wire.encode(takes))?.clipboard == 2, "clipboard round-trips")
let off = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", gestures: 1)
check(!json(off).contains("clipboard"), "a host with it off leaves the key out: \(json(off))")
let older = #"{"macName":"Mac mini","windows":[],"active":{"desktop":{}},"launchID":"L","gestures":1}"#
check(Wire.decode(WindowList.self, from: data(older)).map { $0.clipboard == nil && $0.gestures == 1 } == true, "an older host's list decodes, clipboard nil")
check(Wire.decode(WindowList.self, from: data(#"{"macName":"M","windows":[],"active":{"none":{}},"clipboard":2}"#))?.clipboard == 2,
      "a later generation decodes")
check(Wire.decode(WindowList.self, from: data(#"{"macName":"M","windows":[],"active":{"none":{}},"clipboard":true}"#)) == nil,
      "#66's Bool does not decode as this Int (why #66 changes it as it rebases)")
check(P.generation == 2 && P.imageGeneration == 2, "generation 2: text and images")
// The Mac's two switches: Share clipboard with devices, and Include images under it (the owner's say on images).
check(P.hostGeneration(shareClipboard: true, images: true) == 2, "Share clipboard on, Include images on: the lists say 2")
check(P.hostGeneration(shareClipboard: true, images: false) == 1, "Include images off: 1, text alone, as a host of generation 1")
check(P.hostGeneration(shareClipboard: false, images: true) == nil && P.hostGeneration(shareClipboard: false, images: false) == nil,
      "Share clipboard off: no clipboard at all, whatever Include images says")
check(P.hostTakes(P.hostGeneration(shareClipboard: true, images: false)) && !P.hostTakesImages(P.hostGeneration(shareClipboard: true, images: false))
      && P.hostTakesImages(P.hostGeneration(shareClipboard: true, images: true)), "a device reads 1 as text alone and 2 as images too")

// MARK: - Clipboard's JSON

check(json(Clipboard()) == "{}", "an empty Clipboard is {}: \(json(Clipboard()))")
check(String(decoding: P.subscription(images: true), as: UTF8.self) == #"{"accepts":2}"#, "with Include Images on the subscription says it takes images: {\"accepts\":2}")
check(String(decoding: P.subscription(images: false), as: UTF8.self) == "{}", "with it off, {}: text alone, as every device before images")
check(String(decoding: P.stopping, as: UTF8.self) == #"{"stop":true}"#, "stopping is {\"stop\":true}")
check(json(Clipboard(text: "hi")) == #"{"text":"hi"}"#, "text alone: \(json(Clipboard(text: "hi")))")
check(json(Clipboard(text: "a", image: Data([1, 2, 3]))) == #"{"image":"AQID","text":"a"}"#, "an image is base64, as #66 sends it")
check(Wire.decode(Clipboard.self, from: data(#"{"text":"a","image":"iVBORw==","later":[1]}"#)) == Clipboard(text: "a", image: Data([0x89, 0x50, 0x4E, 0x47])),
      "#66's shape decodes, unknown keys skipped")
check(Wire.decode(Clipboard.self, from: data("{}")) == Clipboard(), "{} decodes")
check(Wire.decode(Clipboard.self, from: data(#"{"text":5}"#)) == nil, "a number as the text does not decode")
check(Wire.decode(Clipboard.self, from: data("[]")) == nil, "not an object")
check(Clipboard.maxTextBytes == 262_144, "the text cap: 256 KB")
check(P.maxPayload == 1_048_576 && P.maxPayload == StreamMessage.maxClientPayload && P.maxPayload <= StreamMessage.maxOtherHostPayload,
      "the JSON cap: the host's on a device's message, within a device's on a host's")

// MARK: - payload(text:)

check(P.payload(text: "") == nil, "empty text: nothing to send")
check(text(of: P.payload(text: "Hello, Mac")) == "Hello, Mac", "text round-trips")
check(text(of: P.payload(text: "line 1\nline\t2 \u{202E} “é” 😀")) == "line 1\nline\t2 \u{202E} “é” 😀", "newlines, tabs, bidi and emoji kept as they are")
let atCap = String(repeating: "a", count: Clipboard.maxTextBytes)
check(P.payload(text: atCap).map { $0.count == Clipboard.maxTextBytes + 11 } == true, "exactly 256 KB goes (11 bytes of JSON around it)")
check(P.payload(text: atCap + "a") == nil, "one byte more does not")
let euros = String(repeating: "€", count: Clipboard.maxTextBytes / 3)   // 3 bytes each: 262,143
check(P.payload(text: euros) != nil && P.payload(text: euros + "€") == nil, "counted in UTF-8 bytes, not characters (€ is 3)")
let emoji = String(repeating: "😀", count: Clipboard.maxTextBytes / 4)  // 4 bytes each: exactly the cap
check(P.payload(text: emoji) != nil && P.payload(text: emoji + "😀") == nil, "😀 is 4 bytes")
// A control character is six bytes of JSON ("\u0001"): within 256 KB of text, over 1 MiB of JSON.
let controls = String(repeating: "\u{1}", count: 200_000)
check(Wire.encode(Clipboard(text: controls)).count > P.maxPayload && P.payload(text: controls) == nil,
      "text within the cap whose JSON is over 1 MiB is not sent")
let fits = String(repeating: "\u{1}", count: (P.maxPayload - 11) / 6)
check(Wire.encode(Clipboard(text: fits)).count <= P.maxPayload && text(of: P.payload(text: fits)) == fits, "its largest that fits goes")
let oneOver = String(repeating: "\u{1}", count: (P.maxPayload - 11) / 6 + 1)
check(oneOver.utf8.count <= Clipboard.maxTextBytes && P.payload(text: oneOver) == nil, "one control character more does not")

// MARK: - Images (generation 2, 2026-11-02): up to 8 MB as they are, bigger ones re-encoded to fit

func picture(_ w: Int, _ h: Int, noise: Bool, type: String) -> Data {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if noise, let p = ctx.data?.assumingMemoryBound(to: UInt32.self) {
        var seed: UInt32 = 0x5111
        for i in 0..<(ctx.bytesPerRow / 4 * h) { seed = seed &* 1_664_525 &+ 1_013_904_223; p[i] = seed | 0xFF00_0000 }
    } else {
        ctx.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    }
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, type as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    _ = CGImageDestinationFinalize(dest)
    return out as Data
}
let png = picture(64, 48, noise: false, type: "public.png"), jpeg = picture(64, 48, noise: false, type: "public.jpeg")
let tiff = picture(64, 48, noise: false, type: "public.tiff"), bigPNG = picture(2400, 1600, noise: true, type: "public.png")
check(bigPNG.count > Clipboard.maxImageBytes, "the test's noise PNG is over 8 MB: \(bigPNG.count)")
check(Clipboard.maxImageBytes == 8 << 20, "the image cap: 8 MiB")
check(Clipboard.imageType(png) == "public.png" && Clipboard.imageType(jpeg) == "public.jpeg" && Clipboard.imageType(tiff) == nil
      && Clipboard.imageType(Data([1, 2, 3])) == nil && Clipboard.imageType(Data()) == nil, "PNG and JPEG told by their first bytes; nothing else")
check(StreamMessage.maxClipboardPayload == 12 << 20 && StreamMessage.maxClientPayload(for: .clipboard, clipboardImages: true) == 12 << 20
      && StreamMessage.maxClientPayload(for: .viewport, clipboardImages: true) == StreamMessage.maxClientPayload
      && StreamMessage.maxHostPayload(for: .clipboard) == 12 << 20 && StreamMessage.maxHostPayload(for: .frame) == StreamMessage.maxFramePayload
      && StreamMessage.maxHostPayload(for: .windowList) == StreamMessage.maxOtherHostPayload,
      "kind 32 alone may be 12 MiB either way; every other kind's cap as before")
// #300's D10: 12 MiB only from a connection whose subscription takes images while the Mac's Include images
// is on; from any other (never subscribed, text alone, a Mac taking none) a kind 32 keeps the 1 MiB of text.
check(StreamMessage.maxClientPayload(for: .clipboard, clipboardImages: false) == StreamMessage.maxClientPayload
      && StreamMessage.maxClientPayload(for: .input, clipboardImages: false) == StreamMessage.maxClientPayload
      && StreamMessage.maxClientPayload(for: .hello, clipboardImages: true) == StreamMessage.maxClientPayload,
      "a kind 32 from a connection that takes no images: 1 MiB, as before images")
let atImageCap = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(count: Clipboard.maxImageBytes - 8)
check(P.payload(image: atImageCap).map { $0.count <= StreamMessage.maxClipboardPayload } == true, "8 MiB of PNG goes, within 12 MiB as base64 JSON")
check(P.payload(image: atImageCap + Data([0])) == nil && P.payload(image: tiff) == nil && P.payload(image: Data()) == nil,
      "a byte more, a TIFF, nothing: not sent")
check(Wire.decode(Clipboard.self, from: P.payload(image: png)!)?.image == png, "an image round-trips")

// ClipboardImage.fitted: what goes from a pasteboard's image.
check(ClipboardImage.fitted(png) == png && ClipboardImage.fitted(jpeg) == jpeg, "a PNG or JPEG within 8 MB: as it is, byte for byte")
let fromTIFF = ClipboardImage.fitted(tiff)
check(fromTIFF.map { Clipboard.imageType($0) == "public.png" } == true, "a TIFF (macOS's own copies): PNG")
let fromBig = ClipboardImage.fitted(bigPNG)
check(fromBig.map { Clipboard.imageType($0) == "public.jpeg" && $0.count <= Clipboard.maxImageBytes } == true,
      "a PNG over 8 MB: JPEG within it (\(fromBig?.count ?? -1) bytes)")
check(ClipboardImage.fitted(Data([1, 2, 3])) == nil && ClipboardImage.fitted(Data()) == nil, "not an image: nothing")
check(ClipboardImage.fitted(bigPNG, max: 20_000).map { $0.count <= 20_000 && Clipboard.imageType($0) == "public.jpeg" } == true,
      "a tight cap: scaled down until it fits")
check(ClipboardImage.fitted(bigPNG, max: P.awayImageBytes).map { $0.count <= P.awayImageBytes } == true, "fitted to the 2 MiB away from home too")

// Upright (#300's D6): a photo stored sideways with an orientation tag (the camera's portrait) arrives as it
// stands, since a re-encoding carries no tag. Here a 600×200 JPEG tagged 6 (turn it a quarter clockwise to
// view it), forced to be re-encoded by a cap a byte under its size, must come out taller than wide.
func size(_ d: Data) -> (w: Int, h: Int, orientation: Int)? {
    guard let src = CGImageSourceCreateWithData(d as CFData, nil),
          let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
          let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
    return (w, h, p[kCGImagePropertyOrientation] as? Int ?? 1)
}
func encoded(_ w: Int, _ h: Int, noise: Bool, alpha: Bool = false, type: String, properties: [CFString: Any] = [:]) -> Data {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if let p = ctx.data?.assumingMemoryBound(to: UInt32.self) {
        var seed: UInt32 = 0x7A11
        for y in 0..<h { for x in 0..<(ctx.bytesPerRow / 4) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            // The left half transparent when `alpha` (premultiplied: all zero), the rest opaque noise or grey.
            p[y * ctx.bytesPerRow / 4 + x] = alpha && x < w / 2 ? 0 : (noise ? seed | 0xFF00_0000 : 0xFF80_8080)
        } }
    }
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, type as CFString, 1, nil)!
    var props = properties
    if type == "public.jpeg" { props[kCGImageDestinationLossyCompressionQuality] = 1.0 }
    CGImageDestinationAddImage(dest, ctx.makeImage()!, props as CFDictionary)
    _ = CGImageDestinationFinalize(dest)
    return out as Data
}
let sideways = encoded(600, 200, noise: true, type: "public.jpeg", properties: [kCGImagePropertyOrientation: 6])
check(size(sideways).map { $0.w == 600 && $0.h == 200 && $0.orientation == 6 } == true, "the test's photo is stored 600×200, tagged 6")
check(ClipboardImage.fitted(sideways) == sideways, "within the cap a JPEG goes as it is, its tag with it")
let upright = ClipboardImage.fitted(sideways, max: sideways.count - 1)
check(upright.flatMap(size).map { $0.w < $0.h && $0.orientation == 1 && Clipboard.imageType(upright!) == "public.jpeg" } == true,
      "re-encoded, it stands upright, taller than wide, no tag: \(upright.flatMap(size).map { "\($0.w)×\($0.h), \($0.orientation)" } ?? "nothing")")
let tiffTagged = encoded(300, 100, noise: false, type: "public.tiff", properties: [kCGImagePropertyOrientation: 8])
check(ClipboardImage.fitted(tiffTagged).flatMap(size).map { $0.w == 100 && $0.h == 300 && $0.orientation == 1 } == true,
      "a TIFF tagged on its side: PNG, upright, at its full size")

// A JPEG has no transparency (#300's D9): the transparent half of a PNG made smaller comes out white, not black.
let halfClear = encoded(800, 800, noise: true, alpha: true, type: "public.png")
func pixel(_ d: Data, x: Int, y: Int) -> (r: Int, g: Int, b: Int)? {
    guard let src = CGImageSourceCreateWithData(d as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
          let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    guard let p = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
    let at = ((img.height - 1 - y) * img.width + x) * 4
    return (Int(p[at]), Int(p[at + 1]), Int(p[at + 2]))
}
let flattenedJPEG = ClipboardImage.fitted(halfClear, max: halfClear.count - 1)
check(flattenedJPEG.map { Clipboard.imageType($0) == "public.jpeg" } == true, "a PNG over its cap: JPEG (never PNG again)")
let corner = flattenedJPEG.flatMap { d in size(d).flatMap { pixel(d, x: 2, y: $0.h / 2) } }
check(corner.map { $0.r > 235 && $0.g > 235 && $0.b > 235 } == true, "its transparent half white: \(corner.map { "\($0)" } ?? "nothing")")
// Photographs are re-encoded as JPEG, never tried as a PNG of tens of MB first (#300's D9); a TIFF (a
// screenshot) as PNG while that fits.
check(ClipboardImage.isPhotograph("public.jpeg") && ClipboardImage.isPhotograph("public.heic") && ClipboardImage.isPhotograph("public.heif")
      && !ClipboardImage.isPhotograph("public.tiff") && !ClipboardImage.isPhotograph("public.png") && !ClipboardImage.isPhotograph(nil),
      "photographs: JPEG, HEIC and HEIF; a TIFF, a PNG and the unknown are not")
let bigGreyJPEG = encoded(1200, 1200, noise: false, type: "public.jpeg")
check(ClipboardImage.fitted(bigGreyJPEG, max: bigGreyJPEG.count - 1).map { Clipboard.imageType($0) == "public.jpeg" } == true,
      "a photograph over its cap stays a JPEG, though a PNG of it would be small")

// The host's look at a copy without text: the image as the pasteboard holds it, fitted later off the
// pasteboard's queue (#300's D8), and read only when someone takes images.
var imageReads = 0
func decideImage(_ types: [String], image: Data?, wanted: Bool = true) -> P.HostDecision {
    P.hostDecides(types: types, changeCount: 3, ownChangeCount: nil, launchID: "L", ownMarker: { nil }, text: { nil },
                  image: wanted ? { imageReads += 1; return image } : nil)
}
check(decideImage(["public.png"], image: png) == .sendImage(png), "a copied image, no text: to the subscribers that take images, as copied")
check(decideImage(["public.tiff"], image: tiff) == .sendImage(tiff), "macOS's TIFF too: fitted on the way out")
imageReads = 0
check(decideImage(["public.png"], image: png, wanted: false) == .skip(.noText) && imageReads == 0,
      "nobody takes images (or Include images is off): nothing sent and the image never read (#300's D8)")
imageReads = 0
check(decideImage(["public.file-url", "public.tiff"], image: png) == .skip(.noText) && imageReads == 0,
      "a copy of files in the Finder: not sent, its icon never read")
check(decideImage(["public.tiff"], image: nil) == .skip(.noText) && decideImage(["public.tiff"], image: Data()) == .skip(.noText),
      "no image there, or an empty one: nothing")
imageReads = 0
check(P.hostDecides(types: ["public.utf8-plain-text", "public.png"], changeCount: 3, ownChangeCount: nil, launchID: "L", ownMarker: { nil }, text: { "t" },
                    image: { imageReads += 1; return png }) == .send(P.payload(text: "t")!) && imageReads == 0,
      "text and an image: the text, the image never read")

// The wire's rules for images.
check(P.fromDevice(P.payload(image: png)!) == .setImage(png), "a device's PNG: set on the Mac")
check(P.fromDevice(P.payload(image: jpeg)!) == .setImage(jpeg), "a JPEG too")
check(P.fromDevice(Wire.encode(Clipboard(image: atImageCap + Data([0])))) == .refuse(.tooLong), "over 8 MB: refused")
check(P.fromDevice(Wire.encode(Clipboard(text: "t", image: png))) == .set("t"), "text and an image: the text, as before")
check(P.countsAgainstRate(.setImage(png)), "an image counts against the rate, as text")
check(!P.countsAgainstRate(.refuse(.images)), "an image refused while Include images is off counts nothing")
// The Mac's Include images off: a device's image is refused (none of this generation sends one: the lists say 1).
check(P.hostReceives(P.payload(image: png)!, arrivals: [], now: 0, imagesOn: false).ask == .refuse(.images)
      && P.hostReceives(P.payload(image: png)!, arrivals: [], now: 0, imagesOn: true).ask == .setImage(png),
      "a device's image with Include images off: refused, nothing set; on: set")
check(P.hostReceives(P.payload(text: "t")!, arrivals: [], now: 0, imagesOn: false).ask == .set("t")
      && P.hostReceives(P.subscription(images: true), arrivals: [], now: 0, imagesOn: false).ask == .subscribe,
      "…its text and its subscription taken as ever")
check(P.Refusal.images.rawValue == "images", "the refusal's name is the ignored line's count")

// What a subscriber takes (#300's D1, confirmed: HostClipboard set it from every kind 32's own `accepts`, and
// a Paste carries none, so one Paste from an iPad stopped the Mac's images reaching it for the session).
func takes(_ json: String, was: Bool?) -> Bool { P.subscriberTakesImages(Wire.decode(Clipboard.self, from: data(json))!, was: was) }
check(takes(#"{"accepts":2}"#, was: nil) && takes(#"{"accepts":3}"#, was: false) && !takes(#"{"accepts":1}"#, was: true),
      "a subscription saying accepts: 2 or more takes images, 1 none, whatever before")
check(!takes("{}", was: true) && !takes("{}", was: nil), "{}: text alone (Include Images turned off, or a device before images)")
check(takes(#"{"text":"pasted"}"#, was: true) && takes(String(decoding: P.payload(image: png)!, as: UTF8.self), was: true),
      "a Paste (text or an image, no accepts) leaves a subscriber that takes images taking them (the defect's case)")
check(!takes(#"{"text":"pasted"}"#, was: false) && !takes(String(decoding: P.payload(image: png)!, as: UTF8.self), was: false) && !takes(#"{"text":"x"}"#, was: nil),
      "…and one that takes none taking none, nothing for a first kind 32 that is a Paste")
check(!takes(#"{"text":""}"#, was: true), "empty text is no Paste: a subscription, {} as generation 1's")
check(takes(#"{"text":"x","accepts":2}"#, was: false) && !takes(#"{"text":"x","accepts":1}"#, was: true),
      "a message that says accepts counts, a Paste's too")
check(!P.hostTakesImages(nil) && !P.hostTakesImages(1) && P.hostTakesImages(2) && P.hostTakes(1),
      "a device sends images to a host of generation 2; text to one of 1, as before")
// A device's image goes on to the others that take images; away from home only within 2 MiB (the Mac
// never re-encodes a device's image).
let peers: [(id: Int, images: Bool, away: Bool)] = [(1, true, false), (2, false, false), (3, true, false), (4, true, true), (5, false, true)]
check(P.forwardImage(to: peers, from: 3, bytes: 1_000) == [1, 4], "a device's image: to the other subscribers that take images, home and away")
check(P.forwardImage(to: peers, from: 3, bytes: P.awayImageBytes) == [1, 4], "2 MiB: away too")
check(P.forwardImage(to: peers, from: 3, bytes: P.awayImageBytes + 1) == [1], "over 2 MiB: at home alone")
check(P.forwardImage(to: peers, from: 9, bytes: 1) == [1, 3, 4], "from a connection not subscribed (yet): to every one that takes images")
check(P.awayImageBytes == 2 << 20 && P.imageCap(away: true) == 2 << 20 && P.imageCap(away: false) == Clipboard.maxImageBytes,
      "the cap a sender fits to: 8 MiB at home, 2 MiB away (a default for Noah)")
// The device: Include Images (off unless turned on) and a Mac that takes images, both.
check(P.deviceOffersImages(imagesOn: true, hostClipboard: 2) && !P.deviceOffersImages(imagesOn: false, hostClipboard: 2)
      && !P.deviceOffersImages(imagesOn: true, hostClipboard: 1) && !P.deviceOffersImages(imagesOn: true, hostClipboard: nil),
      "the device offers images only with Include Images on and a Mac that says 2")
let macPNG = Wire.decode(Clipboard.self, from: P.payload(image: png)!)
check(P.deviceWritesImage(macPNG, switchOn: true, imagesOn: true, hostClipboard: 2) == png, "the Mac's PNG written on the device")
check(P.deviceWritesImage(macPNG, switchOn: false, imagesOn: true, hostClipboard: 2) == nil
      && P.deviceWritesImage(macPNG, switchOn: true, imagesOn: false, hostClipboard: 2) == nil
      && P.deviceWritesImage(macPNG, switchOn: true, imagesOn: true, hostClipboard: 1) == nil
      && P.deviceWritesImage(Clipboard(image: tiff), switchOn: true, imagesOn: true, hostClipboard: 2) == nil
      && P.deviceWritesImage(Clipboard(text: "a"), switchOn: true, imagesOn: true, hostClipboard: 2) == nil
      && P.deviceWritesImage(nil, switchOn: true, imagesOn: true, hostClipboard: 2) == nil,
      "nothing with Share Clipboard or Include Images off, from a host of generation 1, a TIFF, text, or what did not decode")
check(P.deviceWritesImage(Clipboard(image: atImageCap), switchOn: true, imagesOn: true, hostClipboard: 2) == atImageCap
      && P.deviceWritesImage(Clipboard(image: atImageCap + Data([0])), switchOn: true, imagesOn: true, hostClipboard: 2) == nil,
      "told by its size and first bytes, never encoded again to be measured (#300's D7): 8 MiB written, a byte more not")
check(P.deviceSendsImage(png, connected: true, hostClipboard: 2, switchOn: true, imagesOn: true, away: false) == .send(P.payload(image: png)!),
      "a pasted image goes to a host of generation 2")
check(P.deviceSendsImage(png, connected: true, hostClipboard: 1, switchOn: true, imagesOn: true, away: false) == .nothing
      && P.deviceSendsImage(png, connected: false, hostClipboard: 2, switchOn: true, imagesOn: true, away: false) == .nothing
      && P.deviceSendsImage(png, connected: true, hostClipboard: 2, switchOn: false, imagesOn: true, away: false) == .nothing
      && P.deviceSendsImage(png, connected: true, hostClipboard: 2, switchOn: true, imagesOn: false, away: false) == .nothing,
      "to no host of generation 1, not while disconnected, not with Share Clipboard or Include Images off")
check(P.deviceSendsImage(atImageCap + Data([0]), connected: true, hostClipboard: 2, switchOn: true, imagesOn: true, away: false) == .tooLong,
      "over 8 MB after fitting: too long")
let overAway = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(count: P.awayImageBytes - 7)
check(P.deviceSendsImage(overAway, connected: true, hostClipboard: 2, switchOn: true, imagesOn: true, away: true) == .tooLong
      && P.deviceSendsImage(overAway, connected: true, hostClipboard: 2, switchOn: true, imagesOn: true, away: false) != .tooLong,
      "away from home over 2 MiB: too long (fitted, it never is); at home it goes")

// MARK: - The host: an image on its way to a device (StreamServer's image path; #300's D4)

// It starts only while the device's connection holds no more than control messages and no keyframe is
// crossing to it; meanwhile and while it crosses the device's frames wait, so the home door's drain
// eviction never meets a device that went away: silence does, at either door.
check(P.imageIdleBytes == 64 * 1024, "idle: 64 KiB not taken at most (the files plan's idleBytes)")
check(P.hostMaySendImage(pendingBytes: 0, keyframesInFlight: 0) && P.hostMaySendImage(pendingBytes: 64 * 1024, keyframesInFlight: 0),
      "an idle connection: the image starts")
check(!P.hostMaySendImage(pendingBytes: 64 * 1024 + 1, keyframesInFlight: 0), "behind the picture's backlog: it waits")
check(!P.hostMaySendImage(pendingBytes: 0, keyframesInFlight: 1), "while a keyframe crosses: it waits, the keyframe never behind an image")
check(P.imageSilence == 8 && !P.dropsSilentWhileImage(silentFor: 8, connectedFor: 60) && P.dropsSilentWhileImage(silentFor: 8.01, connectedFor: 60),
      "a device silent more than 8 s while an image waits for it or crosses: dropped (it pings four times a second)")
check(!P.dropsSilentWhileImage(silentFor: 9, connectedFor: 7.9) && P.dropsSilentWhileImage(silentFor: 9, connectedFor: 8),
      "…once it has been connected 8 s, as the remote door's rule")
// One that pings but takes nothing: its image waits or crosses longer than 8 s and its bytes at 2 Mbit/s.
let fullJSON = P.payload(image: atImageCap)!.count
check(!P.imageStalls(busyFor: 8, bytes: 0) && P.imageStalls(busyFor: 8.01, bytes: 0), "an image of nothing: 8 s")
check(!P.imageStalls(busyFor: 52, bytes: fullJSON) && P.imageStalls(busyFor: 53, bytes: fullJSON),
      "8 MiB's 11 MB of JSON: about 53 s (8 s and its bytes at the receipt's 2 Mbit/s)")

// MARK: - The host: a change of its pasteboard

let plain = ["public.utf8-plain-text", "public.utf16-external-plain-text"]
final class Reads { var marker = 0; var text = 0 }
func decide(_ types: [String], count: Int = 7, own: Int? = nil, launch: String = "L1", marker: String? = nil, text t: String? = "x",
            reads: Reads = Reads()) -> P.HostDecision {
    P.hostDecides(types: types, changeCount: count, ownChangeCount: own, launchID: launch,
                  ownMarker: { reads.marker += 1; return marker }, text: { reads.text += 1; return t })
}
check(decide(plain, text: "hello") == .send(P.payload(text: "hello")!), "a copy with text: sent as {\"text\":…}")
var r = Reads()
check(decide(plain, count: 9, own: 9, reads: r) == .skip(.own) && r.text == 0 && r.marker == 0, "the count after its own write: its own, nothing read")
check(decide(plain, count: 10, own: 9) == .send(P.payload(text: "x")!), "a later count is not its own")
check(decide(plain, count: 9, own: nil) == .send(P.payload(text: "x")!), "no write of its own yet")
// A password manager's copy goes like any other since 2026-10-29 (Noah, having pasted one: "I think
// its fine to copy password apps"); the five markers the builds before skipped unread are plain types now.
for m in ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
          "de.petermaurer.TransientPasteboardType", "com.agilebits.onepassword"] {
    check(decide(plain + [m], text: "hunter2") == .send(P.payload(text: "hunter2")!), "\(m): sent like any copy")
    check(decide([m] + plain) == .send(P.payload(text: "x")!), "\(m) first among the types too")
}
check(P.remoteClipboardType == "com.apple.is-remote-clipboard", "Universal Clipboard's type")
r = Reads()
check(decide(plain + [P.remoteClipboardType], reads: r) == .skip(.remote) && r.text == 0 && r.marker == 0,
      "from another device through Universal Clipboard: not sent, never read (it would be fetched from that device)")
check(decide(plain + [P.remoteClipboardType, "org.nspasteboard.ConcealedType"]) == .skip(.remote), "a password from another device: Universal Clipboard's, never read")
r = Reads()
check(decide(plain + [P.ownType], marker: "L1", reads: r) == .skip(.own) && r.marker == 1 && r.text == 0, "its marker naming this launch: its own, the text never read")
check(decide(plain + [P.ownType], marker: "L0") == .send(P.payload(text: "x")!), "another launch's marker (another host on this Mac): a copy like any other")
check(decide(plain + [P.ownType], marker: nil) == .send(P.payload(text: "x")!), "its type without a value")
r = Reads()
check(decide(plain, marker: "L1", reads: r) != .skip(.own) && r.marker == 0, "the marker is read only when its type is there")
check(decide(plain + [P.ownType, "org.nspasteboard.ConcealedType"], marker: "L0") == .send(P.payload(text: "x")!), "another launch's own type beside a password manager's marker: a copy like any other")
check(decide(["public.png"], text: nil) == .skip(.noText), "no text: nothing")
check(decide(plain, text: "") == .skip(.empty), "empty text: nothing")
check(decide(plain, text: atCap + "!") == .skip(.tooLong), "over 256 KB: stays on the Mac")
check(decide(plain, text: controls) == .skip(.tooLong), "JSON over 1 MiB: stays on the Mac")
check(decide(plain, text: atCap) == .send(P.payload(text: atCap)!), "at the cap: sent")

// A change whose pasteboard is still empty: an app cleared it and has not written yet.
check(P.hostWaits(types: [], firstLook: 10, now: 10) && P.hostWaits(types: [], firstLook: 10, now: 10.99),
      "an empty pasteboard: the host looks again, for up to a second")
check(!P.hostWaits(types: [], firstLook: 10, now: 11), "after a second: decided (left empty)")
check(!P.hostWaits(types: plain, firstLook: 10, now: 10), "items there: decided at once")
check(!P.hostWaits(types: ["org.nspasteboard.ConcealedType"], firstLook: 10, now: 10), "a marker alone is an item too: decided at once")
check(P.settleWindow == 1, "the settle window: a second")

// macOS's paste privacy (NSPasteboard.AccessBehavior, macOS 15.4 and later). The review's finding: the
// host read the clipboard at every copy whatever macOS said; asked, each read would bring macOS's alert.
check(P.macAccess(raw: nil) == .allowed, "before macOS 15.4 (no such setting): every read allowed")
check(P.macAccess(raw: 0) == .notAsked && P.macAccess(raw: 1) == .asks && P.macAccess(raw: 2) == .allowed && P.macAccess(raw: 3) == .denied,
      "0 default (not asked yet), 1 ask, 2 always allow, 3 always deny")
check(P.macAccess(raw: 4) == .asks && P.macAccess(raw: -1) == .asks, "a value this build does not know: as asking, nothing read in the background")
check(P.hostLooks(.allowed) && !P.hostLooks(.notAsked) && !P.hostLooks(.asks) && !P.hostLooks(.denied), "the host reads only while every read is allowed")
for was in [nil, .allowed, .notAsked, .asks, .denied] as [P.MacAccess?] {
    for now in [.allowed, .notAsked, .asks, .denied] as [P.MacAccess] {
        let want: P.AccessStep = now != .allowed ? .wait : (was == nil || was == .allowed ? .look : .takeAsSeen)
        check(P.accessStep(was: was, now: now) == want, "a look after \(was.map(\.rawValue) ?? "none") now \(now.rawValue): \(P.accessStep(was: was, now: now))")
    }
}
check(P.accessLine(was: nil, now: .allowed) == nil && P.accessLine(was: .allowed, now: .allowed) == nil,
      "no line while macOS allows every read from the start")
check(P.accessLine(was: nil, now: .denied) == C.macAccessLine(.denied) && P.accessLine(was: .allowed, now: .asks) == C.macAccessLine(.asks),
      "a line when copies start staying on the Mac")
check(P.accessLine(was: .asks, now: .allowed) == C.macAccessLine(.allowed) && P.accessLine(was: .denied, now: .allowed) == C.macAccessLine(.allowed),
      "a line when they go again")
check(P.accessLine(was: .notAsked, now: .asks) == nil && P.accessLine(was: .asks, now: .notAsked) == nil,
      "none for a change that keeps the words (asked and not yet asked read the same)")
check(P.accessLine(was: .asks, now: .denied) == C.macAccessLine(.denied), "a line from asking to denied")
check(C.macAccessWarning(.allowed) == nil && C.macAccessHint(.allowed) == nil, "Settings says nothing while every read is allowed")
check(C.macAccessWarning(.notAsked) == "macOS asks before Sill reads the clipboard, so what you copy here stays on this Mac."
      && C.macAccessWarning(.asks) == C.macAccessWarning(.notAsked), "asked: the warning")
check(C.macAccessWarning(.denied) == "macOS doesn’t let Sill read the clipboard, so what you copy here stays on this Mac.", "denied: the warning")
check(C.macAccessHint(.notAsked)!.hasPrefix("Click Allow in System Settings: macOS asks about Sill once")
      && C.macAccessHint(.asks) == C.macAccessHint(.denied) && C.macAccessHint(.asks)!.contains("Paste from Other Apps"),
      "the way to allow it: asked once first while macOS has not asked about Sill (it is not listed until then)")
check(C.macAccessButton == "Allow in System Settings…", "the button")
check(C.macFootnote == "Text you copy here can be pasted on a connected iPhone or iPad, and text sent from one with Paste becomes this Mac’s.",
      "Settings › General's footnote: the Mac's copies go, a device's text comes with Paste, nothing excepted (images have their own words)")
check(C.macImagesTitle == "Include images", "the Mac's switch for images, under Share clipboard with devices")
check(C.macImagesFootnote == "Images copied here go to iPhones and iPads that take them, up to 8 MB each, or 2 MB away from home (a bigger one is made smaller), and an image a device sends with Paste becomes this Mac’s.",
      "its words")
check(C.macAccessHint(.notAsked)!.hasSuffix(" What a device sends with Paste still arrives.") && C.macAccessHint(.asks)!.hasSuffix(" What a device sends with Paste still arrives."),
      "what still arrives: a device's text or image (#300's D11: it said text)")
check(C.macAccessLine(.allowed).hasPrefix("Clipboard: macOS lets Sill read the clipboard again")
      && C.macAccessLine(.asks).hasPrefix("Clipboard: macOS asks before Sill reads the clipboard")
      && C.macAccessLine(.notAsked) == C.macAccessLine(.asks)
      && C.macAccessLine(.denied).hasPrefix("Clipboard: macOS does not let Sill read the clipboard"), "the host's lines")

// MARK: - The host: a device's message

check(P.fromDevice(data("{}")) == .subscribe, "{} subscribes")
check(P.fromDevice(data(#"{"text":"abc"}"#)) == .set("abc"), "text sets (and subscribes)")
check(P.fromDevice(data(#"{"text":""}"#)) == .subscribe, "empty text: subscribes, sets nothing")
check(P.fromDevice(data(#"{"stop":true}"#)) == .stop, "stop")
check(P.fromDevice(data(#"{"stop":true,"text":"abc"}"#)) == .stop, "stop wins over text")
check(P.fromDevice(data(#"{"stop":false}"#)) == .subscribe, "stop false is no stop")
check(P.fromDevice(data(#"{"image":"AQID"}"#)) == .refuse(.undecodable), "an image that is neither PNG nor JPEG: refused")
check(P.fromDevice(data(#"{"text":"t","image":"AQID"}"#)) == .set("t"), "text and an image: the text")
check(P.fromDevice(Wire.encode(Clipboard(text: atCap))) == .set(atCap), "at the cap: set")
check(P.fromDevice(Wire.encode(Clipboard(text: atCap + "a"))) == .refuse(.tooLong), "over it: refused, nothing subscribed")
check(P.fromDevice(data("not json")) == .refuse(.undecodable) && P.fromDevice(data(#"{"text":7}"#)) == .refuse(.undecodable)
      && P.fromDevice(Data()) == .refuse(.undecodable), "what does not decode: refused")
check(P.fromDevice(data(#"{"text":"x","later":{"a":1}}"#)) == .set("x"), "a later field is skipped")

check(P.forward(to: [1, 2, 3], from: 2) == [1, 3], "a device's text goes to every other subscriber")
check(P.forward(to: [1, 2, 3], from: 4) == [1, 2, 3], "from a connection not subscribed (yet): to all")
check(P.forward(to: [Int](), from: 1).isEmpty && P.forward(to: [1], from: 1).isEmpty, "alone: to nobody")
check(P.forward(to: [3, 1, 2], from: 1) == [3, 2], "in the order given")

var arrivals: [Double] = []
var taken: [Bool] = []
for t in [0.0, 0.1, 0.2, 0.3, 0.4, 0.99, 1.05, 1.11] {
    let a = P.admits(arrivals: arrivals, now: t)
    taken.append(a.taken); arrivals = a.kept
}
check(taken == [true, true, true, true, false, false, true, true], "4 a second, then again a second after the first: \(taken)")
check(P.admits(arrivals: [0, 0.5, 0.9, 0.95], now: 1.0) == (taken: true, kept: [0.5, 0.9, 0.95, 1.0]), "the one exactly a second old has left the window")
check(P.admits(arrivals: [0.2, 0.5, 0.9, 0.95], now: 1.0).taken == false, "four within the second: refused")
check(P.admits(arrivals: [0.2, 0.5, 0.9, 0.95], now: 1.0).kept == [0.2, 0.5, 0.9, 0.95], "a refusal keeps what was there")
check(P.perSecond == 4, "4 a second, as settings and gestures")

// hostReceives: what a device's message asks first, then the rate, which only subscriptions and texts
// meet. The review's finding: a stop that was the fifth kind 32 in a second was refused by the rate, so
// the device whose switch had gone off stayed subscribed and the Mac's next copy still went to it.
func receives(_ messages: [(Double, String)]) -> [P.FromDevice] {
    var kept: [Double] = []
    return messages.map { (t, json) in
        let got = P.hostReceives(data(json), arrivals: kept, now: t)
        kept = got.kept
        return got.ask
    }
}
let stopJSON = #"{"stop":true}"#
check(receives([(0, "{}"), (2.0, stopJSON), (2.1, "{}"), (2.2, stopJSON), (2.3, "{}"), (2.4, stopJSON)])
      == [.subscribe, .stop, .subscribe, .stop, .subscribe, .stop],
      "the review's sequence (on, then off, on, off, on, off within a second): every stop taken")
check(receives([(3.0, "{}"), (3.1, "{}"), (3.2, "{}"), (3.3, "{}"), (3.4, stopJSON)]).last == .stop,
      "a stop after four subscriptions in the second: taken")
check(receives([(3.0, "{}"), (3.1, "{}"), (3.2, "{}"), (3.3, "{}"), (3.4, "{}")]).last == .refuse(.rate),
      "a fifth subscription in the second: refused by the rate")
check(receives([(0, #"{"text":"a"}"#), (0.1, #"{"text":"b"}"#), (0.2, #"{"text":"c"}"#), (0.3, #"{"text":"d"}"#), (0.4, #"{"text":"e"}"#)])
      == [.set("a"), .set("b"), .set("c"), .set("d"), .refuse(.rate)], "a fifth text in the second: refused, the Mac's clipboard kept")
check(receives([(0, stopJSON), (0.1, stopJSON), (0.2, stopJSON), (0.3, stopJSON), (0.4, stopJSON), (0.5, "{}"), (0.6, "{}"), (0.7, "{}"), (0.8, "{}")])
      .suffix(4) == [.subscribe, .subscribe, .subscribe, .subscribe], "stops count nothing: four subscriptions after five stops are taken")
check(receives([(0, "junk"), (0.1, "junk"), (0.2, "junk"), (0.3, "junk"), (0.4, "{}")]).last == .subscribe,
      "refusals count nothing: a subscription after four undecodable messages is taken")
check(receives([(0, "{}"), (0.1, "{}"), (0.2, "{}"), (0.3, "{}"), (0.4, "{}"), (0.5, "{}")]).suffix(2) == [.refuse(.rate), .refuse(.rate)],
      "after a refusal the second's arrivals are kept: a sixth is refused too")
check(receives([(0, "{}"), (0.1, "{}"), (0.2, "{}"), (0.3, "{}"), (1.05, "{}")]).last == .subscribe, "a second after the first: taken again")
check(P.hostReceives(data("junk"), arrivals: [0.5], now: 1).ask == .refuse(.undecodable)
      && P.hostReceives(Wire.encode(Clipboard(text: atCap + "a")), arrivals: [], now: 0).ask == .refuse(.tooLong),
      "a refusal says why")
check(P.Refusal.rate.rawValue == "rate" && P.Refusal.tooLong.rawValue == "tooLong" && P.Refusal.undecodable.rawValue == "undecodable",
      "the refusals' names are the ignored line's counts")

// MARK: - The device: its subscription

check(!P.hostTakes(nil) && !P.hostTakes(0) && P.hostTakes(1) && P.hostTakes(2), "a host takes it from generation 1")
// Include Images (`imagesOn`) is what the subscription says, and a move of it subscribes again at once
// (`subscribedImages`: what the last one said); with Share Clipboard off it moves nothing.
for host in [nil, 0, 1, 2] as [Int?] {
    for on in [false, true] {
        for subscribed in [false, true] {
            for images in [false, true] {
                for said in [false, true] {
                    let got = P.deviceSubscription(hostClipboard: host, switchOn: on, subscribed: subscribed, imagesOn: images, subscribedImages: said)
                    let takesIt = (host ?? 0) >= 1
                    let want: (P.Subscription, Bool) = !takesIt ? (.none, false)
                        : on && (!subscribed || said != images) ? (.subscribe, true) : !on && subscribed ? (.stop, false) : (.none, subscribed)
                    check(got.send == want.0 && got.subscribed == want.1,
                          "host \(host.map(String.init) ?? "nil"), switch \(on), subscribed \(subscribed), images \(images), said \(said): \(got)")
                }
            }
        }
    }
}
check(P.deviceSubscription(hostClipboard: 2, switchOn: true, subscribed: false) == (send: .subscribe, subscribed: true)
      && P.deviceSubscription(hostClipboard: 2, switchOn: true, subscribed: true) == (send: .none, subscribed: true),
      "without Include Images (off unless turned on) as before images")

// MARK: - The device: the Mac's text

let fromMac = Wire.encode(Clipboard(text: "from the Mac"))
check(P.deviceWrites(fromMac, switchOn: true, hostClipboard: 1, lastSent: nil, changeCount: 3) == "from the Mac", "written")
check(P.deviceWrites(fromMac, switchOn: false, hostClipboard: 1, lastSent: nil, changeCount: 3) == nil, "the switch off: never")
check(P.deviceWrites(fromMac, switchOn: true, hostClipboard: nil, lastSent: nil, changeCount: 3) == nil, "from a Mac that does not say it: never")
check(P.deviceWrites(data(#"{"text":""}"#), switchOn: true, hostClipboard: 1, lastSent: nil, changeCount: 3) == nil, "empty: nothing")
check(P.deviceWrites(data(#"{"stop":true}"#), switchOn: true, hostClipboard: 1, lastSent: nil, changeCount: 3) == nil, "no text: nothing")
check(P.deviceWrites(data("garbage"), switchOn: true, hostClipboard: 1, lastSent: nil, changeCount: 3) == nil, "undecodable: nothing")
check(P.deviceWrites(Wire.encode(Clipboard(text: atCap + "a")), switchOn: true, hostClipboard: 1, lastSent: nil, changeCount: 3) == nil, "over the cap: nothing")
check(P.deviceWrites(Wire.encode(Clipboard(text: atCap)), switchOn: true, hostClipboard: 1, lastSent: nil, changeCount: 3) == atCap, "at the cap: written")
let sent = P.Sent(text: "mine", changeCount: 41)
let echo = Wire.encode(Clipboard(text: "mine"))
check(P.deviceWrites(echo, switchOn: true, hostClipboard: 1, lastSent: sent, changeCount: 41) == nil, "the Mac's echo of what it holds: not written again")
check(P.deviceWrites(echo, switchOn: true, hostClipboard: 1, lastSent: sent, changeCount: 42) == "mine", "the same text after the clipboard changed: written")
check(P.deviceWrites(fromMac, switchOn: true, hostClipboard: 1, lastSent: sent, changeCount: 41) == "from the Mac", "other text: written")

// Sill's window not in front (2026-12-30): what the person copied here since it left is not replaced.
check(!P.keepsOwnCopy(left: nil, changeCount: 8, wrote: nil, empty: false, remote: false), "in front, the newest copy wins")
check(!P.keepsOwnCopy(left: 5, changeCount: 5, wrote: nil, empty: false, remote: false), "away, nothing copied here since: the Mac's is written, as ever")
check(P.keepsOwnCopy(left: 5, changeCount: 6, wrote: nil, empty: false, remote: false), "away, an address copied in Messages stands")
check(P.keepsOwnCopy(left: 5, changeCount: 6, wrote: 4, empty: false, remote: false), "also after a copy of the Mac's from before")
check(!P.keepsOwnCopy(left: 5, changeCount: 6, wrote: 6, empty: false, remote: false), "away, the Mac's own copy is replaced by its next")
check(P.keepsOwnCopy(left: 5, changeCount: 7, wrote: 6, empty: false, remote: false), "but not what the person copied after it")
check(!P.keepsOwnCopy(left: 5, changeCount: 7, wrote: 6, empty: true, remote: false) && !P.keepsOwnCopy(left: 5, changeCount: 2, wrote: nil, empty: true, remote: false), "nothing there, nothing to lose")
check(P.keepsOwnCopy(left: 5, changeCount: 1, wrote: nil, empty: false, remote: false), "a count that began again is a copy too")
check(!P.keepsOwnCopy(left: 5, changeCount: 6, wrote: nil, empty: false, remote: true), "what Universal Clipboard brought is the Mac's own, as ever")
check(P.landed(before: 5, after: 6) && !P.landed(before: 5, after: 5), "a write iOS did not take is no copy of the Mac's")
do {
    // 3,000 random stays away: a person who copies, a Mac that copies, copies that expire. Theirs is never replaced, and
    // while they have copied nothing the clipboard always holds the Mac's newest.
    var g = SystemRandomNumberGenerator(), lost = 0, missed = 0, kept = 0, written = 0
    for _ in 0..<3_000 {
        var count = Int.random(in: 0...50, using: &g), wrote: Int?, empty = Bool.random(using: &g), theirs = false, macs: Int?
        let left = count
        for step in 0..<12 {
            switch Int.random(in: 0...3, using: &g) {
            case 0: count += 1; empty = false; theirs = true
            case 1 where wrote == count: empty = true       // the Mac's copy expires
            default:
                if P.keepsOwnCopy(left: left, changeCount: count, wrote: wrote, empty: empty, remote: false) { kept += 1; if !theirs { missed += 1 } }
                else { if theirs, !empty { lost += 1 }; count += 1; wrote = count; empty = false; macs = step; written += 1; theirs = false }
            }
            if !theirs, let macs, macs == step, wrote != count { missed += 1 }
        }
    }
    check(lost == 0 && missed == 0 && kept > 1_000 && written > 1_000, "3,000 random stays away: \(kept) copies of the person's own kept, \(lost) lost; \(written) of the Mac's written, \(missed) missed")
}

// MARK: - The device: the chip

// Every case of the rule: the count below, at and above the one dealt with (or none), what is there, whose it is.
func chipAt(connected: Bool = true, host: Int? = 2, on: Bool = true, images: Bool = false, count: Int = 6, handled: Int? = 5, gone: Bool = false,
            types: [String] = ["public.utf8-plain-text"], text: Bool = true, image: Bool = false, reads: inout [String]) -> P.ChipLook {
    var seen: [String] = []
    let look = P.chipLook(connected: connected, hostClipboard: host, switchOn: on, imagesOn: images, changeCount: count, handled: handled, ownGone: gone,
                          types: { seen.append("types"); return types }, hasStrings: { seen.append("text"); return text },
                          hasImages: { seen.append("image"); return image })
    reads = seen
    return look
}
let ownText = ["public.utf8-plain-text"], remoteText = ["public.utf8-plain-text", "com.apple.is-remote-clipboard"]
let secretText = ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]
for connected in [false, true] {
    for host in [nil, 0, 1, 2] as [Int?] {
        for on in [false, true] {
            for images in [false, true] {
                for handled in [nil, 5, 6, 7, 41] as [Int?] {
                    for (types, whose) in [(ownText, "own"), (remoteText, "remote"), (secretText, "secret")] {
                        for has in [false, true] {
                            for image in [false, true] {
                                var reads: [String] = []
                                let got = chipAt(connected: connected, host: host, on: on, images: images, handled: handled, types: types,
                                                 text: has, image: image, reads: &reads)
                                let sharing = connected && (host ?? 0) >= 1 && on
                                let want: P.ChipLook
                                if !sharing { want = .skip(.notSharing) }
                                else if handled == nil { want = .skip(.firstLook) }
                                else if handled == 6 { want = .skip(.dealtWith) }
                                else if handled != 5 { want = .skip(.restarted) }
                                else if whose == "remote" { want = .skip(.remote) }
                                else if whose == "secret" { want = .skip(.concealed) }
                                else if has { want = .offer(.text) }
                                else if image && images && host == 2 { want = .offer(.image) }
                                else { want = .skip(.nothingToSend) }
                                let what = "chip: connected \(connected), host \(host as Any), switch \(on), Include Images \(images), handled \(handled as Any), \(whose), text \(has), image \(image)"
                                check(got == want, "\(what): \(got)")
                                check(reads.isEmpty == !(sharing && handled == 5), "\(what): the kinds looked at only for a new count: \(reads)")
                            }
                        }
                    }
                }
            }
        }
    }
}
// Noah's log of 2026-12-22: iOS had started its count again (38 after 41): not new, and compared with 38 from then on.
var logReads: [String] = []
check(chipAt(count: 38, handled: 41, reads: &logReads) == .skip(.restarted) && logReads.isEmpty, "change 38, handled 41: no chip")
check(chipAt(count: 39, handled: 38, reads: &logReads) == .offer(.text), "the next copy after it: the chip")
check(P.concealedType == "org.nspasteboard.ConcealedType", "the type a password manager marks a secret with")
for reason in [P.ChipSkip.firstLook, .restarted, .remote, .concealed] { check(reason.dealsWithIt, "\(reason): dealt with") }
for reason in [P.ChipSkip.notSharing, .dealtWith, .nothingToSend] { check(!reason.dealsWithIt, "\(reason): a switch turned on can still offer it") }
// The Mac's copy Sill wrote goes after ten minutes, and the count can go back with it (the simulator: 3, then 1): a
// copy made after that is new whatever its count, and still nothing of another device's, no secret and no emptiness.
for count in [1, 40, 41, 42] {
    check(chipAt(count: count, handled: 41, gone: true, reads: &logReads) == .offer(.text), "change \(count) after the Mac's copy (41) went: the chip")
    check(chipAt(count: count, handled: 41, gone: true, types: remoteText, reads: &logReads) == .skip(.remote), "change \(count) after it went, another device's: none")
    check(chipAt(count: count, handled: 41, gone: true, types: secretText, reads: &logReads) == .skip(.concealed), "change \(count) after it went, a secret: none")
    check(chipAt(count: count, handled: 41, gone: true, types: [], text: false, reads: &logReads) == .skip(.nothingToSend), "change \(count) after it went, nothing there: none")
}
check(!P.ownIsGone(until: nil, now: 1e12) && !P.ownIsGone(until: 100, now: 99) && !P.ownIsGone(until: 100, now: 100) && P.ownIsGone(until: 100, now: 100.1),
      "the Mac's copy gone: after its time, and only when it was the last thing dealt with")
// One copy's chip: seen for 5 s it is not offered again, and its 20 s are one, however often Sill is left.
check(P.chipSeen == 5 && P.chipWasSeen(shownFor: 5) && P.chipWasSeen(shownFor: 19) && !P.chipWasSeen(shownFor: 4.9), "seen: 5 s on screen")
check(P.chipStartsAt(changeCount: 6, spent: nil) == 0, "a copy never offered: from 0")
check(P.chipStartsAt(changeCount: 6, spent: (6, 3.5)) == 3.5, "the same copy again: from where it was")
check(P.chipStartsAt(changeCount: 7, spent: (6, 3.5)) == 0, "another copy: from 0")
// A device's clipboard at random, its owner known: the chip shows exactly for what the person copied here since
// the last look that dealt with it, and never twice.
do {
    struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }
    var rng = Rng(s: 20261222), offers = 0, wrong = 0
    for _ in 0..<5000 {
        var count = Int.random(in: 0...50, using: &rng), handled: Int? = nil, types: [String] = [], text = false
        var fresh = false       // the person's own, sendable, copied here since Sill last dealt with the clipboard
        var baseline = false    // Sill has a count it can compare with
        var ownThere = false    // the Mac's copy Sill wrote is what is there
        var own = false         // it is the last thing Sill dealt with
        var gone = false        // and iOS has taken it away since
        for _ in 0..<30 {
            let event = Int.random(in: 0..<9, using: &rng)
            if event < 5 { ownThere = false }
            switch event {
            case 0, 1: count += Int.random(in: 1...2, using: &rng); types = ownText; text = true; fresh = true
            case 2: count += 1; types = remoteText; text = true; fresh = false
            case 3: count += 1; types = []; text = false; fresh = false                       // cleared, or a code that expired
            case 4: count += 1; types = secretText; text = true; fresh = false
            case 5: count += 1; types = ownText; text = true; fresh = false; handled = count; baseline = true   // Sill wrote the Mac's
                ownThere = true; own = true; gone = false
            case 6 where count > 3: count = Int.random(in: 0..<max(1, min(count, handled ?? count)), using: &rng); if !gone { baseline = false }
            case 7 where ownThere:              // its ten minutes are up, and the count can go back with it
                count = Int.random(in: 0...count, using: &rng); types = []; text = false; ownThere = false; gone = own; baseline = own
            default: break
            }
            guard Bool.random(using: &rng) else { continue }
            var reads: [String] = []
            let look = chipAt(count: count, handled: handled, gone: gone, types: types, text: text, reads: &reads)
            var offered = false
            if case .offer = look { offered = true }
            // Never for anything else; and never missed but where iOS started its count again, or before the first look.
            if offered && !fresh || !offered && fresh && baseline { wrong += 1 }
            if offered { offers += 1; handled = count; fresh = false; own = false; gone = false }      // Paste, dismissed or seen
            if case .skip(let why) = look, why.dealsWithIt { handled = count; fresh = false; own = false; gone = false }
            // Counts that meet by chance once iOS started again: that one copy is missed, and the next is not.
            if handled == count, !gone { baseline = true; fresh = false }
        }
    }
    check(wrong == 0 && offers > 5000, "a device's clipboard at random: \(wrong) wrong looks, \(offers) offers")
}
// The chip's 20 s run only while it is on screen, Sill active and VoiceOver off (the review's finding:
// it ran out unseen under the tour or the Settings panel, and for VoiceOver in 20 s, and the copy then
// counted as dealt with).
for onScreen in [false, true] {
    for active in [false, true] {
        for voiceOver in [false, true] {
            check(P.chipCounts(onScreen: onScreen, active: active, voiceOver: voiceOver) == (onScreen && active && !voiceOver),
                  "the chip's time: on screen \(onScreen), active \(active), VoiceOver \(voiceOver)")
        }
    }
}
check(C.chipAnnouncement(mac: "Mac mini") == "Paste on Mac mini is available, near the bar.", "VoiceOver told when the chip shows")
check(P.looksAtSessionStart(activatedAt: nil, now: 100) == false, "no activation: no look")
check(P.looksAtSessionStart(activatedAt: 100, now: 100) && P.looksAtSessionStart(activatedAt: 100, now: 115), "within 15 s: the look")
check(!P.looksAtSessionStart(activatedAt: 100, now: 115.01), "after 15 s: none")
check(!P.looksAtSessionStart(activatedAt: 100, now: 99.9), "before the activation (a clock that went back): none")
check(P.activationWindow == 15 && P.chipLifetime == 20 && P.noteLifetime == 3 && P.deviceExpiry == 600 && P.lookInterval == 0.25,
      "the times: 15 s, 20 s, 3 s, 10 minutes, four looks a second")

check(P.deviceSends(["abc"], connected: true, hostClipboard: 1, switchOn: true) == .send(P.payload(text: "abc")!), "Paste sends the text")
check(P.deviceSends(["", "b", "c"], connected: true, hostClipboard: 1, switchOn: true) == .send(P.payload(text: "b")!), "the first that is not empty")
check(P.deviceSends([], connected: true, hostClipboard: 1, switchOn: true) == .nothing && P.deviceSends([""], connected: true, hostClipboard: 1, switchOn: true) == .nothing,
      "nothing to send")
check(P.deviceSends([atCap + "a"], connected: true, hostClipboard: 1, switchOn: true) == .tooLong, "over 256 KB: too long, nothing sent")
check(P.deviceSends([controls], connected: true, hostClipboard: 1, switchOn: true) == .tooLong, "JSON over 1 MiB: too long")
check(P.deviceSends(["abc"], connected: false, hostClipboard: 1, switchOn: true) == .nothing, "not connected: nothing")
check(P.deviceSends(["abc"], connected: true, hostClipboard: nil, switchOn: true) == .nothing, "a Mac that does not take it: nothing")
check(P.deviceSends(["abc"], connected: true, hostClipboard: 1, switchOn: false) == .nothing, "the switch off: nothing")

// A Paste's receipt: a ping after the text whose pong says the Mac has read it. The review's finding:
// "Sent" came as the text was handed over, and a dead connection lost it while the copy counted as dealt
// with. Its payload must never pass for an ordinary ping's (8 bytes: the time it went) or a move's fence
// ping's (8 bytes), nor they for it.
check(P.receiptLength == 16 && P.receiptLength != 8, "a receipt's payload: 16 bytes, never a ping's 8")
check(P.receiptWait(worstRttMs: nil) == 4 && P.receiptWait(worstRttMs: 0) == 4 && P.receiptWait(worstRttMs: 1000) == 4,
      "it waits 4 s while the round trip is a second or less")
check(P.receiptWait(worstRttMs: 2500) == 10 && P.receiptWait(worstRttMs: 1001) > 4, "and four times the worst round trip above that")
// …and the message's bytes at 2 Mbit/s on top (#300's D5: an image's 11 MB took more than 4 s on any uplink under
// 23 Mbit/s, so "Didn’t reach…" came though it arrived, and ⌘V never went).
let imageJSON = P.payload(image: atImageCap)!.count
check(P.receiptFloorBytesPerSecond == 250_000, "the floor: 2 Mbit/s")
check(abs(P.receiptWait(worstRttMs: nil, bytes: imageJSON) - (4 + Double(imageJSON) / 250_000)) < 1e-9 && P.receiptWait(worstRttMs: nil, bytes: imageJSON) > 48,
      "an 8 MiB image waits 4 s and its 11 MB at 2 Mbit/s: \(P.receiptWait(worstRttMs: nil, bytes: imageJSON)) s")
check(P.receiptWait(worstRttMs: 2500, bytes: 250_000) == 11, "the round trip's part and the bytes' add up")
check(P.receiptWait(worstRttMs: 50, bytes: 20) < 4.001, "a short text waits as before")
check(P.sendingNoteBytes == 256 * 1024 && P.showsSending(bytes: imageJSON) && P.showsSending(bytes: 256 * 1024 + 1)
      && !P.showsSending(bytes: 256 * 1024) && !P.showsSending(bytes: 30),
      "a Paste over 256 KB of JSON says Sending… until its receipt; a text does not")
check(C.notSent(mac: "Mac mini") == "Didn’t reach Mac mini. Try Paste again.", "no receipt in time: the note")

// Paste right away (2026-10-29; Noah: "still doesn't automatically Cmd+V"): with the device's switch on, a
// Paste's receipt also presses ⌘V on the Mac. Only on a receipt that came in time, only while something
// streams (the Mac drops input with nowhere to land), only while the Mac's last list still says it shares
// its clipboard (the review: a Mac whose switch went off while the text was on its way dropped the text
// and echoed the receipt's ping all the same), never while the tour shows (the review: that condition was
// the device's alone, where no check reached it), never with the switch off; no receipt, no ⌘V.
for rightAway in [false, true] {
    for late in [false, true] {
        for streaming in [false, true] {
            for hostClipboard in [nil, 0, 1, 2] as [Int?] {
                for tourShows in [false, true] {
                    check(P.pastesOnReceipt(rightAway: rightAway, late: late, streaming: streaming, hostClipboard: hostClipboard, tourShows: tourShows)
                          == (rightAway && !late && streaming && (hostClipboard ?? 0) >= 1 && !tourShows),
                          "⌘V on a receipt: switch \(rightAway), late \(late), streaming \(streaming), the Mac's clipboard \(hostClipboard.map(String.init) ?? "nil"), tour \(tourShows)")
                }
            }
        }
    }
}
check(P.pasteKey == 0x19, "⌘V's key: V (HID usage 0x19)")
check(P.pasteDelay > 0 && P.pasteDelay <= 0.1,
      "⌘V a few tens of milliseconds after the receipt, never right behind it (the Mac's write is on a queue of its own): \(P.pasteDelay) s")
check(P.receiptNote(pasted: true, mac: "Mac mini") == (text: "Pasted on Mac mini.", spoken: "Pasted on Mac mini."), "the note after ⌘V")
check(P.receiptNote(pasted: false, mac: "Mac mini") == (text: C.sent(mac: "Mac mini"), spoken: C.sentSpoken(mac: "Mac mini")),
      "the note without ⌘V: today's words, written and spoken")

check(P.chipCorner(landscape: true, linkLineShown: false) == .topTrailing, "sideways: under the bar")
check(P.chipCorner(landscape: true, linkLineShown: true) == .bottomTrailing, "sideways with the link's line at the top: the bottom corner")
check(P.chipCorner(landscape: false, linkLineShown: false) == .bottomTrailing && P.chipCorner(landscape: false, linkLineShown: true) == .bottomTrailing,
      "upright: above the window bar or row 1")

// MARK: - Words

check(C.cap == "256 KB", "the cap in words: \(C.cap)")
check(C.chipTitle(mac: "Mac mini") == "Paste on Mac mini", "the chip's title")
check(C.chipSubtitle == "Then press ⌘V there.", "its subtitle")
check(C.chipSpoken(mac: "Mac mini", device: "iPad") == "Paste on Mac mini. Sends the text you copied on this iPad to Mac mini’s clipboard. Then press Command-V there.",
      "its spoken label")
check(C.pasteHint(mac: "Mac mini", device: "iPhone") == "Sends the text you copied on this iPhone to Mac mini’s clipboard.", "the Paste button's hint")
check(C.sent(mac: "Mac mini") == "Sent to Mac mini’s clipboard. Press ⌘V there." && C.sentSpoken(mac: "Mac mini") == "Sent to Mac mini’s clipboard. Press Command-V there.",
      "the confirmation, written and spoken")
check(C.tooLong(mac: "Mac mini") == "Too long to send: Mac mini takes up to 256 KB of text.", "too long")
check(C.switchTitle == "Share Clipboard" && C.rowTitle(mac: "Mac mini") == "Paste on Mac mini" && C.dismiss == "Dismiss", "the switch, the row, Dismiss")
check(C.footnote(on: true, mac: "Mac mini", device: "iPad") == "Text you copy on Mac mini is ready to paste on this iPad. To paste on Mac mini, copy text here, tap Paste, then press ⌘V there.",
      "the footnote, on")
check(C.footnote(on: false, mac: "Mac mini", device: "iPhone") == "Nothing you copy goes between this iPhone and Mac mini while this is off.", "the footnote, off")
// Paste right away's words: with the switch on they say where the text goes; with it off, today's.
check(C.chipSubtitle(rightAway: true) == "Where the cursor is.", "the chip's subtitle with the switch on")
check(C.chipSubtitle(rightAway: true).count <= C.chipSubtitle.count,
      "…no longer than today's, which the chip holds on a 375 pt iPhone at xLarge text (the review: \"It goes where the cursor is.\" was cut short there)")
check(C.chipSubtitle(rightAway: false) == C.chipSubtitle && C.chipSubtitle == "Then press ⌘V there.", "…off: today's")
check(C.chipSpoken(mac: "Mac mini", device: "iPad", rightAway: true) == "Paste on Mac mini. Pastes the text you copied on this iPad where Mac mini’s cursor is.",
      "the chip's spoken label with the switch on: no Command-V to press")
check(C.chipSpoken(mac: "Mac mini", device: "iPad", rightAway: false) == C.chipSpoken(mac: "Mac mini", device: "iPad"), "…off: today's")
check(C.pasteHint(mac: "Mac mini", device: "iPhone", rightAway: true) == "Pastes the text you copied on this iPhone where Mac mini’s cursor is.",
      "the Paste button's hint with the switch on")
check(C.pasteHint(mac: "Mac mini", device: "iPhone", rightAway: false) == C.pasteHint(mac: "Mac mini", device: "iPhone"), "…off: today's")
check(C.pasted(mac: "Mac mini") == "Pasted on Mac mini.", "the note after ⌘V")
check(C.rightAwayTitle(mac: "Mac mini") == "Paste on Mac mini Right Away", "the switch under Share Clipboard")
check(C.footnote(on: true, rightAway: true, mac: "Mac mini", device: "iPad")
      == "Text you copy on Mac mini is ready to paste on this iPad. To paste on Mac mini, copy text here and tap Paste: it goes where Mac mini’s cursor is. With Paste on Mac mini Right Away off, Paste only puts it on Mac mini’s clipboard.",
      "the footnote with both on")
check(C.footnote(on: true, rightAway: false, mac: "Mac mini", device: "iPad") == C.footnote(on: true, mac: "Mac mini", device: "iPad"),
      "…with Paste on Mac mini Right Away off: today's")
check(C.footnote(on: false, rightAway: true, mac: "Mac mini", device: "iPad") == C.footnote(on: false, mac: "Mac mini", device: "iPad")
      && C.footnote(on: false, rightAway: false, mac: "Mac mini", device: "iPad") == C.footnote(on: false, mac: "Mac mini", device: "iPad"),
      "…with Share Clipboard off: today's, whatever the switch under it")
check(C.sharesLine(device: "iPad (iPad14,1)") == "Clipboard: iPad (iPad14,1) shares the clipboard.", "the host's line on a subscription")
check(C.stoppedLine(device: "iPad (iPad14,1)") == "Clipboard: iPad (iPad14,1) stopped sharing the clipboard.", "…and on a stop")
check(C.ignoredLine(rate: 3, tooLong: 1, undecodable: 0) == "Clipboard from devices ignored in a minute: 3 from devices sending more than 4 a second, 1 longer than 256 KB.",
      "the ignored line")
check(C.ignoredLine(rate: 0, tooLong: 0, undecodable: 2) == "Clipboard from devices ignored in a minute: 2 that did not decode.", "…with one count")
check(C.ignoredLine(rate: 0, tooLong: 0, undecodable: 0, images: 1) == "Clipboard from devices ignored in a minute: 1 image while Include images is off."
      && C.ignoredLine(rate: 1, tooLong: 0, undecodable: 0, images: 3) == "Clipboard from devices ignored in a minute: 1 from devices sending more than 4 a second, 3 images while Include images is off.",
      "…images while Include images is off")
check(C.sharesLine(device: "iPad", images: true) == "Clipboard: iPad shares the clipboard, images too." && C.sharesLine(device: "iPad", images: false) == C.sharesLine(device: "iPad"),
      "the subscription's line says images when it takes them")
check(C.imagesLine(device: "iPad", images: true) == "Clipboard: iPad takes images too now." && C.imagesLine(device: "iPad", images: false) == "Clipboard: iPad takes no images now.",
      "…and when its Include Images moves")
// Images' words on the device (generation 2; #300's D11: they said text alone, or "Too big" for an image that
// could not be read).
check(C.imagesTitle == "Include Images", "the device's switch")
check(C.imagesNote(on: true, mac: "Mac mini", device: "iPad") == "Images you copy on Mac mini come to this iPad too, and Paste can send an image you copied here. A big one is made smaller to fit 8 MB (2 MB away from home) and takes a moment to arrive.",
      "its words, on")
check(C.imagesNote(on: false, mac: "Mac mini", device: "iPad") == "With Include Images on, images you copy on Mac mini come to this iPad too, and Paste can send an image you copied here.",
      "its words, off")
check(C.footnote(on: true, rightAway: true, images: nil, mac: "Mac mini", device: "iPad") == C.footnote(on: true, rightAway: true, mac: "Mac mini", device: "iPad")
      && C.footnote(on: true, rightAway: false, images: nil, mac: "Mac mini", device: "iPad") == C.footnote(on: true, rightAway: false, mac: "Mac mini", device: "iPad"),
      "the group's footnote with no Include Images row (a Mac taking none): as before")
check(C.footnote(on: true, rightAway: true, images: true, mac: "Mac mini", device: "iPad")
      == C.footnote(on: true, rightAway: true, mac: "Mac mini", device: "iPad") + " " + C.imagesNote(on: true, mac: "Mac mini", device: "iPad")
      && C.footnote(on: true, rightAway: false, images: false, mac: "Mac mini", device: "iPad")
      == C.footnote(on: true, rightAway: false, mac: "Mac mini", device: "iPad") + " " + C.imagesNote(on: false, mac: "Mac mini", device: "iPad"),
      "…with the row: the text's words, then Include Images'")
check(C.footnote(on: false, rightAway: true, images: true, mac: "Mac mini", device: "iPad") == C.footnote(on: false, mac: "Mac mini", device: "iPad"),
      "…with Share Clipboard off: its words alone, whatever the switches under it")
check(C.chipSpoken(mac: "Mac mini", device: "iPad", images: true) == "Paste on Mac mini. Sends the text or image you copied on this iPad to Mac mini’s clipboard. Then press Command-V there."
      && C.chipSpoken(mac: "Mac mini", device: "iPad", rightAway: true, images: true) == "Paste on Mac mini. Pastes the text or image you copied on this iPad where Mac mini’s cursor is."
      && C.chipSpoken(mac: "Mac mini", device: "iPad", rightAway: false, images: true) == C.chipSpoken(mac: "Mac mini", device: "iPad", images: true),
      "the chip's spoken words with images")
check(C.pasteHint(mac: "Mac mini", device: "iPhone", images: true) == "Sends the text or image you copied on this iPhone to Mac mini’s clipboard."
      && C.pasteHint(mac: "Mac mini", device: "iPhone", rightAway: true, images: true) == "Pastes the text or image you copied on this iPhone where Mac mini’s cursor is.",
      "the Paste button's hint with images")
check(C.imageTooBig(mac: "Mac mini") == "Too big to send: Mac mini takes images up to 8 MB." && C.imageTooBig(mac: "Mac mini", away: true) == "Too big to send: Mac mini takes images up to 2 MB away from home.",
      "too big, at home and away")
check(C.imageUnreadable == "Couldn’t send the image you copied: it couldn’t be read.", "an image that could not be read")
check(C.sending(mac: "Mac mini") == "Sending to Mac mini…" && C.sendingSpoken(mac: "Mac mini") == "Sending to Mac mini.", "a big Paste on its way")
let words = [C.chipTitle(mac: "M"), C.chipSubtitle, C.chipSpoken(mac: "M", device: "iPad"), C.pasteHint(mac: "M", device: "iPad"), C.sent(mac: "M"),
             C.sentSpoken(mac: "M"), C.tooLong(mac: "M"), C.switchTitle, C.rowTitle(mac: "M"), C.footnote(on: true, mac: "M", device: "iPad"),
             C.footnote(on: false, mac: "M", device: "iPad"), C.sharesLine(device: "d"), C.stoppedLine(device: "d"), C.ignoredLine(rate: 1, tooLong: 1, undecodable: 1),
             C.macFootnote, C.macAccessButton, C.notSent(mac: "M"), C.chipAnnouncement(mac: "M"),
             C.chipSubtitle(rightAway: true), C.chipSpoken(mac: "M", device: "iPad", rightAway: true),
             C.pasteHint(mac: "M", device: "iPad", rightAway: true), C.pasted(mac: "M"), C.rightAwayTitle(mac: "M"),
             C.footnote(on: true, rightAway: true, mac: "M", device: "iPad"),
             C.macImagesTitle, C.macImagesFootnote, C.imagesTitle, C.imagesNote(on: true, mac: "M", device: "iPad"),
             C.imagesNote(on: false, mac: "M", device: "iPad"), C.chipSpoken(mac: "M", device: "iPad", rightAway: true, images: true),
             C.imageTooBig(mac: "M"), C.imageTooBig(mac: "M", away: true), C.imageUnreadable, C.sending(mac: "M"), C.sendingSpoken(mac: "M"),
             C.sharesLine(device: "d", images: true), C.imagesLine(device: "d", images: true), C.imagesLine(device: "d", images: false),
             C.ignoredLine(rate: 0, tooLong: 0, undecodable: 0, images: 2)]
    + [P.MacAccess.allowed, .notAsked, .asks, .denied].flatMap { [C.macAccessWarning($0), C.macAccessHint($0), C.macAccessLine($0)].compactMap { $0 } }
check(words.allSatisfy { !$0.contains("—") && !$0.contains("–") }, "no dashes in the words")
check(words.allSatisfy { !$0.contains("'") && !$0.contains("\"") }, "typographic quotes only: \(words.filter { $0.contains("'") || $0.contains("\"") })")

// MARK: - Model 1: the device's subscription against the host's view of it

// Random sessions: the Mac's setting on and off (its list says 1 or nothing), the device's switch on
// and off. The device follows deviceSubscription; a model host subscribes it on any kind 32, drops
// it on stop, and forgets every subscription when its setting goes off. After every step the two
// agree, the device is subscribed exactly while both are on, and nothing went to a host that did
// not take it.
var rng = SystemRandomNumberGenerator()
var modelFailures = 0
for _ in 0..<5_000 {
    var hostOn = Bool.random(using: &rng), switchOn = Bool.random(using: &rng)
    var deviceSubscribed = false, hostSubscribed = false
    for _ in 0..<Int.random(in: 1...30, using: &rng) {
        if Bool.random(using: &rng) {
            hostOn.toggle()
            if !hostOn { hostSubscribed = false }        // the host forgets them all
        } else {
            switchOn.toggle()
        }
        let step = P.deviceSubscription(hostClipboard: hostOn ? P.generation : nil, switchOn: switchOn, subscribed: deviceSubscribed)
        if step.send != .none {
            if !hostOn { modelFailures += 1; break }    // a kind 32 to a host that did not say it takes it
            let payload = step.send == .subscribe ? P.subscription(images: Bool.random(using: &rng)) : P.stopping
            switch P.fromDevice(payload) {
            case .subscribe, .set, .setImage: hostSubscribed = true
            case .stop: hostSubscribed = false
            case .refuse: modelFailures += 1
            }
        }
        deviceSubscribed = step.subscribed
        if deviceSubscribed != hostSubscribed || deviceSubscribed != (hostOn && switchOn) { modelFailures += 1; break }
    }
}
check(modelFailures == 0, "5,000 random sessions: the device's subscription and the host's agree (\(modelFailures) wrong)")

// MARK: - Model 1b: the same, quickly, with the rate

// The switch flipped several times a second, a Paste now and then while it is on, the Mac's setting
// going off and on. The host takes each message by hostReceives, as HostClipboard does. Whatever the
// timing, the host never has the device subscribed while its switch is off: a stop is never lost to
// the rate (the review's finding). A subscription past the rate may be refused (the device then gets
// nothing until it subscribes again: it fails closed).
var quickFailures = 0
var refusedSubscriptions = 0
for _ in 0..<5_000 {
    var hostOn = true, switchOn = Bool.random(using: &rng)
    var deviceSubscribed = false, hostSubscribed = false
    var arrivals: [Double] = [], now = 0.0
    for _ in 0..<Int.random(in: 1...40, using: &rng) {
        now += Double.random(in: 0...0.4, using: &rng)
        var payload: Data? = nil
        switch Int.random(in: 0..<8, using: &rng) {
        case 0:
            hostOn.toggle()
            if !hostOn { hostSubscribed = false; arrivals = [] }     // setEnabled(false) forgets them all
        case 1:
            // A Paste: only with the switch on, to a Mac that takes the clipboard (deviceSends).
            if case .send(let p) = P.deviceSends(["pasted"], connected: true, hostClipboard: hostOn ? P.generation : nil, switchOn: switchOn) { payload = p }
        default:
            switchOn.toggle()
        }
        let step = P.deviceSubscription(hostClipboard: hostOn ? P.generation : nil, switchOn: switchOn, subscribed: deviceSubscribed)
        deviceSubscribed = step.subscribed
        if step.send != .none { payload = step.send == .subscribe ? P.subscription(images: Bool.random(using: &rng)) : P.stopping }
        if let payload {
            if !hostOn { quickFailures += 1; break }               // a kind 32 to a host that did not say it takes it
            let got = P.hostReceives(payload, arrivals: arrivals, now: now)
            arrivals = got.kept
            switch got.ask {
            case .subscribe, .set, .setImage: hostSubscribed = true
            case .stop: hostSubscribed = false
            case .refuse(.rate): if step.send == .subscribe { refusedSubscriptions += 1 }
            case .refuse: quickFailures += 1
            }
        }
        if hostSubscribed && !(hostOn && switchOn) { quickFailures += 1; break }   // copies to a device whose switch is off
    }
}
check(quickFailures == 0, "5,000 quick sessions: never subscribed at the host while the device's switch is off (\(quickFailures) wrong)")
check(refusedSubscriptions > 0, "…and the model reached the rate (\(refusedSubscriptions) subscriptions refused)")

// MARK: - Model 2: a host with several devices

// Three devices subscribe; the Mac's pasteboard changes (plain copies, Universal Clipboard's, the
// host's own writes) and devices send text, and macOS's answer on reads changes, in random order. The
// host follows hostDecides, fromDevice, forward and accessStep, as HostClipboard does. Every subscriber
// must get every plain Mac copy made while it subscribed and macOS allowed every read, and every other
// device's text; never its own text, never a copy from another device, never a copy made while macOS asked or
// denied, and the host must never send its own write again.
var hostFailures = 0
var accessWaits = 0
for run in 0..<2_000 {
    let devices = 3
    var subscribed = Set<Int>()
    var received = [[String]](repeating: [], count: devices)
    var expected = [[String]](repeating: [], count: devices)
    var count = 100, own: Int? = nil, launch = "launch-\(run)"
    var board: (types: [String], text: String?, marker: String?) = (plain, "before", nil)
    var seen = count
    var access = P.MacAccess.allowed
    var lastAccess: P.MacAccess? = .allowed      // the count was taken as seen while macOS allowed it
    // A copy goes while macOS allows every read and the host has looked since it began to: the first
    // look after it allows again takes the count as seen, and a copy made in that moment with it
    // (a quarter of a second at most) stays on the Mac.
    func goes() -> Bool { access == .allowed && lastAccess.map(P.hostLooks) != false }
    func look() {
        let step = P.accessStep(was: lastAccess, now: access)
        lastAccess = access
        switch step {
        case .wait: accessWaits += 1; return    // nothing read
        case .takeAsSeen: seen = count; return  // what was copied meanwhile is never sent
        case .look: break
        }
        guard count != seen else { return }
        seen = count
        let b = board
        if case .send(let payload) = P.hostDecides(types: b.types, changeCount: count, ownChangeCount: own, launchID: launch,
                                                   ownMarker: { b.marker }, text: { b.text }) {
            let t = text(of: payload)!
            for d in subscribed.sorted() { received[d].append(t) }
        }
    }
    for step in 0..<Int.random(in: 1...40, using: &rng) {
        switch Int.random(in: 0..<8, using: &rng) {
        case 0:   // a device subscribes
            let d = Int.random(in: 0..<devices, using: &rng)
            if case .subscribe = P.fromDevice(P.subscription(images: Bool.random(using: &rng))) { subscribed.insert(d) }
        case 1:   // a device stops
            let d = Int.random(in: 0..<devices, using: &rng)
            if case .stop = P.fromDevice(P.stopping) { subscribed.remove(d) }
        case 2:   // a plain copy on the Mac: it goes only while macOS allows every read
            count += 1
            let t = "copy \(step)"
            board = (plain, t, nil)
            if goes() { for d in subscribed { expected[d].append(t) } }
            look()
        case 3:   // a copy from another device through Universal Clipboard
            count += 1
            board = (plain + [P.remoteClipboardType], "secret \(step)", nil)
            look()
        case 4:   // a device sends text: the Mac's clipboard is set (marked as the host's own), the others told
            let d = Int.random(in: 0..<devices, using: &rng)
            let t = "from \(d) at \(step)"
            guard case .set(let got) = P.fromDevice(P.payload(text: t)!) else { hostFailures += 1; continue }
            subscribed.insert(d)
            count += 1
            board = (plain + [P.ownType], got, launch)
            own = count
            if Bool.random(using: &rng) { seen = count }  // HostClipboard records its own write; without it, its count says so
            for other in P.forward(to: subscribed.sorted(), from: d) {
                received[other].append(got); expected[other].append(got)
            }
        case 5:   // an app clears the pasteboard, the host looks before it writes, then the write
            count += 1
            board = ([], nil, nil)
            let t0 = Double(step)
            if !P.hostWaits(types: board.types, firstLook: t0, now: t0) { look() }   // it waits: no look taken
            let t = "slow copy \(step)"
            board = (plain, t, nil)
            if goes() { for d in subscribed { expected[d].append(t) } }
            look()
        case 6:   // macOS's answer on reads changes (System Settings, or its first alert)
            access = [.allowed, .notAsked, .asks, .denied].randomElement(using: &rng)!
        default:  // the host looks (again)
            look()
        }
    }
    look()
    for d in 0..<devices where received[d] != expected[d]
        || received[d].contains(where: { $0.hasPrefix("secret") || $0.hasPrefix("from \(d) ") }) {
        hostFailures += 1
    }
}
check(hostFailures == 0, "2,000 random runs of three devices: each got exactly the Mac's plain copies made while macOS allowed reads, and the others' text (\(hostFailures) wrong)")
check(accessWaits > 0, "…and macOS asked or denied in some (\(accessWaits) looks read nothing)")

// MARK: - Model 3: paste right away

// Random Pastes: the switch on or off at the tap and moved while the receipt is on its way, the receipt in
// time, late (after "Didn’t reach…") or never, something streaming or not when it comes, the tour shown
// or not, and the Mac's
// Share clipboard with devices going off while a text is on its way (the review's finding: the Mac reads
// the text and drops it, HostClipboard, but echoes the ping all the same, and the list without
// `clipboard` it sends as the switch goes off reaches the device before that receipt) and coming back on.
// At the tap the device asks deviceSends, at the receipt pastesOnReceipt and receiptNote, as
// StreamClient+Clipboard does. ⌘V goes once for each Paste whose receipt came in time with the switch on,
// something streaming, the Mac still sharing and no tour, never for a Paste without a receipt, never with the
// switch off, never twice; its note says "Pasted" exactly when it went, and what it pastes is always the
// text that Paste sent (the Mac wrote it before it echoed the ping that is the receipt). The PR's rule,
// without the Mac's word, failed the last: ⌘V pasted the text the Mac held before.
var pasteFailures = 0, chords = 0, noChords = 0, dropped = 0
for _ in 0..<5_000 {
    var switchOn = Bool.random(using: &rng), streaming = true, macShares = true
    var macHas: [String] = []          // the texts the Mac has written, in order
    var pasted: [String] = []          // what each ⌘V pasted: the Mac's latest text at that moment
    for n in 0..<Int.random(in: 1...12, using: &rng) {
        if Int.random(in: 0..<4, using: &rng) == 0 { switchOn.toggle() }
        if !macShares, Int.random(in: 0..<3, using: &rng) == 0 { macShares = true }   // the Mac's switch on again
        streaming = Int.random(in: 0..<5, using: &rng) != 0
        let text = "paste \(n)"
        // The tap: nothing goes while the Mac's last list does not say it shares its clipboard.
        guard case .send(let payload) = P.deviceSends([text], connected: true, hostClipboard: macShares ? P.generation : nil,
                                                       switchOn: true) else {
            if macShares { pasteFailures += 1 }
            continue
        }
        if Bool.random(using: &rng) { switchOn.toggle() }     // moved while the receipt is on its way
        // The Mac's switch going off while the text is on its way: the text read and dropped, the list
        // without `clipboard` before the receipt.
        let dropsIt = Int.random(in: 0..<6, using: &rng) == 0
        if dropsIt { macShares = false; dropped += 1 }
        guard case .set(let got) = P.fromDevice(payload) else { pasteFailures += 1; continue }
        switch Int.random(in: 0..<3, using: &rng) {
        case 0:   // no receipt: the text may or may not have reached the Mac; no ⌘V, "Didn’t reach…"
            if !dropsIt, Bool.random(using: &rng) { macHas.append(got) }
            noChords += 1
        case let kind:   // 1: in time, 2: late
            if !dropsIt { macHas.append(got) }   // written before the ping is echoed, unless dropped
            let tourShows = Int.random(in: 0..<10, using: &rng) == 0     // Take the Tour while the receipt was on its way
            let goes = P.pastesOnReceipt(rightAway: switchOn, late: kind == 2, streaming: streaming,
                                         hostClipboard: macShares ? P.generation : nil, tourShows: tourShows)
            let note = P.receiptNote(pasted: goes, mac: "M")
            if goes {
                chords += 1
                pasted.append(macHas.last ?? "")
                if macHas.last != text || !(switchOn && kind == 1 && streaming && !dropsIt && !tourShows) { pasteFailures += 1 }
            } else {
                noChords += 1
                if switchOn && kind == 1 && streaming && !dropsIt && !tourShows { pasteFailures += 1 }
            }
            if (note.text == C.pasted(mac: "M")) != goes || (note.text == C.sent(mac: "M")) == goes { pasteFailures += 1 }
        }
    }
    if Set(pasted).count != pasted.count { pasteFailures += 1 }      // never twice
}
check(pasteFailures == 0, "5,000 random runs of Pastes: ⌘V once for each receipt in time with the switch on, something streaming, the Mac still sharing and no tour, pasting that Paste's own text, and only then (\(pasteFailures) wrong)")
check(chords > 0 && noChords > 0 && dropped > 0, "…and the model reached each case (\(chords) ⌘V, \(noChords) without, \(dropped) texts the Mac dropped)")

// MARK: - Model 4: what each subscriber takes, images or not (#300's D1)

// Random sessions of one device: its Share Clipboard and Include Images moving, Pastes of text and of images
// while both allow, as StreamClient+Clipboard sends them (deviceSubscription, subscription(images:), deviceSends,
// deviceSendsImage); the host taking each by hostReceives and keeping what the subscriber takes by
// subscriberTakesImages, as HostClipboard does. At every step a subscribed device takes images at the host
// exactly while its last subscription said so, and the Mac's image goes to it (Include images on at the Mac)
// exactly while its Include Images is on. The pull request's rule (each kind 32's own `accepts`) fails it at
// the first Paste.
var takeFailures = 0, takePastes = 0, takeMoves = 0
for _ in 0..<3_000 {
    var shareOn = true, imagesOn = Bool.random(using: &rng)
    var subscribed = false, said = false
    var hostTakes: Bool? = nil            // nil: not subscribed at the host
    var arrivals: [Double] = [], now = 0.0
    for _ in 0..<Int.random(in: 1...30, using: &rng) {
        now += Double.random(in: 0.6...1.2, using: &rng)   // two messages a step at most: within the rate, which is Model 1b's
        var payloads: [Data] = []
        switch Int.random(in: 0..<6, using: &rng) {
        case 0: shareOn.toggle()
        case 1: imagesOn.toggle(); takeMoves += 1
        case 2:
            if case .send(let p) = P.deviceSends(["text"], connected: true, hostClipboard: 2, switchOn: shareOn) { payloads.append(p); takePastes += 1 }
        default:
            if case .send(let p) = P.deviceSendsImage(png, connected: true, hostClipboard: 2, switchOn: shareOn, imagesOn: imagesOn, away: false) {
                payloads.append(p); takePastes += 1
            }
        }
        let step = P.deviceSubscription(hostClipboard: 2, switchOn: shareOn, subscribed: subscribed, imagesOn: imagesOn, subscribedImages: said)
        subscribed = step.subscribed
        switch step.send {
        case .subscribe: payloads.insert(P.subscription(images: imagesOn), at: 0); said = imagesOn
        case .stop: payloads.insert(P.stopping, at: 0)
        case .none: break
        }
        for payload in payloads {
            let clip = Wire.decode(Clipboard.self, from: payload)
            let got = P.hostReceives(clip, arrivals: arrivals, now: now, imagesOn: true)
            arrivals = got.kept
            switch got.ask {
            case .subscribe, .set, .setImage: hostTakes = P.subscriberTakesImages(clip!, was: hostTakes)
            case .stop: hostTakes = nil
            case .refuse: takeFailures += 1
            }
        }
        // Agreement: subscribed at the host exactly while the device is, taking images exactly while its last
        // subscription said so, and so the Mac's images reach it exactly while its Include Images is on.
        if (hostTakes != nil) != subscribed || (subscribed && (hostTakes != said || said != imagesOn)) { takeFailures += 1; break }
    }
}
check(takeFailures == 0, "3,000 random sessions: the Mac sends a device images exactly while its Include Images is on, whatever it pasted (\(takeFailures) wrong)")
check(takePastes > 0 && takeMoves > 0, "…and the model pasted and moved the switch (\(takePastes) Pastes, \(takeMoves) moves)")

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
