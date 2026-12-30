import CoreGraphics

/// An app's windows as the window server lists them, each matched to the one Accessibility has for it. Nothing public goes
/// from a window's number to its Accessibility element, so they are matched by what both show: the frame, then the title.
///
/// One to one: a window matched is out for the others. Until 2026-12-30 each window on the Virtual Desktop took the first of
/// its app's with its frame, so of two that both fill it (Bring Windows to the Desktop fills it by default) both took the
/// front one: as the Virtual Desktop went, that one was moved twice, and the other never.
///
/// Pure (CoreGraphics' rectangles only): checked by `Tests/checks/window-pairs`.
enum WindowPairs {
    /// A window as one of the two shows it. `title` empty: none, or not said.
    struct Seen: Equatable {
        var frame: CGRect
        var title: String
    }

    /// How far apart (points, each way) the two may have one window's frame (WindowSizer's own).
    static let tolerance: CGFloat = 4

    /// For each of `listed` (one app's, front to back), the index in `windows` (the same app's, front to back) of the window
    /// it is; nil for one Accessibility does not have, or that another took. The frame always agrees. Of several with the
    /// frame, the one of the same title, then the nearest, then the frontmost. Windows with a title choose first: one
    /// without is often no window of its own (a shade or a bar laid over the real one, at its frame).
    static func match(_ listed: [Seen], to windows: [Seen]) -> [Int?] {
        var out = [Int?](repeating: nil, count: listed.count)
        var free = Array(windows.indices)
        func choose(_ i: Int, sameTitle: Bool) {
            guard out[i] == nil else { return }
            var best: (at: Int, off: CGFloat)?
            for (at, w) in free.enumerated() {
                guard !sameTitle || windows[w].title == listed[i].title, let off = apart(listed[i].frame, windows[w].frame) else { continue }
                if best == nil || off < best!.off { best = (at, off) }
            }
            if let best { out[i] = free.remove(at: best.at) }
        }
        let titled = listed.indices.filter { !listed[$0].title.isEmpty }
        for i in titled { choose(i, sameTitle: true) }
        for i in titled { choose(i, sameTitle: false) }
        for i in listed.indices { choose(i, sameTitle: false) }
        return out
    }

    /// How far apart two frames are, the furthest of their edges and sizes; nil when they are not one window's.
    static func apart(_ a: CGRect, _ b: CGRect) -> CGFloat? {
        let off = max(abs(a.minX - b.minX), abs(a.minY - b.minY), abs(a.width - b.width), abs(a.height - b.height))
        return off <= tolerance ? off : nil
    }
}
