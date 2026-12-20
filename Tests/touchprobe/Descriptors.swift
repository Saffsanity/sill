// TEST ONLY (Tests/touchprobe/README.md): the HID report descriptors the probe's virtual device presents, the
// reports it sends, and a small descriptor parser that checks the two agree. Pure: Foundation only, no IOKit, no
// CoreHID, no AppKit, so `run.sh selftest` compiles it alone and runs it without making any device.
//
// The three kinds the probe compares (README.md, "What it makes"):
// - touchscreen: Digitizer page 0x0D, usage 0x04 Touch Screen, five Finger collections (0x22) in one report, each
//   Tip Switch 0x42, In Range 0x32, Contact Identifier 0x51, X and Y (Generic Desktop 0x30/0x31, absolute,
//   0...32767 over the whole display), then Scan Time 0x56 and Contact Count 0x54; a feature report with Contact Count
//   Maximum 0x55. This is the layout of the usual multi-touch touchscreen (the "parallel" form: every contact in
//   every report; Windows' Precision Touch layout without its vendor certification blob, which only Windows reads).
// - touchpad: the same fingers under usage 0x05 Touch Pad, each with Confidence 0x47, plus Button 1, and the
//   features Contact Count Maximum and Pad Type 0x59 (0 = depressible).
// - pen: usage 0x02 Pen, one Stylus collection (0x20): Tip Switch, Barrel Switch 0x44, Invert 0x3C, Eraser 0x45,
//   In Range, X, Y, Tip Pressure 0x30 (0...1023).
import Foundation

enum ProbeKind: String, CaseIterable {
    case touchscreen
    /// The touchscreen's descriptor, presented as built in and on a display (`Built-In`, `DisplayIntegrated`,
    /// transport SPI): as close to a MacBook's own touch display as public properties go.
    case touchscreenBuiltIn = "touchscreen-builtin"
    case pen
    case touchpad

    var descriptorKind: DescriptorKind {
        switch self {
        case .touchscreen, .touchscreenBuiltIn: return .touchscreen
        case .pen: return .pen
        case .touchpad: return .touchpad
        }
    }

    /// How many contacts at once it can report.
    var maxContacts: Int { descriptorKind == .pen ? 1 : Digitizer.slots }
}

enum DescriptorKind { case touchscreen, touchpad, pen }

/// One contact in a frame: `x`, `y` are fractions (0...1) of the surface, which for a touchscreen or a pen is the
/// whole display it is meant to belong to.
struct Contact: Equatable {
    var id: Int
    var touching: Bool
    var x: Double
    var y: Double
    var pressure: Double = 1
}

enum Digitizer {
    static let reportID: UInt8 = 1
    static let featureReportID: UInt8 = 2
    /// Contact slots in one report (parallel mode). The probe's script uses at most two.
    static let slots = 5
    static let logicalMax = 32767
    static let pressureMax = 1023
    /// pid.codes' open-source vendor ID with its test product ID, for private testing: no real device's.
    static let vendorID: UInt32 = 0x1209
    static let productID: UInt32 = 0x0001

    // MARK: Descriptors

