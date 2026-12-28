import Foundation

typealias Bluetooth = TrackpadBluetooth

var checked = 0
var failed = 0

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    checked += 1
    if !condition() {
        failed += 1
        print("FAIL: \(message)")
    }
}

let down = InputEvent.pointer(.leftDown, x: 0.5, y: 0.5)
let up = InputEvent.pointer(.leftUp, x: 0.5, y: 0.5)
let rightDown = InputEvent.pointer(.rightDown, x: 0.5, y: 0.5)
let rightUp = InputEvent.pointer(.rightUp, x: 0.5, y: 0.5)
let began = InputEvent.scrollGesture(.began, x: 0.5, y: 0.5)
let ended = InputEvent.scrollGesture(.ended, x: 0.5, y: 0.5)

let key = Data(repeating: 0xA7, count: 32)
let anotherKey = Data(repeating: 0xBB, count: 32)
for event in [nil, down, up, rightDown, rightUp, began, ended, .scroll(x: 0.5, y: 0.5, dx: 0, dy: 0.25)] {
    let frame = Bluetooth.Frame(sequence: 23, x: 0.125, y: -0.25, event: event)
    if let packet = Bluetooth.seal(frame, key: key), let received = Bluetooth.open(packet, key: key) {
        check(received.sequence == 23 && received.x == 0.125 && received.y == -0.25 && received.event == event,
              "round trip preserves the sequence, cumulative movement, and event")
        check(Bluetooth.open(packet, key: anotherKey) == nil, "another paired session's key cannot read this packet")
        var damaged = packet
        damaged[damaged.index(before: damaged.endIndex)] ^= 1
        check(Bluetooth.open(damaged, key: key) == nil, "one changed byte fails authentication")
        check(Bluetooth.open(Data(packet.dropLast()), key: key) == nil, "a truncated packet is rejected")
    } else {
        check(false, "valid input can be sealed and opened")
    }
}

check(Bluetooth.open(Data(), key: key) == nil, "an empty packet is rejected")
check(Bluetooth.seal(.init(sequence: 1, x: 0, y: 0, event: nil), key: Data(key.dropLast())) == nil,
      "the session key must be 32 bytes")
let invalid: [Bluetooth.Frame] = [
    .init(sequence: 0, x: 0, y: 0, event: nil),
    .init(sequence: 1, x: .infinity, y: 0, event: nil),
    .init(sequence: 1, x: 0, y: .nan, event: nil),
    .init(sequence: 1, x: 0, y: 0, event: .pointer(.move, x: 0.5, y: 0.5)),
    .init(sequence: 1, x: 0, y: 0, event: .pointer(.leftDown, x: .nan, y: 0.5)),
    .init(sequence: 1, x: 0, y: 0, event: .text("outside the Bluetooth trial")),
    .init(sequence: 1, x: 0, y: 0, event: .nudge(dx: 0.25, dy: 0)),
    .init(sequence: 1, x: 0, y: 0, event: .scroll(x: 0.5, y: 0.5, dx: .infinity, dy: 0)),
]
for frame in invalid {
    check(Bluetooth.seal(frame, key: key) == nil, "invalid frames cannot be sealed")
    var receiver = Bluetooth.Receiver()
    check(receiver.take(frame) == nil, "invalid frames cannot advance the receiver")
    check(receiver.take(.init(sequence: 1, x: 0, y: 0, event: nil)) == [],
          "rejection leaves the sequence and position unchanged")
}

var queue = Bluetooth.Queue()
var receiver = Bluetooth.Receiver()
check(!queue.hasPending && queue.pop() == nil, "an empty queue produces no input")
check(queue.push(.nudge(dx: 0.125, dy: 0)) && queue.push(.nudge(dx: 0.125, dy: -0.125)),
      "adjacent moves are accepted")
check(queue.push(down) && queue.push(.nudge(dx: 0.25, dy: 0)) && queue.push(up),
      "a drag can be queued while Bluetooth is busy")
if let firstMove = queue.pop(), let press = queue.pop(), let drag = queue.pop(), let release = queue.pop() {
    check(firstMove.event == nil && firstMove.x == 0.25 && firstMove.y == -0.125,
          "adjacent moves coalesce into one cumulative frame")
    check(receiver.take(press) == [.nudge(dx: 0.25, dy: -0.125), down],
          "a button edge recovers lost movement before pressing the button")
    check(receiver.take(firstMove) == nil && receiver.take(press) == nil,
          "late movement and duplicate presses cannot act")
    check(receiver.take(drag) == [.nudge(dx: 0.25, dy: 0)], "movement between edges stays inside the drag")
    check(receiver.take(release) == [up], "release follows the drag exactly once")
    check(receiver.take(queue.heartbeat()) == [], "an idle heartbeat never repeats received movement")
} else {
    check(false, "all four drag frames leave the queue")
}
check(!queue.hasPending && queue.pop() == nil, "no movement or edge was duplicated in the queue")

