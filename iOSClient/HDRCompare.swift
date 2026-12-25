#if DEBUG
import StreamProtocol
import SwiftUI
import UIKit

/// `-SillHDRCompare 1` (Noah, 2026-12-24: "Show the same pattern through the virtual desktop, line them up. They should be the same
/// correct?"): in a session, the left half of the picture is drawn by this device alone, a frame it carries (HDRTestFrames.compare:
/// squares, letters and bars of 100 to 4,000 nits, the same left and right), through the same view the stream uses, and the right
/// half is the stream. While the Mac shows the same picture over its whole display, the two meet at the middle: where Sill is right,
/// no seam shows. `-SillHDRCompare 2` and `3` need no Mac: both halves are the device's own, the left saying it gets 500 nits bright,
/// as Sill's stream does, the right 1,000 (2) or 4,000 (3), the picture being the same: a seam says iOS goes by that number, and which
/// looks better (HDRPolicy.peakNits). DEBUG builds only.
enum HDRCompare {
    private static let mode = UserDefaults.standard.integer(forKey: "SillHDRCompare")
    static var inSession: Bool { mode == 1 }
    /// What the right half says of its light, with no Mac.
    static let alone: Int? = [2: 1000, 3: 4000][mode]
    /// What the Mac's stream says, and the left half with it (HDRPolicy.peakNits of a display of Sill's).
    static let streamSays = 500
    static let shape = CGSize(width: 1920, height: 1200)

    enum Half { case left, right }
}

/// One half of the picture, where the whole picture would have it: this view is the whole picture's room, and takes no touch.
struct HDRCompareHalf: UIViewRepresentable {
    let half: HDRCompare.Half
    let says: Int

    func makeUIView(context: Context) -> Room { Room(half: half, says: says) }
    func updateUIView(_ uiView: Room, context: Context) {}
    static func dismantleUIView(_ uiView: Room, coordinator: ()) { uiView.end() }

    final class Room: UIView {
        private let half: HDRCompare.Half, clip = UIView(), picture = HEVCDisplayView(frame: .zero)
        private let queue = DispatchQueue(label: "sill.hdrcompare")
        private var again: Timer?

        init(half: HDRCompare.Half, says: Int) {
            self.half = half
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            clip.clipsToBounds = true
            clip.backgroundColor = .black
            clip.addSubview(picture)
            addSubview(clip)
            picture.renderQueue = queue
            guard let made = HDRTestFrames.compare[says], let setData = Data(base64Encoded: made.sets), let sets = ParameterSets(encoded: setData),
                  let head = Data(base64Encoded: made.head), let rest = Data(base64Encoded: HDRTestFrames.compared) else { return }
            print("hdrcompare: the \(half == .left ? "left" : "right") half is this device's own, saying \(says) nits")
            let show = { [queue, picture] in queue.async { picture.apply(sets); picture.enqueue(head + rest, isKeyframe: true) } }
            show()
            // Again every second: a layer iOS emptied (Sill was in the background) shows it again.
            again = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in show() }
        }
        required init?(coder: NSCoder) { nil }

        func end() {
            again?.invalidate()
            queue.async { [picture] in picture.clear() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let scale = max(1, traitCollection.displayScale), middle = (bounds.width / 2 * scale).rounded() / scale
            clip.frame = half == .left ? CGRect(x: 0, y: 0, width: middle, height: bounds.height) : CGRect(x: middle, y: 0, width: bounds.width - middle, height: bounds.height)
            picture.frame = CGRect(x: -clip.frame.minX, y: 0, width: bounds.width, height: bounds.height)
        }
    }
}

/// `-SillHDRCompare 2` and `3`: the two halves, and what each says.
struct HDRCompareView: View {
    let right: Int

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                HDRCompareHalf(half: .left, says: HDRCompare.streamSays)
                HDRCompareHalf(half: .right, says: right)
            }
            .aspectRatio(HDRCompare.shape, contentMode: .fit)
            Text("The same picture twice, side by side. The left half says it gets \(HDRCompare.streamSays) nits bright, the right half \(right). Is there a seam in the middle, and which half looks better?")
                .font(.footnote)
                .foregroundStyle(Color(white: 0.75))
                .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    }
}
#endif
