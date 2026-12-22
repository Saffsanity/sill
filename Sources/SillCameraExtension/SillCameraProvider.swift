#if os(macOS)
import CameraFeed
import CoreMedia
import CoreMediaIO
import CoreVideo
import Foundation
import IOKit.audio
import os
import Security

/// Sill Camera, the Core Media I/O camera extension (docs/camera-plan.md §6.4, §7, §9): one device, "Sill Camera",
/// with a source stream that apps such as FaceTime, Zoom or a browser choose as a camera, and a sink stream that only
/// Sill for Mac feeds with the decoded frames of the device that shares its camera. CameraFeedPolicy decides
/// everything; this file carries it out with CoreMediaIO's extension API.
///
/// Threading: one serial queue, `sill.camera.feed`, is the provider's client queue (CoreMediaIO calls every source
/// method on it), and runs the feed's timer and the sink's consumption; the policy and every member below are
/// touched only on it. The sink's completion handlers hop onto it.
///
/// Never run by a test: it runs only once Sill for Mac activated it from /Applications and an administrator allowed
/// it (docs/camera-plan.md §13.5, N1). Scripts/camera-check/package.sh only builds and checks the bundle.
final class SillCameraProvider: NSObject, CMIOExtensionProviderSource {
    private(set) var provider: CMIOExtensionProvider!
    private var device: SillCameraDevice!

    init(queue: DispatchQueue) {
        super.init()
        provider = CMIOExtensionProvider(source: self, clientQueue: queue)
        device = SillCameraDevice(queue: queue)
        do {
            try provider.addDevice(device.device)
        } catch {
            Log.feed.fault("Sill Camera: could not add its device: \(error.localizedDescription, privacy: .public)")
        }
    }

    func connect(to client: CMIOExtensionClient) throws { device.clientCame(client) }

    func disconnect(from client: CMIOExtensionClient) {
        device.clientLeft(client)
    }

    var availableProperties: Set<CMIOExtensionProperty> { [.providerManufacturer, .providerName] }

    func providerProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionProviderProperties {
        let p = CMIOExtensionProviderProperties(dictionary: [:])
        if properties.contains(.providerManufacturer) { p.manufacturer = "Sill" }
        if properties.contains(.providerName) { p.name = CameraFeedPolicy.Copy.title }
        return p
    }

    func setProviderProperties(_ providerProperties: CMIOExtensionProviderProperties) throws {}
}

enum Log {
    static let feed = Logger(subsystem: "me.saffer.sill.mac.camera", category: "feed")
}

/// The two custom properties Sill for Mac uses (docs/camera-plan.md §7, §23): `demand`, read by it (whether an app runs
/// Sill Camera, its size and rate, the apps; whom Sill Camera takes), and `pass`, the read pass it hands over before it asks
/// to feed (CameraFeedPass), never read back. Any program on this Mac may read and write a camera's properties, and
/// CoreMediaIO never says which one did, so nothing here is believed: what to show comes through the feed
/// (CameraFeedPolicy.wordsLuma), and a pass only opens a folder that its writer could read already. CoreMediaIO's custom
/// property keys: "4cc_<selector>_<scope>_<element>", CFStrings to the CoreMediaIO C API.
extension CMIOExtensionProperty {
    static let sillDemand = CMIOExtensionProperty(rawValue: "4cc_SilD_glob_0000")
    static let sillPass = CMIOExtensionProperty(rawValue: "4cc_SilP_glob_0000")
}

final class SillCameraDevice: NSObject, CMIOExtensionDeviceSource {
    /// Fixed, so apps find "Sill Camera" again after every launch and update.
    static let deviceID = UUID(uuidString: "E839B629-E61D-49BE-A432-1A5D122456D0")!
    static let sourceID = UUID(uuidString: "B0AB6BFC-2693-4A63-A8EA-2A47AEAE8832")!
    static let sinkID = UUID(uuidString: "8275CE4C-882E-4886-A391-121AAF8045D3")!

