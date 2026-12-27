// A contact sheet of harness photos (photos.py's --sheet): up to twelve photos in rows of four (three where they are
// wider than tall), each fitted into its cell without being enlarged, its file's name under it, a title over them all.
//
//   swiftc -O contactsheet.swift -o contactsheet
//   contactsheet OUT.png TITLE PHOTO.png...
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(("contactsheet: " + message + "\n").data(using: .utf8)!)
    exit(2)
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 3 else { fail("usage: contactsheet OUT.png TITLE PHOTO.png...") }
let photos: [(name: String, image: CGImage)] = arguments.dropFirst(2).map { path in
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("cannot read \(path)") }
    return ((path as NSString).lastPathComponent.replacingOccurrences(of: ".png", with: ""), image)
}

let wide = photos.filter { $0.image.width > $0.image.height }.count * 2 > photos.count
let columns = min(photos.count, wide ? 3 : 4), rows = (photos.count + columns - 1) / columns
let margin = 24, caption = 34, head = 56
let cellWidth = wide ? 760 : 560
// Each row as tall as its tallest photo asks for at the cell's width, 800 at most.
let heights = (0..<rows).map { row in
    photos[(row * columns)..<min(photos.count, (row + 1) * columns)].map { p in
        min(800, Int(Double(p.image.height) * min(1, Double(cellWidth) / Double(p.image.width))))
    }.max() ?? 0
}
let width = margin + columns * (cellWidth + margin)
let height = head + heights.reduce(0) { $0 + $1 + caption + margin }
guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fail("no bitmap") }
context.setFillColor(CGColor(gray: 0.45, alpha: 1))          // neither the app's black nor its white, so its edges show
context.fill(CGRect(x: 0, y: 0, width: width, height: height))
context.interpolationQuality = .high

/// One line of white text, its top `top` from the sheet's top.
func write(_ text: String, x: Int, top: Int, size: CGFloat) {
    let line = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold),
                                                             .foregroundColor: NSColor.white])
    context.textPosition = CGPoint(x: CGFloat(x), y: CGFloat(height - top) - size)
    CTLineDraw(CTLineCreateWithAttributedString(line), context)
}

write(arguments[1], x: margin, top: 14, size: 26)
var top = head
for row in 0..<rows {
    for column in 0..<columns where row * columns + column < photos.count {
        let photo = photos[row * columns + column]
        let w = Double(photo.image.width), h = Double(photo.image.height)
        let scale = min(1, Double(cellWidth) / w, Double(heights[row]) / h)
        let x = margin + column * (cellWidth + margin)
        context.draw(photo.image, in: CGRect(x: Double(x) + (Double(cellWidth) - w * scale) / 2,
                                             y: Double(height - top) - h * scale, width: w * scale, height: h * scale))
        write(photo.name, x: x, top: top + heights[row] + 6, size: 20)
    }
    top += heights[row] + caption + margin
}

guard let image = context.makeImage(),
      let to = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arguments[0]) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fail("cannot make \(arguments[0])") }
CGImageDestinationAddImage(to, image, nil)
if !CGImageDestinationFinalize(to) { fail("cannot write \(arguments[0])") }
