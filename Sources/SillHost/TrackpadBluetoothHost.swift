import CoreBluetooth
import CryptoKit
import Foundation
import StreamProtocol

/// One short-lived peripheral service. Its UUID and key are offered only over the authorized Sill session.
@MainActor
final class TrackpadBluetoothHost: NSObject, @preconcurrency CBPeripheralManagerDelegate {
    let id: UUID
    private let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    private let offered: (Data) -> Void
    private let accept: ([InputEvent], Bool) -> Bool
    private let failed: (String) -> Void
    private var manager: CBPeripheralManager?
    private var receiver = TrackpadBluetooth.Receiver()
    private var central: UUID?
    private var deadline: TimeInterval = 0
    private var timer: Timer?

    var active: Bool { central != nil }

    init(id: UUID, offered: @escaping (Data) -> Void,
         accept: @escaping ([InputEvent], Bool) -> Bool, failed: @escaping (String) -> Void) {
        self.id = id
        self.offered = offered
        self.accept = accept
        self.failed = failed
    }

    func start() {
        deadline = ProcessInfo.processInfo.systemUptime + 12
        manager = CBPeripheralManager(delegate: self, queue: .main)
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkDeadline() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if manager?.state == .poweredOn {
            manager?.stopAdvertising()
            manager?.removeAllServices()
        }
        manager?.delegate = nil
        manager = nil
        central = nil
    }

    private func checkDeadline() {
        if ProcessInfo.processInfo.systemUptime >= deadline {
            failed(active ? "Bluetooth input timed out." : "The Bluetooth device did not connect.")
        }
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard manager === peripheral else { return }
        switch peripheral.state {
        case .poweredOn:
            let input = CBMutableCharacteristic(type: CBUUID(nsuuid: TrackpadBluetooth.characteristicID),
                                               properties: [.write, .writeWithoutResponse], value: nil,
                                               permissions: [.writeable])
            let service = CBMutableService(type: CBUUID(nsuuid: id), primary: true)
            service.characteristics = [input]
            peripheral.add(service)
        case .unknown: break
        case .unauthorized: failed("Allow Bluetooth for Sill on the Mac.")
        case .unsupported: failed("This Mac does not support Bluetooth LE.")
        case .poweredOff: failed("Turn on Bluetooth on the Mac.")
        default: failed("Bluetooth was interrupted on the Mac.")
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        guard manager === peripheral, service.uuid == CBUUID(nsuuid: id) else { return }
        guard error == nil else { failed("Sill could not publish the Bluetooth service."); return }
        peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [service.uuid]])
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        guard manager === peripheral else { return }
        guard error == nil else { failed("Sill could not start Bluetooth discovery."); return }
        offered(key)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        guard manager === peripheral, let first = requests.first else { return }
        // Core Bluetooth expects one response for the batch. The phone waits for that response before
        // sending any event after a click or scroll edge.
        let wasActive = active
        peripheral.respond(to: first, withResult: receive(requests, from: first.central.identifier))
        if !wasActive, active {
            // The Duo trial delivered motion in bursts with around thirty gaps over 25 ms each second.
            // Ask once for more frequent exchanges, after the paired device has authenticated.
            peripheral.setDesiredConnectionLatency(.low, for: first.central)
            print("Bluetooth trackpad: requested low connection latency.")
        }
    }

    private func receive(_ requests: [CBATTRequest], from sender: UUID) -> CBATTError.Code {
        guard ProcessInfo.processInfo.systemUptime < deadline,
              central == nil || central == sender else { return .insufficientAuthorization }
        let first = central == nil
        let characteristic = CBUUID(nsuuid: TrackpadBluetooth.characteristicID)
        var next = receiver
        var advanced = false
        var events: [InputEvent] = []
        // Validate the entire batch before posting an event. A rejected request must not leave the
        // earlier writes in that batch partly applied.
        for request in requests {
            guard request.offset == 0, request.characteristic.uuid == characteristic,
                  request.central.identifier == sender,
                  let data = request.value, let frame = TrackpadBluetooth.open(data, key: key) else {
                return .insufficientAuthorization
            }
            if first, !advanced, frame.sequence != 1 || frame.x != 0 || frame.y != 0 || frame.event != nil {
                return .insufficientAuthorization
            }
            // A best-effort move may arrive after an edge has already caught up to its cumulative position.
            if let received = next.take(frame) {
                advanced = true
                events.append(contentsOf: received)
            }
        }
        guard advanced else { return .success }
        guard accept(events, first) else { return .insufficientAuthorization }
        receiver = next
        if first {
            central = sender
            manager?.stopAdvertising()
        }
        deadline = ProcessInfo.processInfo.systemUptime + 1.5
        return .success
    }
}
