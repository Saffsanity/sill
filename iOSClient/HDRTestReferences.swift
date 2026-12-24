#if DEBUG
import AVFoundation
import CoreMedia
import Metal
import UIKit

/// The HDR test's references (HDRTest): its picture with nothing of Sill's in the way, each as Apple documents HDR for apps, so that
/// one that shines says this device gives Sill's app room over white. Four, since any of them may be the one that is broken.
@MainActor
enum HDRTestReferences {
    static let width = 640, height = 384

    /// An image in PQ that says how far over white it goes, in an image view that asks for all of it (UIImageView.h, CGImage.h);
    /// `plain`: the same with letters no brighter than white, as an ordinary image.
    static func still(plain: Bool) -> UIView {
        let codes = HDRTestPlan.picture(width: width, height: height).flatMap { t -> [UInt16] in
            let c = UInt16(((plain ? pow(min(t, 1), 1 / 2.2) : HDRTestPlan.pq(t)) * 65535).rounded())
            return [c, c, c, .max]
        }
        let data = codes.withUnsafeBytes { Data($0) }
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        if #available(iOS 17.0, *) { view.preferredImageDynamicRange = plain ? .standard : .high }
        guard let space = CGColorSpace(name: plain ? CGColorSpace.sRGB : CGColorSpace.itur_2100_PQ), let provider = CGDataProvider(data: data as CFData) else { return view }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
        var made: CGImage?
        if !plain, #available(iOS 18.0, *) {
            made = CGImage(headroom: Float(HDRTestPlan.letters), width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: width * 8, space: space,
                           bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
        guard let image = made ?? CGImage(width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: width * 8, space: space,
                                          bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return view }
        view.image = UIImage(cgImage: image)
        if !plain, #available(iOS 17.0, *) { print("hdrtest:   iOS takes the image for \(view.image?.isHighDynamicRange == true ? "HDR" : "an ORDINARY picture")") }
        return view
    }

    /// The picture's light as numbers, 1 for white and 4 for the letters, handed to the screen by Metal: WWDC22's "Explore EDR on
    /// iOS" (half floats, an extended linear colour space, wantsExtendedDynamicRangeContent), and what CAMetalLayer needs since
    /// iOS 26 (preferredDynamicRange, contentsHeadroom: CALayer.h). No video, no curve and no metadata in it.
    static func metal() -> HDRTestPicture? {
        final class MetalView: UIView {
            override class var layerClass: AnyClass { CAMetalLayer.self }
        }
        let view = MetalView()
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let layer = view.layer as? CAMetalLayer else { return nil }
        layer.device = device
        layer.pixelFormat = .rgba16Float
        layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        layer.wantsExtendedDynamicRangeContent = true
        if #available(iOS 26.0, *) { layer.preferredDynamicRange = .high; layer.contentsHeadroom = CGFloat(HDRTestPlan.letters) }
        layer.framebufferOnly = false
        layer.contentsGravity = .resizeAspect
        layer.drawableSize = CGSize(width: width, height: height)
        let half = HDRTestPlan.picture(width: width, height: height).flatMap { t -> [UInt16] in let h = Float16(t).bitPattern; return [h, h, h, Float16(1).bitPattern] }
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false)
        guard let picture = device.makeTexture(descriptor: kind) else { return nil }
        half.withUnsafeBytes { picture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: width * 8) }
        return .init(view: view, feed: {
            guard let drawable = layer.nextDrawable(), drawable.texture.width == width, drawable.texture.height == height,
                  let buffer = queue.makeCommandBuffer(), let copy = buffer.makeBlitCommandEncoder() else { return }
            copy.copy(from: picture, to: drawable.texture)
            copy.endEncoding()
            buffer.present(drawable)
            buffer.commit()
        })
    }

    /// The file played as any video app plays one: AVPlayer in its layer, over and over.
    static func player(_ file: HDRTestFile) -> HDRTestPicture {
        final class PlayerView: UIView {
            override class var layerClass: AnyClass { AVPlayerLayer.self }
        }
        let view = PlayerView(), player = AVQueuePlayer()
        let looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: file.url))
        player.isMuted = true
        (view.layer as? AVPlayerLayer)?.player = player
        player.play()
        return .init(view: view, end: { looper.disableLooping(); player.pause(); player.removeAllItems() })
    }

    /// The file's own compressed frames, with their own times and format, in the layer Sill draws with: over and over, a second ahead.
    static func frames(_ file: HDRTestFile) -> HDRTestPicture {
        let view = HDRTestVideoView(), began = CMClockGetTime(CMClockGetHostTimeClock())
        var next = 0
        if let format = file.samples.first?.formatDescription { print("hdrtest:   the file's: \(HDRPicture.told(format))") }
        return .init(view: view, feed: {
            let soon = CMTimeAdd(CMClockGetTime(CMClockGetHostTimeClock()), CMTime(value: 1, timescale: 1))
            while view.video.isReadyForMoreMediaData, !file.samples.isEmpty {
                let at = CMTimeAdd(began, CMTime(value: CMTimeValue(next), timescale: HDRTestFile.rate))
                guard at < soon else { return }
                var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: HDRTestFile.rate), presentationTimeStamp: at, decodeTimeStamp: .invalid)
                var sample: CMSampleBuffer?
                CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: file.samples[next % file.samples.count], sampleTimingEntryCount: 1,
                                                      sampleTimingArray: &timing, sampleBufferOut: &sample)
                next += 1
                if let sample { view.video.enqueue(sample) }
            }
        }, end: { view.video.flushAndRemoveImage() })
    }
}