    /// `widthMM`, `heightMM`: the surface's physical size (the display's, from CGDisplayScreenSize), sent as
    /// Physical Maximum in 0.1 mm (unit cm, exponent -2). Zero or less falls back to 300 x 200 mm.
    static func descriptor(_ kind: DescriptorKind, widthMM: Double, heightMM: Double) -> [UInt8] {
        let w = widthMM > 0 ? Int((widthMM * 10).rounded()) : 3000
        let h = heightMM > 0 ? Int((heightMM * 10).rounded()) : 2000
        var d = HIDBuilder()
        switch kind {
        case .touchscreen, .touchpad:
            d.usagePage(0x0D)
            d.usage(kind == .touchscreen ? 0x04 : 0x05)
            d.collection(0x01)                       // Application
            d.reportID(reportID)
            for _ in 0..<slots {
                d.usage(0x22)                        // Finger
                d.collection(0x02)                   // Logical
                d.usage(0x42)                        // Tip Switch
                d.usage(0x32)                        // In Range
                if kind == .touchpad { d.usage(0x47) } // Confidence
                d.logical(0, 1); d.reportSize(1); d.reportCount(kind == .touchpad ? 3 : 2); d.input(0x02)
                d.reportCount(kind == .touchpad ? 5 : 6); d.input(0x03) // padding to the byte
                d.usage(0x51)                        // Contact Identifier
                d.logical(0, 255); d.reportSize(8); d.reportCount(1); d.input(0x02)
                xy(&d, w: w, h: h)
                d.endCollection()
            }
            d.usage(0x56)                            // Scan Time, in 100 µs
            d.push()
            d.unitExponent(-4); d.unit(0x1001)       // seconds
            d.logical(0, 65535); d.reportSize(16); d.reportCount(1); d.input(0x02)
            d.pop()
            d.usage(0x54)                            // Contact Count
            d.logical(0, 127); d.reportSize(8); d.reportCount(1); d.input(0x02)
            if kind == .touchpad {
                d.usagePage(0x09); d.usage(0x01)     // Button 1
                d.logical(0, 1); d.reportSize(1); d.reportCount(1); d.input(0x02)
                d.reportCount(7); d.input(0x03)
                d.usagePage(0x0D)
            }
            d.reportID(featureReportID)
            d.usage(0x55)                            // Contact Count Maximum
            d.logical(0, slots); d.reportSize(8); d.reportCount(1); d.feature(0x02)
            if kind == .touchpad {
                d.usage(0x59)                        // Pad Type
                d.logical(0, 15); d.reportSize(8); d.reportCount(1); d.feature(0x02)
            }
            d.endCollection()
        case .pen:
            d.usagePage(0x0D)
            d.usage(0x02)                            // Pen
            d.collection(0x01)
            d.reportID(reportID)
            d.usage(0x20)                            // Stylus
            d.collection(0x00)                       // Physical
            d.usage(0x42); d.usage(0x44); d.usage(0x3C); d.usage(0x45); d.usage(0x32)
            d.logical(0, 1); d.reportSize(1); d.reportCount(5); d.input(0x02)
            d.reportCount(3); d.input(0x03)
            xy(&d, w: w, h: h)
            d.usage(0x30)                            // Tip Pressure
            d.logical(0, pressureMax); d.reportSize(16); d.reportCount(1); d.input(0x02)
            d.endCollection()
            d.endCollection()
        }
        return d.bytes
    }

    /// X and Y, absolute, 16 bits each, with their physical size; units pushed and popped so they apply to X and Y
    /// alone. Leaves the usage page on Digitizer.
    private static func xy(_ d: inout HIDBuilder, w: Int, h: Int) {
        d.push()
        d.usagePage(0x01)
        d.logical(0, logicalMax)
        d.reportSize(16); d.reportCount(1)
        d.unitExponent(-2); d.unit(0x11)             // SI linear, centimetres: 0.1 mm a unit
        d.usage(0x30); d.physical(0, w); d.input(0x02)
        d.usage(0x31); d.physical(0, h); d.input(0x02)
        d.pop()
    }

    // MARK: Reports

    /// Bytes of one input report (report ID 1 first). Fingers: up to `slots` contacts, in order; the rest of the
    /// slots zero. `contactCount` is the contacts in this frame, those lifting included (they come once with their
    /// tip off). A pen takes the first contact.
    static func report(_ kind: DescriptorKind, contacts: [Contact], scanTime: Int, button: Bool = false) -> [UInt8] {
        var r: [UInt8] = [reportID]
        switch kind {
        case .touchscreen, .touchpad:
            for slot in 0..<slots {
                guard slot < contacts.count else { r += [UInt8](repeating: 0, count: 6); continue }
                let c = contacts[slot]
                var flags: UInt8 = c.touching ? 0b11 : 0      // tip switch bit 0, in range bit 1
                if kind == .touchpad, c.touching { flags |= 0b100 } // confidence bit 2
                r.append(flags)
                r.append(UInt8(truncatingIfNeeded: c.id))
                r += le16(scaled(c.x, logicalMax))
                r += le16(scaled(c.y, logicalMax))
            }
            r += le16(scanTime & 0xFFFF)
            r.append(UInt8(min(contacts.count, slots)))
            if kind == .touchpad { r.append(button ? 1 : 0) }
        case .pen:
            let c = contacts.first
            // tip switch bit 0 (touching), in range bit 4 (near or touching); barrel, invert, eraser off
            var flags: UInt8 = 0
            if let c { flags = (c.touching ? 0b1 : 0) | 0b1_0000 }
            r.append(flags)
            r += le16(scaled(c?.x ?? 0, logicalMax))
            r += le16(scaled(c?.y ?? 0, logicalMax))
            r += le16(c.map { $0.touching ? scaled($0.pressure, pressureMax) : 0 } ?? 0)
        }
        return r
    }

