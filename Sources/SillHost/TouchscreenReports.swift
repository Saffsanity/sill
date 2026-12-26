import Foundation

/// The touchscreen Sill makes (VirtualTouchscreen): its HID report descriptor, and the reports that say where the
/// fingers are. Pure; Tests/checks/native-touch reads the descriptor back with a small reader of its own.
///
/// A Digitizer (page 0x0D) Touch Screen (usage 0x04) with ten fingers in every report. What each finger must say is
/// from Apple's published driver (IOHIDFamily, IOHIDEventDriver.cpp, createDigitizerTransducerEventForReport):
/// - Touch Valid (0x47) 1, on the report it lifts in too: 1 is a finger, 0 a hand, and the Dock takes fingers alone.
/// - A contact number that is never 0: an unused place in the report reads as contact 0 not touching, so a finger
///   numbered 0 would be lifted by every empty place after it.
/// - A lift is its tip off and out of range, at its last place. Tip and Untouch (0x34) together is a cancel: the touch
///   ends without having been a tap.
/// Byte for byte the descriptor and the reports of the test app (Tests/touchprobe), whose trials so hold for Sill: a change
/// here is a change there, and the trials run again.
enum TouchscreenReports {
    static let reportID: UInt8 = 1, featureID: UInt8 = 2
    static let fingers = 10
    static let logicalMax = 32767

    /// One finger in a report: its number, 1 to 10, and where it is on the display, 0 to 1 each way.
    struct Finger: Equatable {
        enum State: Equatable { case down, cancelled, lifted }
        var id: Int
        var x: Double
        var y: Double
        var state: State = .down
    }

    /// Report 1 for these fingers, those lifting in it included. The report has no gap before a finger.
    static func report(_ given: [Finger], scanTime: Int) -> [UInt8] {
        let list = given.prefix(fingers)
        var r: [UInt8] = [reportID]
        for f in list {
            // tip bit 0, in range bit 1, touch valid bit 2, untouch bit 3
            switch f.state {
            case .down: r.append(0b0111)
            case .cancelled: r.append(0b1111)
            case .lifted: r.append(0b0100)
            }
            r.append(UInt8(truncatingIfNeeded: f.id))
            r += le16(units(f.x)) + le16(units(f.y))
        }
        r += [UInt8](repeating: 0, count: 6 * (fingers - list.count))
        r += le16(scanTime & 0xFFFF)
        r.append(UInt8(list.count))
        return r
    }

    /// The answer when macOS asks for report 2: how many fingers at once.
    static let feature: [UInt8] = [featureID, UInt8(fingers)]

    /// A fraction of the display in the report's units.
    static func units(_ v: Double) -> Int { Int((min(1, max(0, v.isNaN ? 0 : v)) * Double(logicalMax)).rounded()) }

    private static func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }

    static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined(separator: " ") }

    /// `widthMM`, `heightMM`: the display's own size (CGDisplayScreenSize), 300 × 200 where macOS gives none.
    static func descriptor(widthMM: Double, heightMM: Double) -> [UInt8] {
        let known = widthMM > 0 && heightMM > 0
        let w = known ? min(32767, Int((widthMM * 10).rounded())) : 3000, h = known ? min(32767, Int((heightMM * 10).rounded())) : 2000
        let finger: [UInt8] =
            [0x09, 0x22, 0xA1, 0x02,                                                    // Finger, a logical collection
             0x09, 0x42, 0x09, 0x32, 0x09, 0x47, 0x09, 0x34,                            // Tip Switch, In Range, Touch Valid, Untouch
             0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x04, 0x81, 0x02,                // a bit each
             0x95, 0x04, 0x81, 0x03,                                                    // four bits of padding
             0x09, 0x51, 0x15, 0x00, 0x25, UInt8(fingers), 0x75, 0x08, 0x95, 0x01, 0x81, 0x02,       // Contact Identifier
             0xA4, 0x05, 0x01, 0x15, 0x00, 0x26] + le16(logicalMax)                      // Push; Generic Desktop, 0…32767
            + [0x75, 0x10, 0x95, 0x01, 0x55, 0x0E, 0x65, 0x11,                          // 16 bits, in 0.1 mm
               0x09, 0x30, 0x35, 0x00, 0x46] + le16(w) + [0x81, 0x02]                   // X
            + [0x09, 0x31, 0x35, 0x00, 0x46] + le16(h) + [0x81, 0x02, 0xB4, 0xC0]       // Y; Pop, End Collection
        var d: [UInt8] = [0x05, 0x0D, 0x09, 0x04, 0xA1, 0x01, 0x85, reportID]           // Digitizer: Touch Screen
        for _ in 0..<fingers { d += finger }
        d += [0x09, 0x56, 0xA4, 0x55, 0x0C, 0x66, 0x01, 0x10, 0x15, 0x00, 0x27, 0xFF, 0xFF, 0x00, 0x00,
              0x75, 0x10, 0x95, 0x01, 0x81, 0x02, 0xB4,                                 // Scan Time, 100 µs
              0x09, 0x54, 0x15, 0x00, 0x25, 0x7F, 0x75, 0x08, 0x95, 0x01, 0x81, 0x02,   // Contact Count
              0x85, featureID, 0x09, 0x55, 0x15, 0x00, 0x25, UInt8(fingers), 0x75, 0x08, 0x95, 0x01, 0xB1, 0x02,   // Contact Count Maximum
              0xC0]
        return d
    }
}
