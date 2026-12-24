// The stream shader (iOSClient/StreamShader.swift) on this Mac's GPU against PictureSmoothing's CPU
// reference: one pass of every filter, across and down, growing, shrinking and at the same size,
// pixel for pixel; then both passes where a zoomed plan (PictureSmoothing.plan) puts them, as
// MetalStreamRenderer draws. Compiled with StreamShader.swift and PictureSmoothing.swift (run.sh).
// Without a Metal device (some CI machines) it says so and passes.
import Foundation
import CoreGraphics
import Metal

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if ok { print("ok   \(what)") } else { failures += 1; print("FAIL \(what)") }
}

guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
    print("gpu: no Metal device here: skipped")
    exit(0)
}
let library: MTLLibrary
do { library = try device.makeLibrary(source: StreamShader.source, options: nil) } catch {
    print("FAIL the shader compiles: \(error)"); exit(1)
}
let descriptor = MTLRenderPipelineDescriptor()
descriptor.vertexFunction = library.makeFunction(name: StreamShader.vertex)
descriptor.fragmentFunction = library.makeFunction(name: StreamShader.fragment)
descriptor.colorAttachments[0].pixelFormat = .rgba32Float
let pipeline = try! device.makeRenderPipelineState(descriptor: descriptor)

func texture(_ w: Int, _ h: Int, _ values: [Float]?) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba32Float, width: w, height: h, mipmapped: false)
    d.usage = [.shaderRead, .renderTarget]
    d.storageMode = .shared
    let t = device.makeTexture(descriptor: d)!
    if let values {
        let px: [Float] = values.flatMap { v -> [Float] in [v, v, v, 1] }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: px, bytesPerRow: w * 16)
    }
    return t
}

/// One pass of the shader over `row` (m pixels) to `n`, across (axis 0) or down (axis 1).
func gpuPass(_ row: [Double], to n: Int, filter: PictureSmoothing.Filter, axis: Int32, clampOut: Bool) -> [Double] {
    let m = row.count
    let values = row.map(Float.init)
    // Two lines of the row, so the other axis has more than one pixel to keep apart.
    let src = axis == 0 ? texture(m, 2, values + values) : texture(2, m, values.flatMap { [$0, $0] })
    let dst = axis == 0 ? texture(n, 2, nil) : texture(2, n, nil)
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = dst
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    let buffer = queue.makeCommandBuffer()!
    let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)!
    encoder.setRenderPipelineState(pipeline)
    var p = StreamShader.Params(origin: SIMD2(0, 0), size: SIMD2(Float(dst.width), Float(dst.height)), filter: filter.shaderMode, axis: axis,
                                clampOut: clampOut ? 1 : 0)
    encoder.setFragmentBytes(&p, length: MemoryLayout<StreamShader.Params>.stride, index: 0)
    encoder.setFragmentTexture(src, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
    buffer.commit()
    buffer.waitUntilCompleted()
    var out = [Float](repeating: 0, count: dst.width * dst.height * 4)
    dst.getBytes(&out, bytesPerRow: dst.width * 16, from: MTLRegionMake2D(0, 0, dst.width, dst.height), mipmapLevel: 0)
    return (0..<n).map { i in Double(axis == 0 ? out[i * 4] : out[i * 2 * 4]) }
}

let stripes = (0..<64).map { ($0 / 4) % 2 == 0 ? 0.0 : 1.0 }
let ramp = (0..<64).map { Double($0) / 63 }
for filter in [PictureSmoothing.Filter.nearest, .bilinear, .bicubic, .lanczos] {
    for (name, row) in [("stripes", stripes), ("a ramp", ramp)] {
        for n in [68, 30, 64, 160] {
            let want = PictureSmoothing.resample(row, to: n, filter: filter)
            for axis: Int32 in [0, 1] {
                let got = gpuPass(row, to: n, filter: filter, axis: axis, clampOut: false)
                let worst = zip(got, want).map { abs($0 - $1) }.max() ?? 1
                check(got.count == want.count && worst < 1e-3,
                      "\(filter), \(name) 64 → \(n) \(axis == 0 ? "across" : "down"): the reference within \(String(format: "%.1e", worst))")
            }
        }
    }
}
let rung = gpuPass(stripes, to: 68, filter: .lanczos, axis: 0, clampOut: true)
check(rung.allSatisfy { $0 >= 0 && $0 <= 1 }, "the last pass clamps Lanczos's ringing to black and white")


