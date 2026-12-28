import SwiftUI
import Vision

/// Copy Text, a key of a row of one's own (Noah's mockup, 2026-12-27: "Draw a box, and the words in it are copied. Even from a photo
/// or a video."): the picture as it is now, held still on a page of its own, whole and at its own sharpness; a finger draws a box,
/// and the words in it go to this device's clipboard. With Share Clipboard on they reach the Mac as any copy here does. Read by
/// Vision on this device alone: no word and no picture leaves it, and nothing is kept.
struct KeyRowCopyText: View {
    let pictureNow: (@escaping (CGImage?) -> Void) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picture: CGImage?
    @State private var failed = false
    @State private var box: CGRect?
    /// What was copied, or that there were no words.
    @State private var found: String?
    @State private var reading = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let picture {
                    GeometryReader { geo in
                        let at = Self.fitted(CGSize(width: picture.width, height: picture.height), in: geo.size)
                        ZStack(alignment: .topLeading) {
                            Image(decorative: picture, scale: 1).resizable().interpolation(.high).frame(width: at.width, height: at.height).offset(x: at.minX, y: at.minY)
                            if let box {
                                Rectangle().fill(Palette.accent.opacity(0.18)).overlay(Rectangle().strokeBorder(Palette.accent, lineWidth: 2))
                                    .frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 4)
                            .onChanged { box = Self.box($0.startLocation, $0.location, within: at) }
                            .onEnded { _ in if let box { read(picture, Self.pixels(box, of: at, picture: CGSize(width: picture.width, height: picture.height))) } })
                    }
                    .accessibilityElement()
                    .accessibilityLabel(KeyRowCopy.drawBox)
                    .accessibilityAction(named: Text(KeyRowCopy.copyAll)) { readAll(picture) }
                } else if !failed {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                ScrollView {
                    Text(found ?? (failed ? KeyRowCopy.noPicture : KeyRowCopy.drawBox))
                        .font(.callout)
                        .foregroundStyle(found == nil ? Palette.muted : Palette.text)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
                .frame(maxHeight: 110)
            }
            .padding(16)
            .background(Palette.bar.ignoresSafeArea())
            .navigationTitle(KeyRowCopy.copyText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(KeyRowCopy.done) { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button(KeyRowCopy.copyAll) { if let picture { readAll(picture) } }.disabled(picture == nil) }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(picture != nil)     // a box drawn downwards is no swipe to close
        .onAppear { pictureNow { picture = $0; failed = $0 == nil } }
    }

    private func readAll(_ picture: CGImage) {
        box = nil
        read(picture, CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
    }

    /// The words in `pixels` of the picture, copied; the last box drawn is the one that counts.
    private func read(_ picture: CGImage, _ pixels: CGRect) {
        guard let part = picture.cropping(to: pixels) else { return }
        reading += 1
        let this = reading
        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            try? VNImageRequestHandler(cgImage: part).perform([request])
            let words = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            DispatchQueue.main.async {
                guard reading == this else { return }
                if !words.isEmpty { UIPasteboard.general.string = words }
                UINotificationFeedbackGenerator().notificationOccurred(words.isEmpty ? .warning : .success)
                found = words.isEmpty ? KeyRowCopy.noWords : KeyRowCopy.copied + "\n" + words
                AccessibilityNotification.Announcement(found ?? "").post()
            }
        }
    }

    /// Where a picture of `size` is drawn, whole, in the middle of `room`.
    static func fitted(_ size: CGSize, in room: CGSize) -> CGRect { KeyRowBox.fitted(size, in: room) }
    static func box(_ a: CGPoint, _ b: CGPoint, within: CGRect) -> CGRect { KeyRowBox.between(a, b, within: within) }
    static func pixels(_ box: CGRect, of at: CGRect, picture: CGSize) -> CGRect { KeyRowBox.pixels(box, of: at, picture: picture) }
}
