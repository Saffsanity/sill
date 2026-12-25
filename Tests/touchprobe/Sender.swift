// TEST ONLY (Tests/touchprobe/README.md): the probe's one virtual HID device, made with CoreHID's HIDVirtualDevice
// (macOS 15, in the macOS 27.0 SDK), and what the probe reads about it and about this process. Never part of Sill.
//
// Only `Probe.runTrials` calls `ProbeDevice.make`, and only under `--send`, which only `run.sh trials` passes: a
// device is made only on Noah's word, on his Mac, after macOS 27.3. Nothing here posts a CGEvent or an NSEvent: the
// device's reports go into the HID system as a real digitizer's would, and macOS alone decides what they become.
//
// A device exists for one trial: made, its script played, then dropped. HIDVirtualDevice has no cancel of its own;
// the device goes when the last reference to it does (its deinit), and in any case when this process exits, as
// every IOHIDUserDevice does.
import AppKit
import ApplicationServices
import ColorSync
import CoreHID
import Foundation
import IOKit
import IOKit.hid
import Security

enum ProbeEntitlement {
    static let key = "com.apple.developer.hid.virtual.device"

    /// Whether this process's own signature carries the entitlement (Security's SecTask, read only).
    static func present() -> Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, key as CFString, nil) else { return false }
        return (value as? Bool) == true
    }
}

/// What this process may do, read without asking for anything (none of these calls shows a prompt).
enum ProbePermissions {
    static func snapshot() -> String {
        func access(_ t: IOHIDRequestType) -> String {
            switch IOHIDCheckAccess(t) {
            case kIOHIDAccessTypeGranted: return "granted"
            case kIOHIDAccessTypeDenied: return "denied"
            default: return "not asked"
            }
        }
        return "Accessibility \(AXIsProcessTrusted() ? "granted" : "not granted"); Input Monitoring \(access(kIOHIDRequestTypeListenEvent)); posting events \(access(kIOHIDRequestTypePostEvent))"
    }
}

@available(macOS 15, *)
struct ProbeDeviceDelegate: HIDVirtualDeviceDelegate {
    let kind: DescriptorKind
    let log: @Sendable (String) -> Void

    func hidVirtualDevice(_ device: HIDVirtualDevice, receivedSetReportRequestOfType type: HIDReportType, id: HIDReportID?, data: Data) async throws {
        log("device: set report \(type) id \(id.map { String($0.rawValue) } ?? "none"): \(Digitizer.hex([UInt8](data)))")
    }

    /// macOS may ask for the feature report (Contact Count Maximum) before it takes the device. The answer carries
    /// the report ID first, as IOKit's reports do (uncertain for CoreHID: the report says what was asked).
    func hidVirtualDevice(_ device: HIDVirtualDevice, receivedGetReportRequestOfType type: HIDReportType, id: HIDReportID?, maxSize: Int) async throws -> Data {
        let idWords = id.map { String($0.rawValue) } ?? "none"
        if type == .feature, let f = Digitizer.featureReport(kind), id == nil || id?.rawValue == Digitizer.featureReportID {
            log("device: get report feature id \(idWords) (max \(maxSize)): answered \(Digitizer.hex(f))")
            return Data(f.prefix(max(1, maxSize)))
        }
        log("device: get report \(type) id \(idWords) (max \(maxSize)): not answered")
        throw HIDDeviceError.unsupported
    }
}

@available(macOS 15, *)
final class ProbeDevice {
    let kind: ProbeKind
    let serial: String
    private var device: HIDVirtualDevice?
    private var reportsSent = 0
    private(set) var reportErrors: [String] = []

    static let product = "Sill Touch Probe"

    private init(kind: ProbeKind, serial: String, device: HIDVirtualDevice) {
        self.kind = kind; self.serial = serial; self.device = device
    }

    /// The display's UUID as text: what `DeviceLabel.displayUUIDKey` wants (a string; anything else is turned away).
    static func displayUUID(_ id: CGDirectDisplayID) -> String? {
        CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
    }