    private(set) var device: CMIOExtensionDevice!
    private var source: SillCameraStream!
    private var sink: SillCameraStream!
    private let queue: DispatchQueue
    private var policy = CameraFeedPolicy()
    private var timer: DispatchSourceTimer?
    /// The newest frame taken from the sink, and the placeholder for the words and size it says now.
    private var newest: CVPixelBuffer?
    private var placeholder: (CameraFeedPolicy.Placeholder, CVPixelBuffer)?
    private var descriptions: [String: CMFormatDescription] = [:]
    /// The feeder's client (Sill for Mac), whose frames the sink takes while `consuming`.
    private var feederClient: CMIOExtensionClient?
    private var consuming = false
    private var lastDemand = ""
    /// The newest read pass written to Sill Camera that works (CameraFeedPass); on the provider's queue like the rest.
    private var pass: String?
    /// Which life of its pid each client's process was in as it connected (CameraFeedLook.version), for a macOS whose
    /// CoreMediaIO gives no audit token.
    private var connectedVersion: [UUID: Int32] = [:]
    private var appsCheckedAt: Double = 0
    /// This Sill Camera's own team, read once: Sill must be signed by it.
    private let team = SillCameraDevice.ownTeam()

    init(queue: DispatchQueue) {
        self.queue = queue
        super.init()
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        if let team {
            Log.feed.notice("Sill Camera \(build, privacy: .public) started: it takes a feed only from Sill signed by team \(team, privacy: .public), known by the code that runs")
        } else {
            Log.feed.error("Sill Camera \(build, privacy: .public) started, signed by no team: it can't check who feeds it, so it takes no feed")
        }
        device = CMIOExtensionDevice(localizedName: CameraFeedPolicy.Copy.title, deviceID: Self.deviceID,
                                     legacyDeviceID: nil, source: self)
        source = SillCameraStream(name: CameraFeedPolicy.Copy.title, id: Self.sourceID, direction: .source, owner: self)
        sink = SillCameraStream(name: "\(CameraFeedPolicy.Copy.title) Input", id: Self.sinkID, direction: .sink, owner: self)
        do {
            try device.addStream(source.stream)
            try device.addStream(sink.stream)
        } catch {
            Log.feed.fault("Sill Camera: could not add its streams: \(error.localizedDescription, privacy: .public)")
        }
        lastDemand = CameraFeedPolicy.encode(policy.demand)
    }

    // MARK: The device's properties

    var availableProperties: Set<CMIOExtensionProperty> { [.deviceTransportType, .deviceModel, .sillDemand, .sillPass] }

    func deviceProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionDeviceProperties {
        let p = CMIOExtensionDeviceProperties(dictionary: [:])
        if properties.contains(.deviceTransportType) { p.transportType = Int(kIOAudioDeviceTransportTypeVirtual) }
        if properties.contains(.deviceModel) { p.model = CameraFeedPolicy.Copy.title }
        if properties.contains(.sillPass) {
            // Always empty to a reader: a pass is for Sill Camera alone.
            let writable = CMIOExtensionPropertyAttributes<AnyObject>(minValue: nil, maxValue: nil, validValues: nil, readOnly: false)
            p.setPropertyState(CMIOExtensionPropertyState(value: "" as NSString, attributes: writable), forProperty: .sillPass)
        }
        if properties.contains(.sillDemand) {
            p.setPropertyState(CMIOExtensionPropertyState(value: CameraFeedPolicy.encode(policy.demand) as NSString,
                                                          attributes: .readOnlyPropertyAttribute),
                               forProperty: .sillDemand)
        }
        return p
    }

    func setDeviceProperties(_ deviceProperties: CMIOExtensionDeviceProperties) throws {
        // The read pass: kept from whoever wrote it, the newest that opens the Applications folder, until a check takes it
        // (`seen`). It proves nothing and opens nothing by lying here (CameraFeedPass). One that does not open it, which any
        // program may write, never takes the place of one that does.
        guard let written = deviceProperties.propertiesDictionary[.sillPass]?.value as? String else { return }
        if CameraFeedPass.opens(CameraFeedPolicy.readableFolder, with: written) {
            pass = written
        } else {
            Log.feed.notice("Sill Camera: a read pass that does not open \(CameraFeedPolicy.readableFolder, privacy: .public) was set aside")
        }
    }

    // MARK: Streams

    func formatIndex(of stream: SillCameraStream) -> Int { policy.formatIndex }
    var fps: Int { policy.fps }

    func formatChosen(_ index: Int, by stream: SillCameraStream) {
        guard stream === source else { return }
        if !policy.formatChosen(index) {
            Log.feed.error("Sill Camera: no format \(index, privacy: .public)")
        }
        newest = nil
        publishDemand()
    }

    func frameDurationChosen(_ seconds: Double, by stream: SillCameraStream) {
        guard stream === source else { return }
        policy.frameDurationChosen(seconds: seconds)
        publishDemand()
    }

