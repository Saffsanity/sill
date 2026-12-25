import AppKit
import Foundation
@preconcurrency import IOKit
import IOKit.hid

/// The touchscreen the Mac's apps see (native touch, NativeTouchPolicy): one virtual HID device, made with
/// IOHIDUserDevice as the game controllers are (VirtualPads), under the same entitlement.
///
/// UNPROVEN until Noah has run the test app (Tests/touchprobe), which makes the same device in the same way: no agent makes
/// one. A real one is made only by Sill.app, signed with the entitlement, and only with NativeTouchPolicy.key set.
///
/// What ties it to a display is `displayUUID`, a label Apple does not document: macOS's window server reads it once, as the
/// device attaches, as a string, and turns away a touchscreen without a usable one (its own text, macOS 27.3.1: "digitizer
/// service has no usable displayUUID property; treating as no digitizer added"). An update may change that, so making the
/// device is not taken for success: `made` waits for macOS to put its event service on it (earlier reports are dropped)
/// and for the display to say it takes touches (NSScreen.touchCapabilities, macOS 27), and a touchscreen that comes to
/// neither within `patience` is removed: the policy then refuses that display, and devices use Direct Touch. While a
/// Sidecar iPad already makes every display say so, the second look can tell nothing.
///
/// Threading: every call on NativeTouchHub's queue, which is the device's dispatch queue too; the look at the screens hops
/// to the main actor.
final class VirtualTouchscreen: @unchecked Sendable {
    enum Mode: Equatable {
        /// Sill.app, signed with the entitlement.
        case real
        /// TEST ONLY: no device; each report printed (SILL_TEST_NATIVE_TOUCH=log on a synthetic host), or every one refused.
        case log(refuses: Bool)
        /// This build cannot make one.
        case unable
    }

    static let product = "Sill Touchscreen"
    static let displayUUIDKey = "displayUUID", collectionDispatchKey = "DigitizerCollectionDispatch"
    /// How long macOS has to take the touchscreen.
    static let patience = 3.0

    let mode: Mode
    private let queue: DispatchQueue
    private var device: IOHIDUserDevice?
    private var began = 0.0
    /// This touchscreen's own serial number, by which it is found among macOS's devices.
    private var serial = ""
    private var count = 0

    init(mode: Mode, queue: DispatchQueue) {
        self.mode = mode
        self.queue = queue
    }

    var canMake: Bool { mode != .unable }

    static func mode(synthetic: Bool, testHook: String?) -> Mode {
        if synthetic {
            switch testHook {
            case "log": return .log(refuses: false)
            case "refuse": return .log(refuses: true)
            default: return .unable
            }
        }
        return PadEntitlement.present() ? .real : .unable
    }

    /// Makes the touchscreen for `target`, and says on the queue whether macOS took it. A device made before is gone first.
    func make(_ target: NativeTouchPolicy.Target, made: @escaping (Bool) -> Void) {
        remove()
        let descriptor = TouchscreenReports.descriptor(widthMM: target.widthMM, heightMM: target.heightMM)
        switch mode {
        case .unable: queue.async { made(false) }
        case .log(let refuses):
            began = ProcessInfo.processInfo.systemUptime
            print("Test touch: touchscreen for display \(target.displayID) (\(target.uuid)), \(descriptor.count)-byte descriptor\(refuses ? ", refused" : "")")
            queue.async { made(!refuses) }
        case .real:
            count += 1
            serial = "Sill-touch-\(ProcessInfo.processInfo.processIdentifier)-\(count)"
            let properties: [String: Any] = [
                kIOHIDReportDescriptorKey: Data(descriptor),
                kIOHIDVendorIDKey: PadReports.vendorID, kIOHIDProductIDKey: 0x5112,
                kIOHIDProductKey: Self.product, kIOHIDManufacturerKey: "Sill",
                kIOHIDSerialNumberKey: serial,
                kIOHIDTransportKey: kIOHIDTransportVirtualValue,
                Self.displayUUIDKey: target.uuid,
                kIOHIDDisplayIntegratedKey: true,
                Self.collectionDispatchKey: true,
            ]
            guard let device = IOHIDUserDeviceCreateWithProperties(kCFAllocatorDefault, properties as CFDictionary, 0) else {
                queue.async { made(false) }
                return
            }
            IOHIDUserDeviceSetDispatchQueue(device, queue)
            IOHIDUserDeviceRegisterGetReportBlock(device) { type, id, buffer, length in
                let f = TouchscreenReports.feature
                guard type == kIOHIDReportTypeFeature, id == UInt32(TouchscreenReports.featureID), length.pointee >= f.count else { return kIOReturnUnsupported }
                for (i, b) in f.enumerated() { buffer[i] = b }
                length.pointee = f.count
                return kIOReturnSuccess
            }
            IOHIDUserDeviceRegisterSetReportBlock(device) { _, _, _, _ in kIOReturnSuccess }
            // Released only once it is cancelled and its cancel handler has run, which holds it until then (the header).
            IOHIDUserDeviceSetCancelHandler(device) { withExtendedLifetime(device) {} }
            IOHIDUserDeviceActivate(device)
            self.device = device
            began = ProcessInfo.processInfo.systemUptime
            look(device, display: target.displayID, made: made)
        }
    }