    /// The answer to a Get Report for the feature report: Contact Count Maximum (and Pad Type 0 for the touchpad).
    static func featureReport(_ kind: DescriptorKind) -> [UInt8]? {
        switch kind {
        case .touchscreen: return [featureReportID, UInt8(slots)]
        case .touchpad: return [featureReportID, UInt8(slots), 0]
        case .pen: return nil
        }
    }

    static func scaled(_ fraction: Double, _ max: Int) -> Int {
        Int((min(1, Swift.max(0, fraction)) * Double(max)).rounded())
    }

    static func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }

    static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined(separator: " ") }
}

/// Short items of a HID report descriptor, each value in the fewest bytes that hold it as the HID spec reads it
/// (logical and physical extents are signed, so 255 takes two bytes).
struct HIDBuilder {
    private(set) var bytes: [UInt8] = []

    private mutating func item(_ tag: UInt8, _ type: UInt8, signed value: Int) {
        let data: [UInt8]
        if value >= -128 && value <= 127 { data = [UInt8(truncatingIfNeeded: value)] }
        else if value >= -32768 && value <= 32767 { data = [UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8)] }
        else { data = (0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) } }
        emit(tag, type, data)
    }
    private mutating func item(_ tag: UInt8, _ type: UInt8, unsigned value: Int) {
        let data: [UInt8]
        if value <= 0xFF { data = [UInt8(value)] }
        else if value <= 0xFFFF { data = [UInt8(value & 0xFF), UInt8(value >> 8)] }
        else { data = (0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) } }
        emit(tag, type, data)
    }
    private mutating func emit(_ tag: UInt8, _ type: UInt8, _ data: [UInt8]) {
        let sizeCode: UInt8 = data.count == 4 ? 3 : UInt8(data.count)
        bytes.append(tag << 4 | type << 2 | sizeCode)
        bytes += data
    }

    mutating func usagePage(_ v: Int) { item(0x0, 1, unsigned: v) }
    mutating func usage(_ v: Int) { item(0x0, 2, unsigned: v) }
    mutating func collection(_ v: Int) { item(0xA, 0, unsigned: v) }
    mutating func endCollection() { emit(0xC, 0, []) }
    mutating func input(_ flags: Int) { item(0x8, 0, unsigned: flags) }
    mutating func feature(_ flags: Int) { item(0xB, 0, unsigned: flags) }
    mutating func logical(_ lo: Int, _ hi: Int) { item(0x1, 1, signed: lo); item(0x2, 1, signed: hi) }
    mutating func physical(_ lo: Int, _ hi: Int) { item(0x3, 1, signed: lo); item(0x4, 1, signed: hi) }
    /// The unit exponent is a 4-bit two's complement nibble.
    mutating func unitExponent(_ e: Int) { item(0x5, 1, unsigned: e & 0xF) }
    mutating func unit(_ v: Int) { item(0x6, 1, unsigned: v) }
    mutating func reportSize(_ v: Int) { item(0x7, 1, unsigned: v) }
    mutating func reportID(_ v: UInt8) { item(0x8, 1, unsigned: Int(v)) }
    mutating func reportCount(_ v: Int) { item(0x9, 1, unsigned: v) }
    mutating func push() { emit(0xA, 1, []) }
    mutating func pop() { emit(0xB, 1, []) }
}

/// A HID report descriptor read back, written apart from HIDBuilder and Digitizer.report so that the self-test
/// compares two readings of the layout, not one with itself.
struct HIDLayout {
    struct Field: CustomStringConvertible {
        var reportID: UInt8
        var feature: Bool
        var page: Int
        var usage: Int
        /// Bit offset after the report ID byte.
        var bit: Int
        var size: Int
        var logicalMin: Int
        var logicalMax: Int
        /// Which collection (by its order of opening) holds it, and the usages of the collections around it, outside in.
        var collection: Int
        var path: [Int]
        var description: String {
            String(format: "id %d %@ page 0x%02x usage 0x%02x bit %d size %d coll %d", reportID, feature ? "feature" : "input", page, usage, bit, size, collection)
        }
    }

