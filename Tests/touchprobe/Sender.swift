// TEST ONLY (Tests/touchprobe/README.md): the probe's one virtual HID device, made with IOKit's IOHIDUserDevice, the way
// Sill makes its game controllers and would make a touchscreen, so what the trials show holds for Sill; and what the probe
// reads about the device and about this process. Never part of Sill.
//
// Only `runTrials` and `runLockTrial` call `ProbeDevice.make`, and only under `--send`, which only `run.sh trials` and
// `run.sh lock` pass: a device is made only by Noah, on his Mac. Nothing here posts a CGEvent or an NSEvent: the device's
// reports go into the HID system as a real digitizer's would, and macOS alone decides what they become.
//
// A device exists for one trial: made, its script played, then cancelled; and it goes in any case when this process exits.
import AppKit
import ApplicationServices
import ColorSync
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

final class ProbeDevice {
    let kind: ProbeKind
    let serial: String
    private var device: IOHIDUserDevice?
    private var reportsSent = 0
    private(set) var reportErrors: [String] = []

    static let product = "Sill Touch Probe"
    private static let queue = DispatchQueue(label: "touchprobe.device", qos: .userInteractive)

    private init(kind: ProbeKind, serial: String, device: IOHIDUserDevice) {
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
        var properties: [String: Any] = [
            kIOHIDReportDescriptorKey: Data(descriptor), kIOHIDVendorIDKey: Digitizer.vendorID, kIOHIDProductIDKey: Digitizer.productID,
            kIOHIDProductKey: "\(product) (\(kind.rawValue))", kIOHIDManufacturerKey: "Sill (test only)", kIOHIDSerialNumberKey: serial,
            kIOHIDTransportKey: kind.descriptorKind == .touchscreen ? kIOHIDTransportVirtualValue : kIOHIDTransportUSBValue,
        ]
        if let u = label.displayUUID { properties[DeviceLabel.displayUUIDKey] = u }
        if label.displayIntegrated { properties[kIOHIDDisplayIntegratedKey] = true }
        if label.collectionDispatch { properties[DeviceLabel.collectionDispatchKey] = true }
        log("device: \(label.words)")
        log("device: descriptor \(descriptor.count) bytes: \(Digitizer.hex(descriptor))")
        guard let device = IOHIDUserDeviceCreateWithProperties(kCFAllocatorDefault, properties as CFDictionary, 0) else {
            return (nil, ProbeEntitlement.present()
                ? "IOHIDUserDeviceCreateWithProperties returned nothing although the entitlement is present"
                : "IOHIDUserDeviceCreateWithProperties returned nothing: this build has no \(ProbeEntitlement.key) entitlement")
        }
        IOHIDUserDeviceSetDispatchQueue(device, queue)
        // macOS may ask for the feature report (Contact Count Maximum); the answer carries the report ID first.
        let feature = Digitizer.featureReport(kind.descriptorKind)
        IOHIDUserDeviceRegisterGetReportBlock(device) { type, id, buffer, length in
            guard type == kIOHIDReportTypeFeature, let f = feature, id == UInt32(Digitizer.featureReportID), length.pointee >= f.count else {
                log("device: get report type \(type.rawValue) id \(id) (max \(length.pointee)): not answered")
                return kIOReturnUnsupported
            }
            for (i, b) in f.enumerated() { buffer[i] = b }
            length.pointee = f.count
            log("device: get report feature id \(id): answered \(Digitizer.hex(f))")
            return kIOReturnSuccess
        }
        IOHIDUserDeviceRegisterSetReportBlock(device) { type, id, _, length in
            log("device: set report type \(type.rawValue) id \(id), \(length) bytes")
            return kIOReturnSuccess
        }
        // The header: released only once it is cancelled and its cancel handler has run, which holds it until then.
        IOHIDUserDeviceSetCancelHandler(device) { withExtendedLifetime(device) {} }
        IOHIDUserDeviceActivate(device)
        // Reports sent before macOS has put its event service on the device are dropped without a word.
        var waited = 0.0
        while !serviceReady(serial: serial), waited < 3 {
            try? await Task.sleep(nanoseconds: 20_000_000); waited += 0.02
        }
        return (ProbeDevice(kind: kind, serial: serial, device: device),
                "made; " + (waited < 3 ? String(format: "its event service was there after %.2f s", waited) : "NO event service after 3 s"))
    }

    /// Whether macOS has attached an event service to the device: a line of `registry` below the device's own.
    static func serviceReady(serial: String) -> Bool { registry(serial: serial).contains { $0.contains("HIDEventService") } }

    func send(_ bytes: [UInt8]) async {
        guard let device else { return }
        let result = bytes.withUnsafeBufferPointer { IOHIDUserDeviceHandleReportWithTimeStamp(device, mach_absolute_time(), $0.baseAddress!, $0.count) }
        if result == kIOReturnSuccess { reportsSent += 1 }
        else if reportErrors.count < 5 { reportErrors.append(String(format: "0x%08x", UInt32(bitPattern: result))) }
    }

    var sent: Int { reportsSent }

    /// Cancels the device: macOS sees it unplugged.
    func remove() { if let device { IOHIDUserDeviceCancel(device) }; device = nil }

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
