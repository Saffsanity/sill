import CoreMedia
import CoreVideo
import Foundation
import Network

// TEST ONLY: a stand-in Mac on 127.0.0.1 for the latency test (docs/latency-plan.md): it draws the code live, as codewindow does,
// encodes each picture on VideoToolbox's SOFTWARE HEVC encoder (the device's own CameraEncoder, which refuses a hardware
// session) and sends it, with delays and a clock of its own that are known, so that what the device measures can be held against the
// truth. A click turns the code's count. No capture, no display, no hardware encoder; it listens on loopback alone. run.py
// starts it beside the app in the agents' simulator.
//
// usage: feed PORT WIDTHxHEIGHT FPS SECONDS [--hold MS] [--wire MS] [--skew S]
//   --hold MS   a picture leaves (its stamp) this long after it was drawn, or once it is encoded if that is later (40)
//   --wire MS   everything takes this long each way (0)
//   --skew S    this Mac's clock is S seconds ahead of the device's (0)
// At the end it says what was true: drawn to stamped, and each click's wait for its drawing.

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func option(_ name: String, _ fallback: Double) -> Double { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } ?? fallback }
let size = args.count > 2 ? args[2].split(separator: "x").compactMap { Int($0) } : []
guard args.count > 4, let port = UInt16(args[1]), size.count == 2, let fps = Int(args[3]), let seconds = Double(args[4]) else {
    print("usage: feed PORT WIDTHxHEIGHT FPS SECONDS [--hold MS] [--wire MS] [--skew S]"); exit(2)
}
let width = size[0] & ~1, height = size[1] & ~1, side = (Double(width) / 1402 * 24).rounded()
let hold = option("--hold", 40) / 1000, wire = option("--wire", 0) / 1000, skew = option("--skew", 0)
/// This Mac's clock.
func macTime() -> Double { Date().timeIntervalSince1970 + skew }

guard case .success(let encoder) = CameraEncoder.make(width: width, height: height, fps: fps, bitrate: 20_000_000, software: true), !encoder.hardware else {
    print("feed: no software HEVC encoder here"); exit(3)
}
var pool: CVPixelBufferPool?
CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferWidthKey: width,
                                   kCVPixelBufferHeightKey: height, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pool)

func picture(_ r: LatencyCode.Reading) -> CVPixelBuffer? {
    var made: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool!, &made)
    guard let image = made else { return nil }
    CVPixelBufferLockBaseAddress(image, [])
    defer { CVPixelBufferUnlockBaseAddress(image, []) }
    let y = CVPixelBufferGetBaseAddressOfPlane(image, 0)!, row = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
    memset(y, 110, row * height)
    memset(CVPixelBufferGetBaseAddressOfPlane(image, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(image, 1) * (height / 2))
    let s = Int(side), left = (width - 19 * s) / 2, top = (height - 7 * s) / 2, squares = LatencyCode.squares(r)
    for l in 0..<7 * s { memset(y + (top + l) * row + left, 235, 19 * s) }
    for (r, line) in squares.enumerated() { for (c, black) in line.enumerated() where black { for l in 0..<s { memset(y + (top + (r + 1) * s + l) * row + left + (c + 1) * s, 16, s) } } }
    return image
}

// Its own picture, read as the device reads it, before anyone is shown one.
do {
    let r = LatencyCode.reading(at: macTime(), taps: 5, tapAge: 0.01, toRefresh: 0.004)
    guard let image = picture(r) else { print("feed: no picture"); exit(3) }
    CVPixelBufferLockBaseAddress(image, .readOnly)
    let plane = LatencyCode.Plane(base: UnsafePointer(CVPixelBufferGetBaseAddressOfPlane(image, 0)!.assumingMemoryBound(to: UInt8.self)), width: width, height: height,
                                  row: CVPixelBufferGetBytesPerRowOfPlane(image, 0), step: 1)
    guard let found = LatencyCode.find(plane), found.reading == r else { print("feed: its own picture cannot be read"); exit(3) }
    CVPixelBufferUnlockBaseAddress(image, .readOnly)
    print("feed: \(width)×\(height) at \(fps), the code at \(Int(found.place.x)), \(Int(found.place.y)), squares of \(Int(found.place.side)) pixels")
}

let queue = DispatchQueue(label: "feed", qos: .userInteractive)
var client: NWConnection?, timer: DispatchSourceTimer?, statsTimer: DispatchSourceTimer?
var sent = 0, inside = 0, skipped = 0, n = 0
var clicks = 0, clickedAt: Double?, answered = true
var stamped: [Double] = [], waits: [Double] = []