    /// Every 20 ms until macOS has taken it, or `patience` is over.
    private func look(_ device: IOHIDUserDevice, display: UInt32, made: @escaping (Bool) -> Void) {
        queue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            guard let self, self.device === device else { return }       // removed meanwhile: nobody waits
            let late = ProcessInfo.processInfo.systemUptime - self.began > Self.patience
            guard Self.hasEventService(self.serial) else { return late ? made(false) : self.look(device, display: display, made: made) }
            Task { @MainActor in
                let takes = Self.takesTouches(display)
                self.queue.async {
                    guard self.device === device else { return }
                    if takes { made(true) } else if late { made(false) } else { self.look(device, display: display, made: made) }
                }
            }
        }
    }

    /// Whether macOS has put its event service on the device: reports sent before are dropped without a word.
    private static func hasEventService(_ serial: String) -> Bool {
        var devices: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDUserDevice"), &devices) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(devices) }
        while case let device = IOIteratorNext(devices), device != 0 {
            defer { IOObjectRelease(device) }
            let its = IORegistryEntryCreateCFProperty(device, kIOHIDSerialNumberKey as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            guard its == serial else { continue }
            var under: io_iterator_t = 0
            guard IORegistryEntryCreateIterator(device, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &under) == KERN_SUCCESS else { return false }
            defer { IOObjectRelease(under) }
            while case let entry = IOIteratorNext(under), entry != 0 {
                defer { IOObjectRelease(entry) }
                if IOObjectConformsTo(entry, "IOHIDEventService") != 0 { return true }
            }
        }
        return false
    }

    /// Whether the display says it takes touches (macOS 27).
    @MainActor private static func takesTouches(_ display: UInt32) -> Bool {
        guard #available(macOS 27, *) else { return false }
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return NSScreen.screens.first { ($0.deviceDescription[key] as? NSNumber)?.uint32Value == display }?.touchCapabilities.contains(.multiTouch) == true
    }

    func report(_ fingers: [TouchscreenReports.Finger]) {
        let bytes = TouchscreenReports.report(fingers, scanTime: Int(ProcessInfo.processInfo.systemUptime * 10_000))
        switch mode {
        case .unable: return
        case .log:
            let words = fingers.map { f in
                String(format: "%d %@ %.4f,%.4f", f.id, f.state == .down ? "down" : f.state == .lifted ? "lifted" : "cancelled", f.x, f.y)
            }
            print("Test touch: report [\(words.joined(separator: "; "))] \(bytes.count) bytes")
        case .real:
            guard let device else { return }
            let result = bytes.withUnsafeBufferPointer { IOHIDUserDeviceHandleReportWithTimeStamp(device, mach_absolute_time(), $0.baseAddress!, $0.count) }
            if result != kIOReturnSuccess { Stats.shared.bump("touch.reportFailed") }
        }
    }

    /// The touchscreen removed: macOS sees it unplugged.
    func remove() {
        if case .log = mode, began != 0 { print("Test touch: touchscreen removed") }
        if let device { IOHIDUserDeviceCancel(device) }
        device = nil
        began = 0
    }
}