/// One pass of the shader from `src` into `dst`, with a viewport and the shader's origin and size, as
/// MetalStreamRenderer's `pass` runs it.
func gpuStep(_ src: MTLTexture, into dst: MTLTexture, _ step: (viewport: CGRect, origin: CGPoint, size: CGSize),
             filter: PictureSmoothing.Filter, axis: Int32, clampOut: Bool) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = dst
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    let buffer = queue.makeCommandBuffer()!
    let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)!
    encoder.setRenderPipelineState(pipeline)
    let v = step.viewport
    encoder.setViewport(MTLViewport(originX: v.minX, originY: v.minY, width: v.width, height: v.height, znear: 0, zfar: 1))
    var p = StreamShader.Params(origin: SIMD2(Float(step.origin.x), Float(step.origin.y)),
                                size: SIMD2(Float(step.size.width), Float(step.size.height)),
                                filter: filter.shaderMode, axis: axis, clampOut: clampOut ? 1 : 0)
    encoder.setFragmentBytes(&p, length: MemoryLayout<StreamShader.Params>.stride, index: 0)
    encoder.setFragmentTexture(src, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
    buffer.commit()
    buffer.waitUntilCompleted()
}

// A 48 × 30 picture filling a 96 × 60 pt view at 1×, zoomed 2× on its middle: the drawable is 96 × 60, the
// picture 192 × 120 at (-48, -30). Both passes against the reference resampled to 192 × 120, cropped.
let (sw, sh) = (48, 30)
let image: [[Double]] = (0..<sh).map { y in (0..<sw).map { x in Double((x * 7 + y * 13) % 17) / 16 } }
if let plan = PictureSmoothing.plan(bounds: CGSize(width: 96, height: 60), screenScale: 1,
                                    videoRect: CGRect(x: 0, y: 0, width: 96, height: 60), zoomScale: 2,
                                    visible: CGRect(x: 24, y: 15, width: 48, height: 30)) {
    check(plan.picture == CGRect(x: -48, y: -30, width: 192, height: 120) && plan.drawable == CGSize(width: 96, height: 60),
          "the zoomed plan the passes are drawn with")
    for filter in [PictureSmoothing.Filter.nearest, .bilinear, .bicubic, .lanczos] {
        let src = texture(sw, sh, image.flatMap { $0.map(Float.init) })
        let mid = texture(plan.x1 - plan.x0, sh, nil)
        let dst = texture(Int(plan.drawable.width), Int(plan.drawable.height), nil)
        gpuStep(src, into: mid, plan.across(sourceRows: sh), filter: filter, axis: 0, clampOut: false)
        gpuStep(mid, into: dst, plan.down(), filter: filter, axis: 1, clampOut: true)
        var out = [Float](repeating: 0, count: dst.width * dst.height * 4)
        dst.getBytes(&out, bytesPerRow: dst.width * 16, from: MTLRegionMake2D(0, 0, dst.width, dst.height), mipmapLevel: 0)
        // The reference: each row to 192 wide, columns 48..<144; then each column to 120 tall, rows 30..<90.
        let rows = image.map { Array(PictureSmoothing.resample($0, to: 192, filter: filter)[48..<144]) }
        var worst = 0.0
        for x in 0..<96 {
            let column = PictureSmoothing.resample(rows.map { $0[x] }, to: 120, filter: filter)
            for y in 0..<60 {
                let want = min(1, max(0, column[30 + y]))
                worst = max(worst, abs(Double(out[(y * dst.width + x) * 4]) - want))
            }
        }
        check(worst < 2e-3, "\(filter), zoomed 2×: both passes where the plan puts them, the reference within \(String(format: "%.1e", worst))")
    }
} else { check(false, "the zoomed plan the passes are drawn with") }

print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