/// What waits for its moment, in order. The dispatch queue's own `asyncAfter` comes up to ten milliseconds late; a strict timer that looks
/// twice a millisecond does not.
var due: [(at: Double, work: () -> Void)] = []
let pump = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
pump.schedule(deadline: .now(), repeating: .microseconds(500), leeway: .nanoseconds(0))
pump.setEventHandler {
    let now = ProcessInfo.processInfo.systemUptime
    while let first = due.first, first.at <= now { due.removeFirst(); first.work() }
}
pump.resume()
func after(_ delay: Double, _ work: @escaping () -> Void) {
    let at = ProcessInfo.processInfo.systemUptime + delay
    due.insert((at, work), at: due.lastIndex { $0.at <= at }.map { $0 + 1 } ?? 0)
}
/// The software encoder works inside the call, and the pings must not wait for it.
let encoding = DispatchQueue(label: "feed.encoder", qos: .userInteractive)

/// In order, `wire` after now.
func send(_ kind: StreamMessageKind, _ payload: Data, key: Bool = false, on c: NWConnection) {
    let message = StreamMessage(kind: kind, timestamp: macTime(), isKeyframe: key, payload: payload).serialized()
    func go() { c.send(content: message, completion: .contentProcessed { _ in }) }
    if wire == 0 { go() } else { after(wire, go) }
}

func stream(to c: NWConnection) {
    var list = WindowList(macName: "Feed", windows: [], active: .desktop, launchID: "feed-\(ProcessInfo.processInfo.processIdentifier)", hostVersion: "0.7.1", protocol: 1)
    list.stats = StatsWire.generation
    send(.windowList, Wire.encode(list), on: c)
    let began = CFAbsoluteTimeGetCurrent()
    let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
    t.schedule(deadline: .now(), repeating: .nanoseconds(1_000_000_000 / fps), leeway: .nanoseconds(0))
    t.setEventHandler {
        if CFAbsoluteTimeGetCurrent() - began >= seconds { finish(); return }
        guard inside < 4 else { skipped += 1; return }
        let drawn = macTime(), up = ProcessInfo.processInfo.systemUptime
        let code = LatencyCode.reading(at: drawn, taps: clicks, tapAge: clickedAt.map { drawn - $0 }, toRefresh: 0.004)
        if !answered, let clickedAt { answered = true; waits.append(drawn - clickedAt) }
        guard let image = picture(code) else { return }
        inside += 1; n += 1
        let number = n
        encoding.async {
            let status = encoder.encode(image, pts: CMTime(value: CMTimeValue(number), timescale: CMTimeScale(fps)), keyframe: number % (fps * 2) == 1) { _, output in
                queue.async {
                    // Leaves at `hold` after it was drawn; the frames stay in order, each held as long.
                    after(max(0, hold - (ProcessInfo.processInfo.systemUptime - up))) {
                        inside -= 1
                        guard let output else { return }
                        if let sets = output.parameterSets { send(.parameterSets, sets.encoded(), on: c) }
                        stamped.append(macTime() - drawn)
                        send(.frame, output.data, key: output.keyframe, on: c)
                        sent += 1
                    }
                }
            }
            if status != noErr { queue.async { inside -= 1 } }
        }
    }
    t.resume()
    timer = t
}

func middle(_ v: [Double]) -> String { v.isEmpty ? "none" : String(format: "%.1f", v.sorted()[v.count / 2] * 1000) }
func finish() {
    timer?.cancel(); statsTimer?.cancel()
    print("feed: \(sent) pictures sent, \(skipped) not made (the encoder was behind); drawn to stamped \(middle(stamped)) ms; \(clicks) clicks, each drawn after \(middle(waits)) ms")
    client?.cancel()
    queue.asyncAfter(deadline: .now() + 0.3) { exit(0) }
}

func read(_ c: NWConnection) {
    c.receive(minimumIncompleteLength: StreamMessage.headerLength, maximumLength: StreamMessage.headerLength) { data, _, ended, error in
        guard let data, let header = StreamMessage.parseHeader(data), !ended, error == nil else { print("feed: the device went"); finish(); return }
        guard header.payloadLength > 0 else { later(header, Data(), c); read(c); return }
        c.receive(minimumIncompleteLength: header.payloadLength, maximumLength: header.payloadLength) { body, _, _, _ in
            later(header, body ?? Data(), c)
            read(c)
        }
    }
}
func later(_ header: StreamHeader, _ body: Data, _ c: NWConnection) {
    if wire == 0 { handle(header, body, c) } else { after(wire) { handle(header, body, c) } }
}

func handle(_ header: StreamHeader, _ body: Data, _ c: NWConnection) {
    switch header.kind {
    case .hello: stream(to: c)
    case .ping: send(.pong, body, on: c)
    case .input:
        if case .pointer(.leftDown, _, _)? = Wire.decode(InputEvent.self, from: body) { clicks += 1; clickedAt = macTime(); answered = false }
    case .macStats:
        guard statsTimer == nil else { break }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: 1)
        t.setEventHandler { send(.macStats, Wire.encode(MacStats(ageMs: 7, ageMaxMs: 9)), on: c) }
        t.resume(); statsTimer = t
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
queue.asyncAfter(deadline: .now() + seconds + 60) { print("feed: nobody came, or never finished"); exit(5) }
dispatchMain()
