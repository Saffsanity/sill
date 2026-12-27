import AppKit
import SwiftUI

/// The menu bar icon's previews (issue #495), written by -SillRenderPreviews with the others: every drawing in every
/// state as a 1x and as a 2x display shows it (glyphs-1x.png, glyphs-2x.png: each at its own pixels, then enlarged
/// without smoothing, so each pixel can be judged), on a light and a dark menu bar, on one over a blue wallpaper and one
/// over a pale one, and as the bar highlights it while the menu is open; and Settings › General's section in each of its
/// states (pane-menubaricon-<name>).
extension DebugHooks {
    static func renderMenuBarIcons(to out: URL) {
        renderIconSheet(scale: 1, zoom: 5, to: out.appendingPathComponent("glyphs-1x.png"))
        renderIconSheet(scale: 2, zoom: 3, to: out.appendingPathComponent("glyphs-2x.png"))

        let sections: [(name: String, follows: Bool, shown: MenuBarIcon, said: String?, device: String?)] = [
            ("follows", true, .retroSunshine, "retroSunshine", "iPhone"),
            ("follows-nothing-yet", true, .original, nil, nil),
            ("follows-unknown", true, .original, "neonSign", "iPad"),
            ("chosen", false, .windowsill, "retroSunshine", "iPhone"),
        ]
        for sample in sections {
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
                render(Form {
                    MenuBarIconSection(follows: .constant(sample.follows), chosen: .constant(sample.shown), shown: sample.shown,
                                       said: sample.said, device: sample.device)
                }
                .formStyle(.grouped)
                .frame(width: 520)
                .background(Color(nsColor: .windowBackgroundColor)),
                       appearance: appearance, to: out.appendingPathComponent("pane-menubaricon-\(sample.name)-\(name).png"))
            }
        }
    }

    /// The status item's image as a display of `scale` pixels a point has it: its own pixels, inked as the menu bar inks a
    /// template.
    private static func inked(_ state: StatusGlyph.State, _ icon: MenuBarIcon, scale: Int, _ ink: NSColor) -> NSBitmapImageRep? {
        let g = StatusGlyph.size
        guard let rep = bitmap(Int(g.width) * scale, Int(g.height) * scale) else { return nil }
        rep.size = g                                              // so the image draws itself at this scale
        drawing(into: rep) {
            StatusGlyph.image(state, icon: icon).draw(in: NSRect(origin: .zero, size: g))
            ink.set()
            NSRect(origin: .zero, size: g).fill(using: .sourceAtop)
        }
        return rep
    }

    private static func renderIconSheet(scale: Int, zoom: Int, to url: URL) {
        let bars: [(bar: NSColor, ink: NSColor)] = [
            (NSColor(white: 0.93, alpha: 1), .black), (NSColor(white: 0.13, alpha: 1), .white),
            (NSColor(srgbRed: 0.20, green: 0.42, blue: 0.72, alpha: 1), .white),
            (NSColor(srgbRed: 0.96, green: 0.80, blue: 0.55, alpha: 1), .black),
            (NSColor(srgbRed: 0.04, green: 0.42, blue: 0.96, alpha: 1), .white),
        ]
        let states = StatusGlyph.State.allCases, g = StatusGlyph.size
        let w = Int(g.width) * scale, h = Int(g.height) * scale, gap = 6
        let row = h * zoom + gap, real = (w + gap) * states.count, enlarged = (w * zoom + gap) * states.count
        guard let sheet = bitmap(real * bars.count + enlarged * 2, row * MenuBarIcon.allCases.count) else { return }
        drawing(into: sheet) {
            NSGraphicsContext.current?.imageInterpolation = .none
            for (r, icon) in MenuBarIcon.allCases.enumerated() {
                let y = sheet.pixelsHigh - (r + 1) * row
                var x = 0
                // Each bar at its own pixels, then the light and the dark one enlarged.
                for (pair, times) in bars.map({ ($0, 1) }) + bars.prefix(2).map({ ($0, zoom) }) {
                    let cell = w * times + gap
                    pair.bar.setFill()
                    NSRect(x: x, y: y, width: cell * states.count, height: row).fill()
                    for state in states {
                        inked(state, icon, scale: scale, pair.ink)?
                            .draw(in: NSRect(x: x + gap / 2, y: y + (row - h * times) / 2, width: w * times, height: h * times),
                                  from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false,
                                  hints: [.interpolation: NSImageInterpolation.none.rawValue])
                        x += cell
                    }
                }
            }
        }
        try? sheet.representation(using: .png, properties: [:])?.write(to: url)
    }

    private static func bitmap(_ width: Int, _ height: Int) -> NSBitmapImageRep? {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    }

    private static func drawing(into rep: NSBitmapImageRep, _ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        body()
        NSGraphicsContext.restoreGraphicsState()
    }
}