check(queue.push(.nudge(dx: -0.125, dy: 0.25)), "movement after a drag is accepted")
check(receiver.take(queue.heartbeat()) == [], "a heartbeat cannot send movement that is still queued")
check(queue.pop() != nil, "model losing the final movement frame in Bluetooth")
check(receiver.take(queue.heartbeat()) == [.nudge(dx: -0.125, dy: 0.25)],
      "the next heartbeat recovers the lost final movement")

let scroll = InputEvent.scroll(x: 0.5, y: 0.5, dx: 0, dy: 0.125)
check(queue.push(began) && queue.push(scroll) && queue.push(scroll) && queue.push(ended) && queue.push(scroll),
      "scroll motion and boundaries are accepted")
check(queue.pop()?.event == began, "scroll begins before the first delta")
check(queue.pop()?.event == .scroll(x: 0.5, y: 0.5, dx: 0, dy: 0.25),
      "adjacent scroll deltas coalesce")
check(queue.pop()?.event == ended, "scroll ends after the preceding coalesced deltas")
check(queue.pop()?.event == scroll && !queue.hasPending, "scroll motion cannot coalesce across a boundary")
check(!queue.push(.text("unsupported")) && !queue.push(.nudge(dx: .nan, dy: 0)) && !queue.hasPending,
      "invalid inputs never enter the queue")

var stalled = Bluetooth.Queue()
var refused = false
for index in 0..<4_096 {
    if !stalled.push(index.isMultiple(of: 2) ? rightDown : rightUp) {
        refused = true
        break
    }
}
check(refused, "a stalled Bluetooth transport has a bounded button-edge queue")

// The Mac's side of one trial (Gate): whose writes it takes, all of a batch or none of it, and until when.
let phone = UUID(), stranger = UUID()
func sealed(_ sequence: UInt64, x: Double = 0, event: InputEvent? = nil) -> Data? {
    Bluetooth.seal(.init(sequence: sequence, x: x, y: 0, event: event), key: key)
}
var posted: [InputEvent] = [], firsts: [Bool] = [], takes = true
func give(_ gate: inout Bluetooth.Gate, _ writes: [Data?], from: UUID = phone, at now: TimeInterval) -> Bool {
    gate.take(writes, from: from, key: key, at: now) { events, first in
        guard takes else { return false }
        posted += events; firsts.append(first)
        return true
    }
}
var gate = Bluetooth.Gate(deadline: 12)
check(!give(&gate, [sealed(1, event: down)], at: 1) && !give(&gate, [sealed(1, x: 0.1)], at: 1) && !give(&gate, [sealed(2)], at: 1)
      && gate.central == nil && posted.isEmpty, "the first frame only proves the key: number one, no movement, no event")
check(!give(&gate, [Bluetooth.seal(.init(sequence: 1, x: 0, y: 0, event: nil), key: anotherKey)], at: 1) && !give(&gate, [nil], at: 1),
      "another key's, and one that is no write of this trial")
takes = false
check(!give(&gate, [sealed(1)], at: 1) && gate.central == nil, "a trial the Mac may not start does not start")
takes = true
check(give(&gate, [sealed(1)], at: 2) && gate.central == phone && firsts == [true] && posted.isEmpty, "the first frame taken: this phone's trial")
check(gate.deadline == 2 + Bluetooth.Gate.quiet && !gate.expired(at: 3.4) && gate.expired(at: 3.5), "and the wait for a phone becomes the wait for its next word")
check(!give(&gate, [sealed(2, x: 0.5)], from: stranger, at: 2.1) && posted.isEmpty, "no other phone writes, with the key or not")
check(!give(&gate, [sealed(2, x: 0.25, event: down), nil], at: 2.2) && posted.isEmpty, "one bad write refuses the batch, the good one before it too")
takes = false
check(!give(&gate, [sealed(2, x: 0.25, event: down)], at: 2.3), "what the Mac's own rules refuse is refused")
takes = true
check(give(&gate, [sealed(2, x: 0.25, event: down), sealed(3, x: 0.5)], at: 2.4) && posted == [.nudge(dx: 0.25, dy: 0), down, .nudge(dx: 0.25, dy: 0)]
      && firsts == [true, false], "the same frames after a refusal: nothing was applied or lost by it")
let until = gate.deadline
check(give(&gate, [sealed(2, x: 0.25, event: down)], at: 3) && posted.count == 3 && gate.deadline == until, "one repeated: no error, no second press, no longer wait")
check(!give(&gate, [sealed(4)], at: until), "too late")

print("trackpad-bluetooth: \(checked) checks, \(failed) failed")
exit(failed == 0 ? 0 : 1)