    var fields: [Field] = []
    /// Bits in each input report, by report ID (without the ID byte).
    var inputBits: [UInt8: Int] = [:]
    var featureBits: [UInt8: Int] = [:]
    var problems: [String] = []
    var collectionsOpened = 0

    init(_ d: [UInt8]) {
        struct Globals { var page = 0, lmin = 0, lmax = 0, size = 0, count = 0, id: UInt8 = 0 }
        var g = Globals(), stack: [Globals] = [], usages: [Int] = [], collStack: [(index: Int, usage: Int)] = []
        var i = 0
        while i < d.count {
            let prefix = d[i]
            if prefix == 0xFE { problems.append("long item at \(i)"); break }
            let n = [0, 1, 2, 4][Int(prefix & 3)]
            guard i + n < d.count || (n == 0 && i < d.count) else { problems.append("item at \(i) runs past the end"); break }
            var u = 0
            for k in 0..<n { u |= Int(d[i + 1 + k]) << (8 * k) }
            var s = u
            if n > 0 && n < 4, u & (1 << (8 * n - 1)) != 0 { s = u - (1 << (8 * n)) } else if n == 4 { s = Int(Int32(truncatingIfNeeded: u)) }
            let type = (prefix >> 2) & 3, tag = prefix >> 4
            switch (type, tag) {
            case (0, 0x8), (0, 0xB):                     // Input, Feature
                let feature = tag == 0xB
                let constant = u & 1 == 1
                if collStack.isEmpty { problems.append("main item outside any collection at \(i)") }
                for k in 0..<g.count {
                    var bits = feature ? featureBits[g.id, default: 0] : inputBits[g.id, default: 0]
                    if !constant {
                        let usage = usages.isEmpty ? -1 : usages[min(k, usages.count - 1)]
                        if usage < 0 { problems.append("a data field with no usage at \(i)") }
                        fields.append(Field(reportID: g.id, feature: feature, page: g.page, usage: usage, bit: bits, size: g.size,
                                            logicalMin: g.lmin, logicalMax: g.lmax, collection: collStack.last?.index ?? -1,
                                            path: collStack.map(\.usage)))
                    }
                    bits += g.size
                    if feature { featureBits[g.id] = bits } else { inputBits[g.id] = bits }
                }
                usages = []
            case (0, 0xA):                               // Collection
                collStack.append((collectionsOpened, usages.first ?? -1)); collectionsOpened += 1; usages = []
            case (0, 0xC):                               // End Collection
                if collStack.popLast() == nil { problems.append("End Collection with none open at \(i)") }
                usages = []
            case (1, 0x0): g.page = u
            case (1, 0x1): g.lmin = s
            case (1, 0x2): g.lmax = s
            case (1, 0x3), (1, 0x4), (1, 0x5), (1, 0x6): break
            case (1, 0x7): g.size = u
            case (1, 0x8): g.id = UInt8(truncatingIfNeeded: u)
            case (1, 0x9): g.count = u
            case (1, 0xA): stack.append(g)
            case (1, 0xB): if let top = stack.popLast() { g = top } else { problems.append("Pop with nothing pushed at \(i)") }
            case (2, 0x0): usages.append(u)
            default: problems.append(String(format: "unknown item 0x%02x at %d", prefix, i))
            }
            i += 1 + n
        }
        if !collStack.isEmpty { problems.append("\(collStack.count) collection(s) left open") }
        if !stack.isEmpty { problems.append("\(stack.count) push(es) never popped") }
        for (id, bits) in inputBits where bits % 8 != 0 { problems.append("input report \(id) is \(bits) bits, not whole bytes") }
        for (id, bits) in featureBits where bits % 8 != 0 { problems.append("feature report \(id) is \(bits) bits, not whole bytes") }
    }

    /// The value of a field in a report (whose first byte is the report ID).
    func value(_ f: Field, in report: [UInt8]) -> Int {
        var v = 0
        for k in 0..<f.size {
            let bit = f.bit + k
            let byte = 1 + bit / 8
            guard byte < report.count else { return -1 }
            if report[byte] >> (bit % 8) & 1 == 1 { v |= 1 << k }
        }
        if f.logicalMin < 0, f.size < 63, v & (1 << (f.size - 1)) != 0 { v -= 1 << f.size }
        return v
    }

    /// The input fields with this page and usage, in report order.
    func inputs(page: Int, usage: Int) -> [Field] { fields.filter { !$0.feature && $0.page == page && $0.usage == usage } }
}
