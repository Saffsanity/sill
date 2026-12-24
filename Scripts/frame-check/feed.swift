import CoreMedia
import CoreVideo
import Foundation
import Network

// TEST ONLY: a stand-in Mac on 127.0.0.1 that streams a moving picture at a steady rate, 120 frames a second included,
// which no test host can (a synthetic SillHost runs the software encoder live, 60 at most). The picture is encoded once,
// before anyone connects, on VideoToolbox's SOFTWARE HEVC encoder (the device's own CameraEncoder, which refuses a
// hardware session), then played in a loop from memory: no hardware encoder, no capture, no real Mac's settings, and it
// listens on loopback alone. docs/frame-pace-plan.md says what it was used for. run.py starts it beside the app in the
// agents' simulator; built by build.sh.
//
// usage: feed PORT WIDTHxHEIGHT FPS SECONDS [--mbps N] [--frames N] [--limit FPS] [--still-after S]
//   PORT 0: any free port ("feed: listening on 127.0.0.1:P" says which)
//   --mbps N         the bitrate at 120 fps (160, the Mac's Extreme preset for 2804×1700 at 120)
//   --frames N       the loop's length (60)
//   --limit FPS      the Frame Rate setting this Mac says it has (120)
//   --still-after S  S seconds into a session the picture stands still for 3 s, then goes on
// Prints what the device reports of each second (kind 12) and, at the end, what was sent.

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func option(_ name: String, _ fallback: Double) -> Double {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return fallback }
    return Double(args[i + 1]) ?? fallback
}
let size = args.count > 2 ? args[2].split(separator: "x").compactMap { Int($0) } : []
guard args.count > 4, let port = UInt16(args[1]), size.count == 2, let fps = Int(args[3]), let seconds = Double(args[4]) else {
    print("usage: feed PORT WIDTHxHEIGHT FPS SECONDS [--mbps N] [--frames N] [--limit FPS] [--still-after S]"); exit(2)
}
let width = size[0] & ~1, height = size[1] & ~1
let mbps = Int(option("--mbps", 160)), count = Int(option("--frames", 60)), limit = Int(option("--limit", 120)), stillAfter = option("--still-after", 0)

// MARK: The picture, encoded once

guard case .success(let encoder) = CameraEncoder.make(width: width, height: height, fps: 120, bitrate: mbps * 1_000_000, software: true), !encoder.hardware else {
    print("feed: no software HEVC encoder here"); exit(3)
}
var pool: CVPixelBufferPool?
CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferWidthKey: width,
                                   kCVPixelBufferHeightKey: height, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pool)
// A page of rows that scrolls, and a band of it that is new in every frame, as a video in a window is.
let noise = [UInt8]((0..<(width * 4)).map { _ in UInt8.random(in: 40...210) })
let page = [UInt8]((0..<(width * 2 + 4096)).map { UInt8(truncatingIfNeeded: ($0 / 6 % 3 == 0 ? 60 : 200) + $0 / 90 % 24) })
var frames: [(data: Data, key: Bool)] = [], sets: ParameterSets?
let began = Date()
for i in 0..<count {
    var made: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool!, &made)
    let image = made!
    CVPixelBufferLockBaseAddress(image, [])
    let y = CVPixelBufferGetBaseAddressOfPlane(image, 0)!, uv = CVPixelBufferGetBaseAddressOfPlane(image, 1)!
    let band = (height / 3)..<(height / 3 + height / 8)
    for row in 0..<height {
        let from = band.contains(row) ? noise.withUnsafeBytes { $0.baseAddress! } + Int.random(in: 0..<(width * 3))
            : page.withUnsafeBytes { $0.baseAddress! } + (i * 12 + (row / 24) * 37) % 4000
        memcpy(y + row * CVPixelBufferGetBytesPerRowOfPlane(image, 0), from, width)
    }
    for row in 0..<(height / 2) { memset(uv + row * CVPixelBufferGetBytesPerRowOfPlane(image, 1), Int32(110 + (row / 40 + i) % 36), width) }
    CVPixelBufferUnlockBaseAddress(image, [])
    let done = DispatchSemaphore(value: 0)
    var output: CameraEncoder.Output?
    guard encoder.encode(image, pts: CMTime(value: CMTimeValue(i), timescale: 120), keyframe: i == 0, done: { _, o in output = o; done.signal() }) == noErr else { continue }
    done.wait()
    guard let output else { continue }
    if sets == nil, let s = output.parameterSets { sets = s }
    frames.append((output.data, output.keyframe))
}
guard let sets, frames.first?.key == true else { print("feed: the picture could not be encoded"); exit(3) }
let each = frames.dropFirst().map(\.data.count).reduce(0, +) / max(1, frames.count - 1)
print("feed: \(width)×\(height), \(frames.count) frames of \(each / 1000) KB (\(each * 8 * fps / 1_000_000) Mbps at \(fps) fps), the keyframe \(frames[0].data.count / 1000) KB, "
      + "encoded in \(Int(Date().timeIntervalSince(began))) s (software)")