    /// The device for a trial, or why not. `widthMM`/`heightMM`: the target display's physical size.
    static func make(_ kind: ProbeKind, display: CGDirectDisplayID, widthMM: Double, heightMM: Double, trial: Int,
                     log: @escaping @Sendable (String) -> Void) async -> (ProbeDevice?, String) {
        let descriptor = Digitizer.descriptor(kind.descriptorKind, widthMM: widthMM, heightMM: heightMM)
        let serial = "SillTouchProbe-\(ProcessInfo.processInfo.processIdentifier)-\(trial)"
        let label = DeviceLabel.of(kind, displayUUID: displayUUID(display))
        if (kind == .touchscreen || kind == .touchscreenPlain) && label.displayUUID == nil {
            return (nil, "macOS gave no UUID for display \(display), so the touchscreen could not say which display it is on")
        }
        var extra: [String: AnyObject] = [:]
        if let u = label.displayUUID { extra[DeviceLabel.displayUUIDKey] = u as NSString }
        if label.displayIntegrated { extra[kIOHIDDisplayIntegratedKey] = NSNumber(value: true) }
        if label.collectionDispatch { extra[DeviceLabel.collectionDispatchKey] = NSNumber(value: true) }
        let transport: HIDDeviceTransport = kind.descriptorKind == .touchscreen ? .virtual : .usb
        log("device: \(label.words)")
        let properties = HIDVirtualDevice.Properties(
            descriptor: Data(descriptor), vendorID: Digitizer.vendorID, productID: Digitizer.productID,
            transport: transport, product: "\(product) (\(kind.rawValue))", manufacturer: "Sill (test only)",
            serialNumber: serial, extraProperties: extra.isEmpty ? nil : extra)
        log("device: descriptor \(descriptor.count) bytes: \(Digitizer.hex(descriptor))")
        guard let device = HIDVirtualDevice(properties: properties) else {
            let why = ProbeEntitlement.present()
                ? "HIDVirtualDevice(properties:) returned nil although the entitlement is present"
                : "HIDVirtualDevice(properties:) returned nil: this build has no \(ProbeEntitlement.key) entitlement"
            return (nil, why)
        }
        await device.activate(delegate: ProbeDeviceDelegate(kind: kind.descriptorKind, log: log))
        // Reports sent before macOS has put its event service on the device are dropped without a word.
        var waited = 0.0
        while !serviceReady(serial: serial), waited < 3 {
            try? await Task.sleep(nanoseconds: 20_000_000); waited += 0.02
        }
        return (ProbeDevice(kind: kind, serial: serial, device: device),
                "made and activated (\(device.description)); " + (waited < 3 ? String(format: "its event service was there after %.2f s", waited) : "NO event service after 3 s"))
    }

    /// Whether macOS has attached an event service to the device: a line of `registry` below the device's own.
    static func serviceReady(serial: String) -> Bool { registry(serial: serial).contains { $0.contains("HIDEventService") } }

    func send(_ bytes: [UInt8]) async {
        guard let device else { return }
        do {
            try await device.dispatchInputReport(data: Data(bytes), timestamp: .now)
            reportsSent += 1
        } catch {
            if reportErrors.count < 5 { reportErrors.append("\(error)") }
        }
    }

    var sent: Int { reportsSent }

    /// Drops the device: macOS sees it unplugged.
    func remove() { device = nil }

    /// What the I/O Registry shows for the device and everything macOS attached under it: each entry's class and
    /// the properties that say what macOS took it for. Read only.
    static func registry(serial: String) -> [String] {
        var out: [String] = []
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDUserDevice"), &iterator) == KERN_SUCCESS else {
            return ["registry: no IOHIDUserDevice list"]
        }
        defer { IOObjectRelease(iterator) }
        let keys = [DeviceLabel.displayUUIDKey, DeviceLabel.collectionDispatchKey, "Product", "Transport", "PrimaryUsagePage", "PrimaryUsage", "Built-In", "DisplayIntegrated",
                    "SurfaceDimensions", "DeviceUsagePairs", "HIDEventServiceProperties", "MTFW", "DigitizerSurfaceSwitch"]
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let s = IORegistryEntryCreateCFProperty(service, kIOHIDSerialNumberKey as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            guard s == serial else { continue }
            func describe(_ entry: io_registry_entry_t, depth: Int) {
                var name = [CChar](repeating: 0, count: 128)
                IOObjectGetClass(entry, &name)
                var props: [String] = []
                for k in keys {
                    if let v = IORegistryEntryCreateCFProperty(entry, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() {
                        props.append("\(k)=\(String(describing: v).replacingOccurrences(of: "\n", with: " "))")
                    }
                }
                out.append(String(repeating: "  ", count: depth) + String(cString: name) + (props.isEmpty ? "" : " " + props.joined(separator: " ")))
                var children: io_iterator_t = 0
                guard IORegistryEntryGetChildIterator(entry, kIOServicePlane, &children) == KERN_SUCCESS else { return }
                defer { IOObjectRelease(children) }
                while case let child = IOIteratorNext(children), child != 0 {
                    describe(child, depth: depth + 1)
                    IOObjectRelease(child)
                }
            }
            describe(service, depth: 0)
        }
        return out.isEmpty ? ["registry: no device with serial \(serial)"] : out
    }
}