/// iOS's video layer with nothing set on it: it asks for all the room by itself (AVSampleBufferDisplayLayer starts at "high").
final class HDRTestVideoView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var video: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
}

/// The test's picture as an HLG video made on this device by iOS's own writer and encoder, as its Camera makes HDR videos, and its
/// frames read back as they are in the file.
struct HDRTestFile {
    let url: URL
    let samples: [CMSampleBuffer]
    static let rate: CMTimeScale = 24
    private static let count = 144

    /// None on a simulator: its writer may use the Mac's one video encoder, which a stream of Sill's needs.
    static func make() async -> HDRTestFile? {
        #if targetEnvironment(simulator)
        return nil
        #else
        return await written()
        #endif
    }

    private static func written() async -> HDRTestFile? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hdrtest.mov")
        try? FileManager.default.removeItem(at: url)
        do {
            try await write(to: url)
            let asset = AVURLAsset(url: url)
            guard let track = try await asset.loadTracks(withMediaType: .video).first else { return nil }
            let reader = try AVAssetReader(asset: asset), output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            reader.add(output)
            reader.startReading()
            var samples: [CMSampleBuffer] = []
            while let sample = output.copyNextSampleBuffer() { if sample.numSamples == 1, sample.dataBuffer != nil { samples.append(sample) } }
            print("hdrtest:   the video: \(samples.count) frames, HDR \((try? await track.load(.mediaCharacteristics).contains(.containsHDRVideo)) == true ? "yes" : "NO")")
            return samples.isEmpty ? nil : HDRTestFile(url: url, samples: samples)
        } catch {
            print("hdrtest:   the video could not be made: \(error)")
            return nil
        }
    }

    private static func write(to url: URL) async throws {
        let width = await HDRTestReferences.width, height = await HDRTestReferences.height
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020],
            AVVideoCompressionPropertiesKey: [AVVideoProfileLevelKey: "HEVC_Main10_AutoLevel", AVVideoAllowFrameReorderingKey: false],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard let picture = picture(width: width, height: height), writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        for i in 0 ..< count {
            while !input.isReadyForMoreMediaData, writer.status == .writing { try await Task.sleep(for: .milliseconds(5)) }
            guard adaptor.append(picture, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: rate)) else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    /// The picture in HLG, 10 bits and video range, saying so.
    private static func picture(width: Int, height: Int) -> CVPixelBuffer? {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, HDRPicture.decodedFormat, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
        guard let buffer = made else { return nil }
        for (key, value) in [(kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_2020), (kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_2100_HLG),
                             (kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_2020)] { CVBufferSetAttachment(buffer, key, value, .shouldPropagate) }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0), let chroma = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else { return nil }
        let light = HDRTestPlan.picture(width: width, height: height)
        for y in 0 ..< height {
            let row = (luma + y * CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)).assumingMemoryBound(to: UInt16.self)
            for x in 0 ..< width { row[x] = UInt16((64 + 876 * HDRTestPlan.hlg(light[y * width + x])).rounded()) << 6 }
        }
        for y in 0 ..< height / 2 {
            let row = (chroma + y * CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)).assumingMemoryBound(to: UInt16.self)
            for x in 0 ..< width { row[x] = 512 << 6 }
        }
        return buffer
    }
}
#endif