// MARK: The stand-in Mac

let queue = DispatchQueue(label: "feed", qos: .userInteractive)
var client: NWConnection?
var timer: DispatchSourceTimer?
var sent = 0, waiting = 0, most = 0, startedAt = 0.0

func send(_ kind: StreamMessageKind, _ payload: Data, key: Bool = false, on c: NWConnection) {
    waiting += 1
    most = max(most, waiting)
    c.send(content: StreamMessage(kind: kind, timestamp: Date().timeIntervalSince1970, isKeyframe: key, payload: payload).serialized(),
           completion: .contentProcessed { _ in queue.async { waiting -= 1 } })
}

func stream(to c: NWConnection) {
    var list = WindowList(macName: "Feed", windows: [], active: .desktop, launchID: "feed-\(ProcessInfo.processInfo.processIdentifier)", hostVersion: "0.7.1", protocol: 1)
    list.stats = StatsWire.generation
    send(.windowList, Wire.encode(list), on: c)
    var settings = StreamSettings(maxFPS: limit, bitrate: mbps * 500_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                                  directWireless: false, sendAudio: nil, virtualDesktop: nil, virtualDesktopApps: nil)
    settings.maxFPS = limit
    send(.hostSettings, Wire.encode(HostSettingsState(settings: settings, persistent: false, virtualDisplayAvailable: false, softwareEncoder: false,
                                                      stream: RunningStream(width: width, height: height, fps: fps, mbps: mbps * fps / 120, onVirtualDisplay: false))), on: c)
    send(.parameterSets, sets.encoded(), on: c)
    startedAt = CFAbsoluteTimeGetCurrent()
    var n = 0
    let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
    t.schedule(deadline: .now(), repeating: .nanoseconds(1_000_000_000 / fps), leeway: .nanoseconds(0))
    t.setEventHandler {
        let at = CFAbsoluteTimeGetCurrent() - startedAt
        if stillAfter > 0, at > stillAfter, at < stillAfter + 3 { return }
        let f = frames[n % frames.count]
        if f.key { send(.parameterSets, sets.encoded(), on: c) }
        send(.frame, f.data, key: f.key, on: c)
        n += 1; sent += 1
        if at >= seconds { finish() }
    }
    t.resume()
    timer = t
}

func finish() {
    timer?.cancel()
    print("feed: \(sent) frames sent in \(Int((CFAbsoluteTimeGetCurrent() - startedAt).rounded())) s, at most \(most) messages waiting at once")
    client?.cancel()
    queue.asyncAfter(deadline: .now() + 0.3) { exit(0) }
}

func read(_ c: NWConnection) {
    c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { data, _, ended, error in
        guard let data, let header = StreamMessage.parseHeader(data), !ended, error == nil else { print("feed: the device went"); finish(); return }
        guard header.payloadLength > 0 else { handle(header, Data(), c); read(c); return }
        c.receive(minimumIncompleteLength: header.payloadLength, maximumLength: header.payloadLength) { body, _, _, _ in
            handle(header, body ?? Data(), c)
            read(c)
        }
    }
}

func handle(_ header: StreamHeader, _ body: Data, _ c: NWConnection) {
    switch header.kind {
    case .hello: stream(to: c)
    case .ping: send(.pong, body, on: c)
    case .viewport:
        if let v = Wire.decode(Viewport.self, from: body) { print("feed: viewport \(Int(v.width))×\(Int(v.height)) asks \(v.fps.map(String.init) ?? "nothing") fps") }
    case .clientStats:
        if let s = Wire.decode(ClientStats.self, from: body) {
            print("feed: the device: \(s.fps) fps, frame age \(s.frameAgeMs)/\(s.frameAgeMaxMs ?? -1) ms, rtt \(s.rttMs)/\(s.rttMaxMs ?? -1) ms\(s.paceWords)")
        }
    default: break
    }
}

let tcp = NWProtocolTCP.Options()
tcp.noDelay = true
let parameters = NWParameters(tls: nil, tcp: tcp)
parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port) ?? .any)
parameters.allowLocalEndpointReuse = true
let listener = try NWListener(using: parameters)
listener.stateUpdateHandler = { state in
    if case .ready = state { print("feed: listening on 127.0.0.1:\(listener.port?.rawValue ?? 0)") }
    if case .failed(let e) = state { print("feed: \(e)"); exit(4) }
}
listener.newConnectionHandler = { c in
    guard client == nil else { c.cancel(); return }
    client = c
    c.stateUpdateHandler = { if case .ready = $0 { read(c) } }
    c.start(queue: queue)
}
listener.start(queue: queue)
queue.asyncAfter(deadline: .now() + seconds + 45) { print("feed: nobody came, or never finished"); exit(5) }
dispatchMain()