    /// Whether a client may start a stream: any app the source (macOS asks the person for camera access as for any
    /// camera), only Sill for Mac the sink, known by the code that runs (CameraFeedPolicy.look). Every answer is logged with
    /// what was seen, and goes into the demand, which Sill for Mac reads to say why its feed was not taken.
    func authorized(_ client: CMIOExtensionClient, for stream: SillCameraStream) -> Bool {
        guard stream === sink else { return true }
        let seen = self.seen(client)
        let before = policy.feederPid
        let verdict = policy.sinkStart(client: client.clientID, seen: seen)
        // The line names no program outside /Applications (CameraFeedPolicy.line), so it is public: it is what tells why.
        let line = CameraFeedPolicy.line(seen, verdict: verdict, feederPid: before)
        publishDemand()
        switch verdict {
        case .accept:
            feederClient = client
            Log.feed.notice("\(line, privacy: .public)")
            return true
        case .refuse:
            Log.feed.error("\(line, privacy: .public)")
            return false
        }
    }

    func started(_ stream: SillCameraStream) {
        if stream === source {
            policy.sourceStarted()
            refreshApps(force: true)
            if timer == nil { startTimer() }
        } else if let client = feederClient, policy.feeder == client.clientID {
            consuming = true
            consume(from: client)
        }
    }

    func stopped(_ stream: SillCameraStream) {
        if stream === source {
            policy.sourceStopped()
            if !policy.running {
                timer?.cancel()
                timer = nil
            }
            publishDemand()
        } else if let client = feederClient {
            consuming = false
            policy.sinkStop(client: client.clientID)
            feederClient = nil
            newest = nil
            publishDemand()
            Log.feed.notice("Sill Camera: Sill stopped feeding it")
        }
    }

    func clientCame(_ client: CMIOExtensionClient) {
        connectedVersion[client.clientID] = CameraFeedLook.version(of: client.pid)
    }

    func clientLeft(_ client: CMIOExtensionClient) {
        connectedVersion[client.clientID] = nil
        if feederClient?.clientID == client.clientID {
            consuming = false
            feederClient = nil
            newest = nil
            Log.feed.notice("Sill Camera: Sill left")
        }
        policy.clientLeft(client.clientID, pid: client.pid)
        publishDemand()
    }

    // MARK: The sink

    /// Takes the feeder's frames as they come. CoreMediaIO's completion brings the next frame, or nothing; on
    /// nothing, the next try waits 5 ms, so an empty queue costs no busy loop.
    private func consume(from client: CMIOExtensionClient) {
        guard consuming, feederClient?.clientID == client.clientID else { return }
        sink.stream.consumeSampleBuffer(from: client) { [weak self] buffer, sequence, _, more, _ in
            guard let self else { return }
            self.queue.async {
                guard self.consuming, self.feederClient?.clientID == client.clientID else { return }
                guard let buffer else {
                    self.queue.asyncAfter(deadline: .now() + .milliseconds(5)) { self.consume(from: client) }
                    return
                }
                let now = Self.hostSeconds()
                self.sink.stream.notifyScheduledOutputChanged(
                    CMIOExtensionScheduledOutput(sequenceNumber: sequence, hostTimeInNanoseconds: UInt64(now * 1e9)))
                self.take(buffer, from: client, more: more, at: now)
                self.consume(from: client)
            }
        }
    }

    private func take(_ buffer: CMSampleBuffer, from client: CMIOExtensionClient, more: Bool, at now: Double) {
        guard let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        if CameraFeedPolicy.isWords(width: CVPixelBufferGetWidth(image), height: CVPixelBufferGetHeight(image),
                                    pixelFormat: CVPixelBufferGetPixelFormatType(image)) {
            said(image, by: client)
            return
        }
        let verdict = policy.frame(from: client.clientID, width: CVPixelBufferGetWidth(image),
                                   height: CVPixelBufferGetHeight(image),
                                   pixelFormat: CVPixelBufferGetPixelFormatType(image), more: more, at: now)
        switch verdict {
        case .send:
            newest = image
            send(image, at: now)
        case .kept:
            newest = image
        case .notFeeder, .notLive, .wrongSize, .wrongFormat:
            break
        }
    }

