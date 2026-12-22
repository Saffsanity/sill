import Foundation
import Network

// TEST ONLY: what live.py needs of the app's own code. Built by live.py with the five files of Sources/StreamProtocol it names.
//   open KEY R E             the place `e` says beside the tag `r` for a device paired with that recognition key, or "none"
//   dial ADDRESS PORT        a connection to ADDRESS (4 or 16 bytes in hex) made as StreamClient.ethernetDial makes one: the
//                            address's bytes with this Mac's loopback interface, prints what came of it (127.0.0.1, fe80::1)

setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())

func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
func bytes(_ hex: String) -> [UInt8] {
    stride(from: 0, to: hex.count, by: 2).compactMap { i in
        let a = hex.index(hex.startIndex, offsetBy: i)
        return UInt8(hex[a..<hex.index(a, offsetBy: 2)], radix: 16)
    }
}

switch args.first {
case "open" where args.count == 4:
    guard let key = Base64URL.decode(args[1]), let place = EthernetTXT.open(args[3], recognitionKey: key, tag: args[2]) else { print("none"); exit(0) }
    print("\(hex(place.address)) \(place.port) \(place.link.map(hex) ?? "-") \(place.usable() ? "usable" : "not usable") \(place.usable(loopback: true) ? "loopback" : "-")")
case "dial" where args.count == 3:
    let raw = Data(bytes(args[1])), port = NWEndpoint.Port(rawValue: UInt16(args[2])!)!
    let monitor = NWPathMonitor(requiredInterfaceType: .loopback), queue = DispatchQueue(label: "dial")
    var connection: NWConnection?
    monitor.pathUpdateHandler = { path in
        guard connection == nil, let lo = path.availableInterfaces.first(where: { $0.type == .loopback }) else { return }
        let host: NWEndpoint.Host? = raw.count == 4 ? IPv4Address(raw, lo).map { .ipv4($0) } : IPv6Address(raw, lo).map { .ipv6($0) }
        guard let host else { print("no such address"); exit(1) }
        let began = ProcessInfo.processInfo.systemUptime
        let c = NWConnection(to: .hostPort(host: host, port: port), using: .tcp)
        connection = c
        c.stateUpdateHandler = { state in
            let ms = Int((ProcessInfo.processInfo.systemUptime - began) * 1000)
            switch state {
            case .ready:
                print("ready to \(c.endpoint) after \(ms) ms, over \(c.currentPath?.availableInterfaces.map(\.name).joined(separator: ",") ?? "-")")
                c.cancel(); exit(0)
            case .waiting(let e): print("waiting: \(e)"); exit(2)
            case .failed(let e): print("failed: \(e)"); exit(2)
            default: break
            }
        }
        c.start(queue: queue)
    }
    monitor.start(queue: queue)
    queue.asyncAfter(deadline: .now() + 3) { print("nothing in 3 s"); exit(3) }
    dispatchMain()
default:
    print("usage: open KEY R E | dial HEX PORT"); exit(64)
}
