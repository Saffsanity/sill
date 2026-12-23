import Foundation
import StreamProtocol

/// The game controller the Mac makes of a device's (docs/game-controller-plan.md §7.1): who it says it is, its HID
/// report descriptor, and the input report for each state. Pure; checked against a small descriptor reader of the
/// check's own (Tests/checks/pad-reports), so every report fits its descriptor and reads back as the state it came
/// from. VirtualPads hands these to IOHIDUserDevice.
///
/// The identity is one, a plain HID game pad written from the HID Usage Tables (Generic Desktop, Game Pad), under
/// pid.codes' test vendor and product, never another company's IDs.
///
/// **Who reads it, seen on Noah's Mac on 2026-12-23** (macOS 27.3, the first evening a build carried the entitlement):
/// no reader has a map for it. macOS's Game Controller framework takes only the vendors and products of its own list
/// (com_apple_MobileAsset_GameController_DB1) and let it go at once, so apps that read controllers through that framework
/// do not see it; a game launcher listed it as an unknown joystick; and the game he tried took it by the *place* of each
/// button and axis, which is how an engine reads a joystick nobody has described to it. So the places are what counts,
/// and until 2026-12-23 they were in an order of Sill's own: LB stood in View's place and View in LB's, Menu in the right
/// stick's click's, that click in the left one's, the left trigger in the right stick's x, resting at that axis's far left.
/// They follow now the order such readers share for a game pad (`buttonOrder`, `axisOrder`).
///
/// Report 1, 17 bytes with its ID (the same length as before 2026-12-23):
///
/// | Byte  | Field                                                                                            |
/// |-------|--------------------------------------------------------------------------------------------------|
/// | 0     | report ID 1                                                                                      |
/// | 1–3   | buttons 1–22 (`buttonOrder`), then 2 bits of padding                                             |
/// | 4     | the D-pad as a hat switch, 0 up, clockwise to 7, 8 (outside its range) for none; 4 bits padding  |
/// | 5–16  | six axes (`axisOrder`), signed 16-bit little endian, −32767…32767, 0 at rest, y down: the left   |
/// |       | stick's x and y, the right stick's, the left trigger, the right (0…32767)                        |
package enum PadReports {
    /// The identity: pid.codes (vendor 0x1209), its test product 0x0001 (decision 4 replaces it).
    package static let vendorID = 0x1209
    package static let productID = 0x0001
    package static let product = "Sill Controller"
    package static let manufacturer = "Sill"
    package static let transport = "Virtual"
    package static let reportID: UInt8 = 1
    package static let reportLength = 17

    /// The report's own version, as the device's: raised when the places change, so a map a person made for the ones before
    /// (a launcher's controller set-up) is not taken for these. 1 (sent as none) until 2026-12-23.
    package static let version = 2

    /// The buttons in their places on the report (button 1 first), in the order a reader without a map for the controller
    /// takes them: the face buttons, View, Home, Menu, the sticks' clicks, the shoulders, the D-pad, Share, the paddles
    /// (upper right, upper left, lower right, lower left), the touchpad, Mute. Nil: a place kept and never pressed: the
    /// D-pad is the hat, and a reader that takes both would press it twice.
    package static let buttonOrder: [PadButtons?] = [
        .south, .east, .west, .north, .view, .home, .menu, .leftStick, .rightStick, .leftShoulder, .rightShoulder,
        nil, nil, nil, nil, .share, .paddle1, .paddle3, .paddle2, .paddle4, .touchpad, .mute,
    ]

    /// The axes in their places, with the Generic Desktop usage each has: rising, since readers order them by usage, so
    /// that the third and fourth are the right stick and the last two the triggers for every one of them.
    package enum Axis: Equatable { case leftX, leftY, rightX, rightY, leftTrigger, rightTrigger }
    package static let axisOrder: [(axis: Axis, usage: UInt8)] = [
        (.leftX, 0x30), (.leftY, 0x31), (.rightX, 0x32), (.rightY, 0x33), (.leftTrigger, 0x34), (.rightTrigger, 0x35),
    ]

    /// The report descriptor (HID 1.11's short items).
    package static let descriptor: [UInt8] = [
        0x05, 0x01,                    // Usage Page (Generic Desktop)
        0x09, 0x05,                    // Usage (Game Pad)
        0xA1, 0x01,                    // Collection (Application)
        0x85, reportID,                //   Report ID (1)
        // Buttons 1–22, then 2 bits of padding
        0x05, 0x09,                    //   Usage Page (Button)
        0x19, 0x01,                    //   Usage Minimum (1)
        0x29, 0x16,                    //   Usage Maximum (22)
        0x15, 0x00,                    //   Logical Minimum (0)
        0x25, 0x01,                    //   Logical Maximum (1)
        0x75, 0x01,                    //   Report Size (1)
        0x95, 0x16,                    //   Report Count (22)
        0x81, 0x02,                    //   Input (Data, Variable, Absolute)
        0x75, 0x02,                    //   Report Size (2)
        0x95, 0x01,                    //   Report Count (1)
        0x81, 0x03,                    //   Input (Constant)
        // The hat, then 4 bits of padding
        0x05, 0x01,                    //   Usage Page (Generic Desktop)
        0x09, 0x39,                    //   Usage (Hat Switch)
        0x15, 0x00,                    //   Logical Minimum (0)
        0x25, 0x07,                    //   Logical Maximum (7)
        0x35, 0x00,                    //   Physical Minimum (0)
        0x46, 0x3B, 0x01,              //   Physical Maximum (315)
        0x65, 0x14,                    //   Unit (Degrees)
        0x75, 0x04,                    //   Report Size (4)
        0x95, 0x01,                    //   Report Count (1)
        0x81, 0x42,                    //   Input (Data, Variable, Absolute, Null State)
        // The hat's unit and its 0–315 degrees end with it: left standing, as until 2026-12-23, they were the sticks' too.
        0x65, 0x00,                    //   Unit (None)
        0x45, 0x00,                    //   Physical Maximum (0: as the logical)
        0x75, 0x04,                    //   Report Size (4)
        0x95, 0x01,                    //   Report Count (1)
        0x81, 0x03,                    //   Input (Constant)
        // The sticks and the triggers
        0x09, 0x30,                    //   Usage (X): the left stick
        0x09, 0x31,                    //   Usage (Y)
        0x09, 0x32,                    //   Usage (Z): the right stick
        0x09, 0x33,                    //   Usage (Rx)
        0x09, 0x34,                    //   Usage (Ry): the left trigger
        0x09, 0x35,                    //   Usage (Rz): the right trigger
        0x16, 0x01, 0x80,              //   Logical Minimum (−32767)
        0x26, 0xFF, 0x7F,              //   Logical Maximum (32767)
        0x75, 0x10,                    //   Report Size (16)
        0x95, 0x06,                    //   Report Count (6)
        0x81, 0x02,                    //   Input (Data, Variable, Absolute)
        0xC0,                          // End Collection
    ]

    /// The hat's value for the D-pad: 0 up, clockwise to 7 up-left, 8 for none. Two opposite directions cancel.
    package static func hat(_ held: PadButtons) -> UInt8 {
        let up = held.contains(.up) && !held.contains(.down), down = held.contains(.down) && !held.contains(.up)
        let left = held.contains(.left) && !held.contains(.right), right = held.contains(.right) && !held.contains(.left)
        switch (up, right, down, left) {
        case (true, false, false, false): return 0
        case (true, true, false, false): return 1
        case (false, true, false, false): return 2
        case (false, true, true, false): return 3
        case (false, false, true, false): return 4
        case (false, false, true, true): return 5
        case (false, false, false, true): return 6
        case (true, false, false, true): return 7
        default: return 8
        }
    }

    /// The input report for `state`: what the game's controller reads. `tapped` is not in it (the policy turned
    /// taps into reports of their own).
    package static func report(for state: PadState) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: reportLength)
        r[0] = reportID
        var bits: UInt32 = 0
        for (i, b) in buttonOrder.enumerated() { if let b, state.held.contains(b) { bits |= 1 << UInt32(i) } }
        r[1] = UInt8(bits & 0xFF); r[2] = UInt8((bits >> 8) & 0xFF); r[3] = UInt8((bits >> 16) & 0x3F)
        r[4] = hat(state.held)
        func put16(_ v: UInt16, at i: Int) { r[i] = UInt8(v & 0xFF); r[i + 1] = UInt8(v >> 8) }
        // HID's y grows downwards; the wire's upwards.
        func signed(_ v: Int16) -> UInt16 { UInt16(bitPattern: max(-32767, v)) }
        func flipped(_ v: Int16) -> UInt16 { UInt16(bitPattern: -max(-32767, v)) }
        put16(signed(state.lx), at: 5)
        put16(flipped(state.ly), at: 7)
        put16(signed(state.rx), at: 9)
        put16(flipped(state.ry), at: 11)
        // A trigger at rest is 0, the middle of its axis, as a stick's: read as a stick by a reader without a map, it is let
        // go, never held to one side.
        put16(state.lt >> 1, at: 13)
        put16(state.rt >> 1, at: 15)
        return r
    }

    /// TEST ONLY: a report as one line of hex (SILL_TEST_PADS=log).
    package static func hex(_ report: [UInt8]) -> String { report.map { String(format: "%02x", $0) }.joined() }
}
