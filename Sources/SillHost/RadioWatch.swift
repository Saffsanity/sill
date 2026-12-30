import CoreWLAN
import Darwin
import Foundation
import SystemConfiguration

/// Keeps `RadioAir` true: the channel read again when macOS says the Wi-Fi changed, AWDL's end when macOS says awdl0 has another
/// address. Its beginning macOS says to nobody but its own, so `look` reads what awdl0 has sent, every two seconds at most and
/// only while a device is connected over this Mac's Wi-Fi (StreamServer calls it with that device's report). Read-only: no
/// permission asked, no network's name read, no setting touched, nothing turned on.
///
/// With no device it wakes for the changes alone: AWDL went on and off 38 times in a day of Noah's Mac.
final class RadioWatch: @unchecked Sendable {
    private let queue = DispatchQueue(label: "sill.radio", qos: .utility)
    private var store: SCDynamicStore?
    private var channelReadDue = false
    // Guarded by `lock`.
    private let lock = NSLock()
    private var peers = PeerWiFi(sent: nil)
    private var channel: RadioAir.Channel?
    private var lookedAt = -Double.infinity
    /// AWDL went off, or the channel changed. Called on this object's own queue; set before `start`.
    var onChange: (() -> Void)?

    static let every = 2.0, coalesce = 0.5
    private static let awdl = "State:/Network/Interface/awdl0/IPv6"

    func start() {
        queue.async { [self] in
            guard store == nil else { return }
            lock.lock(); peers = PeerWiFi(sent: Self.sent()); lock.unlock()
            readChannel()
            var context = SCDynamicStoreContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                                retain: nil, release: nil, copyDescription: nil)
            guard let s = SCDynamicStoreCreate(nil, "Sill Radio" as CFString, { _, keys, info in
                guard let info else { return }
                Unmanaged<RadioWatch>.fromOpaque(info).takeUnretainedValue().changed(keys as? [String] ?? [])
            }, &context) else { return }
            SCDynamicStoreSetNotificationKeys(s, [Self.awdl] as CFArray, ["State:/Network/Interface/en[0-9]+/AirPort"] as CFArray)
            SCDynamicStoreSetDispatchQueue(s, queue)
            store = s
        }
    }

    /// On `queue`.
    private func changed(_ keys: [String]) {
        if keys.contains(Self.awdl) {
            lock.lock(); peers.off(now: Self.now); lock.unlock()
            queue.asyncAfter(deadline: .now() + PeerWiFi.settles + 0.1) { [self] in
                let sent = Self.sent()
                lock.lock(); peers.look(sent: sent, now: Self.now); lock.unlock()
            }
            onChange?()
        }
        if keys.contains(where: { $0.hasSuffix("/AirPort") }), !channelReadDue {
            channelReadDue = true
            queue.asyncAfter(deadline: .now() + Self.coalesce) { [self] in channelReadDue = false; readChannel() }
        }
    }

    /// On `queue`.
    private func readChannel() {
        let new = Self.channel()
        lock.lock(); let same = new == channel; channel = new; lock.unlock()
        if !same { onChange?() }
    }

    /// What is known now, awdl0's count read again if it is two seconds old. Any thread, in microseconds.
    func look() -> RadioAir {
        let now = Self.now
        lock.lock(); defer { lock.unlock() }
        if now - lookedAt >= Self.every - 0.1 {
            lookedAt = now
            peers.look(sent: Self.sent(), now: now)
        }
        return RadioAir(channel: channel, peersOn: peers.on)
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    /// The channel of this Mac's Wi-Fi: CoreWLAN gives it without Location Services (the network's name and the country need them).
    static func channel() -> RadioAir.Channel? {
        guard let c = CWWiFiClient.shared().interface()?.wlanChannel() else { return nil }
        let band: RadioAir.Channel.Band
        switch c.channelBand {
        case .band2GHz: band = .two
        case .band5GHz: band = .five
        case .band6GHz: band = .six
        default: return nil
        }
        return RadioAir.Channel(number: c.channelNumber, band: band, width: [1: 20, 2: 40, 3: 80, 4: 160][c.channelWidth.rawValue])
    }

    /// The packets awdl0 has sent since the Mac started, asked of that interface alone; nil without one.
    static func sent() -> Int? {
        let index = if_nametoindex("awdl0")
        guard index != 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(index)]
        var size = 0
        guard sysctl(&mib, 6, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        size += 512         // an address may come meanwhile
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 6, &bytes, &size, nil, 0) == 0, size >= MemoryLayout<if_msghdr2>.size else { return nil }
        // The interface's own message comes first, its addresses' after it.
        let first = bytes.withUnsafeBytes { $0.loadUnaligned(as: if_msghdr2.self) }
        guard first.ifm_type == UInt8(RTM_IFINFO2), first.ifm_index == UInt16(index) else { return nil }
        return Int(clamping: first.ifm_data.ifi_opackets)
    }
}
