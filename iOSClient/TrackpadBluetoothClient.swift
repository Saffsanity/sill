import CoreBluetooth
import Foundation
import StreamProtocol

/// A foreground Bluetooth input trial bound to Sill's current local session. Core Bluetooth calls back on main,
/// where Trackpad Only already receives its input, so switching routes never races with another producer.
final class TrackpadBluetoothClient: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    enum State: Equatable {
        case off, connecting, active, failed(String)

        /// Bluetooth carries the input. While it connects the normal connection still does.
        var ownsPointer: Bool { self == .active }
        /// A trial goes on: connecting, or carrying the input.
        var underWay: Bool { self == .connecting || self == .active }
    }

    private let sendControl: (TrackpadBluetooth.Control) -> Void
    private let changed: (State) -> Void
    private var state: State = .off
    private var central: CBCentralManager?
    private var attempt: UUID?
    private var requested = false
    private var key: Data?
    private var peripheral: CBPeripheral?
    private var characteristic: CBCharacteristic?
    private var frames = TrackpadBluetooth.Queue()
    private var timer: DispatchSourceTimer?
    private var deadline: TimeInterval = 0
    private var lastWrite: TimeInterval = 0
    private var waitingSince: TimeInterval?
    private var motionBlockedSince: TimeInterval?

    init(sendControl: @escaping (TrackpadBluetooth.Control) -> Void, changed: @escaping (State) -> Void) {
        self.sendControl = sendControl
        self.changed = changed
        super.init()
    }

    func start() {
        guard attempt == nil else { return }
        attempt = UUID()
        deadline = now + 15
        update(.connecting)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + .milliseconds(100), repeating: .milliseconds(100))
        timer.setEventHandler { [weak self] in self?.tick() }
        self.timer = timer
        timer.resume()
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    func stop(informHost: Bool = true) { finish(.off, informHost: informHost) }

    func receive(_ control: TrackpadBluetooth.Control) {
        guard let attempt, control.id == attempt else { return }
        switch control.action {
        case .offer:
            guard state == .connecting, requested, key == nil,
                  let supplied = control.key, supplied.count == 32, let central, central.state == .poweredOn else { return }
            key = supplied
            central.scanForPeripherals(withServices: [CBUUID(nsuuid: attempt)])
        case .stop:
            finish(.failed(control.message ?? "Bluetooth stopped. Using the normal connection."), informHost: false)
        case .request:
            break
        }
    }

    /// Only while active: until the first authenticated write comes back, the input goes over the normal connection, and
    /// the Mac lets go of whatever that left held as it takes the first write.
    func send(_ event: InputEvent) {
        guard state == .active else { return }
        guard frames.push(event) else { fail("Bluetooth input backed up. Using the normal connection."); return }
        pump()
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func tick() {
        if state == .connecting, now >= deadline {
            fail("Bluetooth connection timed out. Using the normal connection.")
        } else if let waitingSince, now - waitingSince >= 1 {
            fail("Bluetooth stopped responding. Using the normal connection.")
        } else if let motionBlockedSince, now - motionBlockedSince >= 1,
                  peripheral?.canSendWriteWithoutResponse == false {
            fail("Bluetooth movement stalled. Using the normal connection.")
        } else if state == .active {
            pump()
        }
    }

    private func pump() {
        guard let peripheral, waitingSince == nil else { return }
        while waitingSince == nil, frames.hasPending,
              frames.nextIsReliable || peripheral.canSendWriteWithoutResponse {
            let reliable = frames.nextIsReliable
            guard let frame = frames.pop() else { break }
            write(frame, reliable: reliable)
        }
        if self.peripheral != nil, frames.hasPending, !frames.nextIsReliable,
           !peripheral.canSendWriteWithoutResponse {
            // Confirmed heartbeats can still succeed while the controller's motion queue is blocked.
            if motionBlockedSince == nil { motionBlockedSince = now }
        } else {
            motionBlockedSince = nil
        }
        if self.peripheral != nil, waitingSince == nil, now - lastWrite >= 0.25 {
            // Even when a motion write is stalled, a confirmed heartbeat tells the Mac whether input is still live.
            write(frames.heartbeat(), reliable: true)
        }
    }

    private func write(_ frame: TrackpadBluetooth.Frame, reliable: Bool) {
        guard let key, let peripheral, let characteristic else { return }
        let type: CBCharacteristicWriteType = reliable ? .withResponse : .withoutResponse
        guard let bytes = TrackpadBluetooth.seal(frame, key: key), bytes.count <= peripheral.maximumWriteValueLength(for: type) else {
            fail("The Bluetooth link cannot fit the input packet. Using the normal connection.")
            return
        }
        lastWrite = now
        if reliable { waitingSince = lastWrite }
        peripheral.writeValue(bytes, for: characteristic, type: type)
    }

    private func update(_ next: State) {
        guard next != state else { return }
        state = next
        changed(next)
    }

    private func fail(_ message: String) { finish(.failed(message), informHost: true) }

    private func finish(_ next: State, informHost: Bool) {
        let id = attempt
        let sentRequest = requested
        attempt = nil
        requested = false
        timer?.cancel()
        timer = nil
        central?.stopScan()
        if let peripheral {
            peripheral.delegate = nil
            central?.cancelPeripheralConnection(peripheral)
        }
        central?.delegate = nil
        central = nil
        peripheral = nil
        characteristic = nil
        key = nil
        waitingSince = nil
        motionBlockedSince = nil
        frames = TrackpadBluetooth.Queue()
        if informHost, sentRequest, let id { sendControl(.init(action: .stop, id: id)) }
        update(next)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard self.central === central, let attempt else { return }
        switch central.state {
        case .poweredOn:
            guard !requested else { return }
            requested = true
            deadline = now + 10
            sendControl(.init(action: .request, id: attempt))
        case .unauthorized:
            fail("Allow Bluetooth access for Sill in Settings to use this trial.")
        case .unsupported:
            fail("Bluetooth LE is unavailable on this device.")
        case .poweredOff:
            fail("Turn Bluetooth on to use this trial.")
        case .unknown, .resetting:
            break
        @unknown default:
            fail("Bluetooth is unavailable. Using the normal connection.")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover found: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard self.central === central, attempt != nil, key != nil, peripheral == nil else { return }
        central.stopScan()
        peripheral = found
        found.delegate = self
        central.connect(found)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard self.central === central, self.peripheral === peripheral, let attempt else { return }
        peripheral.discoverServices([CBUUID(nsuuid: attempt)])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard self.central === central, self.peripheral === peripheral else { return }
        fail("Bluetooth could not connect. Using the normal connection.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard self.central === central, self.peripheral === peripheral else { return }
        fail("Bluetooth disconnected. Using the normal connection.")
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard self.peripheral === peripheral, let attempt else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == CBUUID(nsuuid: attempt) }) else {
            fail("The Mac's Bluetooth service was unavailable. Using the normal connection.")
            return
        }
        peripheral.discoverCharacteristics([CBUUID(nsuuid: TrackpadBluetooth.characteristicID)], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard self.peripheral === peripheral, let attempt,
              service.uuid == CBUUID(nsuuid: attempt), characteristic == nil else { return }
        guard error == nil, let characteristic = service.characteristics?.first(where: {
            $0.uuid == CBUUID(nsuuid: TrackpadBluetooth.characteristicID) &&
            $0.properties.contains(.write) && $0.properties.contains(.writeWithoutResponse)
        }), peripheral.maximumWriteValueLength(for: .withoutResponse) >= TrackpadBluetooth.motionBytes else {
            fail("The Mac's Bluetooth input channel was unavailable. Using the normal connection.")
            return
        }
        self.characteristic = characteristic
        write(frames.heartbeat(), reliable: true)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard self.peripheral === peripheral, self.characteristic === characteristic, waitingSince != nil else { return }
        waitingSince = nil
        guard error == nil else { fail("The Mac could not accept Bluetooth input. Using the normal connection."); return }
        if state == .connecting { update(.active) }
        pump()
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        guard self.peripheral === peripheral, state == .active else { return }
        pump()
    }
}