    /// What to show, from the feeder (CameraFeedPolicy.wordsLuma): the text in the buffer's luma.
    private func said(_ image: CVPixelBuffer, by client: CMIOExtensionClient) {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        var luma: [UInt8] = []
        if let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) {
            let stride = CVPixelBufferGetBytesPerRowOfPlane(image, 0), size = CameraFeedPolicy.wordsSize
            for row in 0..<size.height { luma += UnsafeRawBufferPointer(start: base + row * stride, count: size.width) }
        }
        CVPixelBufferUnlockBaseAddress(image, .readOnly)
        guard let text = CameraFeedPolicy.text(luma: luma), policy.said(text, by: client.clientID) else {
            Log.feed.error("Sill Camera: Sill said something that does not read")
            return
        }
        if policy.frameAt == nil { newest = nil }
        publishDemand()
        tickNow()
    }

    // MARK: The source

    private func startTimer() {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        t.schedule(deadline: .now(), repeating: CameraFeedPolicy.tickInterval, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in self?.tickNow() }
        t.resume()
        timer = t
    }

    private func tickNow() {
        let now = Self.hostSeconds()
        if now - appsCheckedAt >= 1 { refreshApps(force: false) }
        switch policy.tick(at: now) {
        case .frame?:
            if let image = newest { send(image, at: now) }
        case .placeholder(let p)?:
            if placeholder?.0 != p, let image = Placeholder.draw(p) { placeholder = (p, image) }
            if let image = placeholder?.1 { send(image, at: now) }
        case nil:
            break
        }
    }

    /// The apps that run the source stream, from CoreMediaIO's streaming clients, at most once a second.
    private func refreshApps(force: Bool) {
        appsCheckedAt = Self.hostSeconds()
        let apps = source.stream.streamingClients.map { CameraFeedPolicy.App(id: $0.signingID, pid: $0.pid) }
        if policy.appsNow(apps) || force { publishDemand() }
    }

    private func publishDemand() {
        let text = CameraFeedPolicy.encode(policy.demand)
        guard text != lastDemand else { return }
        lastDemand = text
        device.notifyPropertiesChanged([.sillDemand: CMIOExtensionPropertyState<AnyObject>(value: text as NSString)])
    }

    /// One picture out to every app that runs the source stream, stamped with this Mac's host clock now.
    private func send(_ image: CVPixelBuffer, at now: Double) {
        let key = "\(CVPixelBufferGetWidth(image))x\(CVPixelBufferGetHeight(image))-\(CVPixelBufferGetPixelFormatType(image))"
        var description = descriptions[key]
        if description == nil {
            var made: CMFormatDescription?
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: image,
                                                         formatDescriptionOut: &made)
            description = made
            if let made { descriptions[key] = made }
        }
        guard let description else { return }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: CMTimeScale(policy.fps)),
                                        presentationTimeStamp: CMTime(seconds: now, preferredTimescale: 1_000_000_000),
                                        decodeTimeStamp: .invalid)
        var buffer: CMSampleBuffer?
        let status = CMSampleBufferCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: image, dataReady: true,
                                                        makeDataReadyCallback: nil, refcon: nil,
                                                        formatDescription: description, sampleTiming: &timing,
                                                        sampleBufferOut: &buffer)
        guard status == noErr, let buffer else { return }
        source.stream.send(buffer, discontinuity: [], hostTimeInNanoseconds: UInt64(now * 1e9))
    }

    // MARK: Time and signatures

    /// This Mac's host clock, the one CoreMediaIO's streams run on, in seconds.
    static func hostSeconds() -> Double {
        CMTimeGetSeconds(CMClockGetTime(CMClockGetHostTimeClock()))
    }

    /// What Sill Camera can see of `client` (CameraFeedLook; CameraFeedPolicy.look decides): the code its process runs, by
    /// its connection's audit token, and its program. Read only; on the provider's queue. The connection is the feed's own,
    /// so no other process can take it over: a client that quits, or becomes another program, takes it with it.
    private func seen(_ client: CMIOExtensionClient) -> CameraFeedPolicy.Seen {
        let token = Self.auditToken(client).map { (bytes: $0, kind: CameraFeedPolicy.Token.connection) }
            ?? connectedVersion[client.clientID].map { (bytes: CameraFeedLook.token(pid: client.pid, version: $0), kind: .connected) }
        return CameraFeedLook.seen(signingID: client.signingID, pid: client.pid, team: team, token: token, pass: pass)
    }

    /// The audit token of the client's connection, as the system gave it to CoreMediaIO: CMIOExtensionClient holds it
    /// (`auditToken`, a struct of eight 32-bit words) but the SDK does not say so, hence by name, and nil where a macOS has
    /// none (`connectedVersion` stands in).
    static func auditToken(_ client: CMIOExtensionClient) -> Data? {
        let name = "auditToken"
        guard client.responds(to: NSSelectorFromString(name)), let value = client.value(forKey: name) as? NSValue else { return nil }
        var size = 0
        NSGetSizeAndAlignment(value.objCType, &size, nil)
        guard size == 32 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        value.getValue(&bytes, size: size)
        return Data(bytes)
    }

    /// This Sill Camera's own team (its own signature, which its sandbox lets it read), once.
    static func ownTeam() -> String? {
        var me: SecCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(me, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return nil }
        let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
        return team?.isEmpty == false ? team : nil
    }
}

/// One of Sill Camera's two streams: the source apps read, or the sink Sill for Mac feeds. Both offer the same
/// formats; the device decides.
final class SillCameraStream: NSObject, CMIOExtensionStreamSource {
    private(set) var stream: CMIOExtensionStream!
    private unowned let owner: SillCameraDevice
    let direction: CMIOExtensionStream.Direction
    private let streamFormats: [CMIOExtensionStreamFormat]

    init(name: String, id: UUID, direction: CMIOExtensionStream.Direction, owner: SillCameraDevice) {
        self.owner = owner
        self.direction = direction
        self.streamFormats = CameraFeedPolicy.formats.compactMap { f in
            var description: CMFormatDescription?
            CMVideoFormatDescriptionCreate(allocator: kCFAllocatorDefault, codecType: CameraFeedPolicy.pixelFormat,
                                           width: Int32(f.width), height: Int32(f.height), extensions: nil,
                                           formatDescriptionOut: &description)
            guard let description else { return nil }
            return CMIOExtensionStreamFormat(formatDescription: description,
                                             maxFrameDuration: CMTime(value: 1, timescale: CMTimeScale(CameraFeedPolicy.fpsRange.lowerBound)),
                                             minFrameDuration: CMTime(value: 1, timescale: CMTimeScale(CameraFeedPolicy.fpsRange.upperBound)),
                                             validFrameDurations: nil)
        }
        super.init()
        stream = CMIOExtensionStream(localizedName: name, streamID: id, direction: direction, clockType: .hostTime, source: self)
    }

    var formats: [CMIOExtensionStreamFormat] { streamFormats }

    var availableProperties: Set<CMIOExtensionProperty> {
        var p: Set<CMIOExtensionProperty> = [.streamActiveFormatIndex, .streamFrameDuration]
        if direction == .sink {
            p.formUnion([.streamSinkBufferQueueSize, .streamSinkBuffersRequiredForStartup, .streamSinkBufferUnderrunCount,
                         .streamSinkEndOfData])
        }
        return p
    }

    func streamProperties(forProperties properties: Set<CMIOExtensionProperty>) throws -> CMIOExtensionStreamProperties {
        let p = CMIOExtensionStreamProperties(dictionary: [:])
        if properties.contains(.streamActiveFormatIndex) { p.activeFormatIndex = owner.formatIndex(of: self) }
        if properties.contains(.streamFrameDuration) {
            p.frameDuration = CMTime(value: 1, timescale: CMTimeScale(owner.fps))
        }
        if direction == .sink {
            if properties.contains(.streamSinkBufferQueueSize) { p.sinkBufferQueueSize = CameraFeedPolicy.sinkQueueSize }
            if properties.contains(.streamSinkBuffersRequiredForStartup) { p.sinkBuffersRequiredForStartup = 1 }
            if properties.contains(.streamSinkBufferUnderrunCount) { p.sinkBufferUnderrunCount = 0 }
            if properties.contains(.streamSinkEndOfData) { p.sinkEndOfData = 0 }
        }
        return p
    }

    func setStreamProperties(_ streamProperties: CMIOExtensionStreamProperties) throws {
        if let index = streamProperties.activeFormatIndex { owner.formatChosen(index, by: self) }
        if let duration = streamProperties.frameDuration { owner.frameDurationChosen(CMTimeGetSeconds(duration), by: self) }
    }

    func authorizedToStartStream(for client: CMIOExtensionClient) -> Bool {
        owner.authorized(client, for: self)
    }

    func startStream() throws { owner.started(self) }

    func stopStream() throws { owner.stopped(self) }
}
#endif
