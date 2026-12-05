import Foundation
import Network

/// Parallel TCP lane striping (`sill-lane/1`) for remote sessions over single-stream window-limited
/// userspace VPN tunnels (e.g. gVisor/tsnet proxies on iOS, where one TCP connection is capped near
/// ~1 Mbps while N parallel streams scale linearly).
///
/// Architecture:
/// - The primary `sill/1` connection carries control messages, catalog, input, ping/pong, and audio,
///   staying uncongested and responsive.
/// - Up to `defaultLaneCount` auxiliary `sill-lane/1` TLS 1.3 connections dial with concurrency capped
///   at `maxDialConcurrency` (staying strictly within `DoorPolicy.placesPerSource == 2`).
/// - Serialized video messages (`parameterSets` and `frame`) are sliced into `chunkBytes` (12 KB)
///   sequenced chunks and dispatched to whichever ready lane has the fewest application-unacked bytes
///   in flight (`appInflightBytes`).
/// - As soon as a chunk arrives in userspace on the device, the device echoes a 4-byte ACK (`payloadLen`)
///   on that lane, giving the host exact end-to-end inflight bytes immune to kernel `SO_SNDBUF` buffering,
///   plus automatic retransmission on surviving lanes if any single lane drops.
public enum RemoteStripe {
    public static let defaultLaneCount = 8
    public static let maxDialConcurrency = 2
    public static let chunkBytes = 12 * 1024
    public static let maxChunkBytes = 64 * 1024
    public static let perLaneWindow = 48 * 1024
    public static let helloLength = 12
    public static let chunkHeaderLength = 12
    public static let ackLength = 4
    private static let helloMagic: UInt32 = 0x534C_4E31 // "SLN1"

    public static func makeGroupID() -> UInt64 {
        var v: UInt64 = 0
        _ = Swift.withUnsafeMutableBytes(of: &v) { SecRandomCopyBytes(kSecRandomDefault, 8, $0.baseAddress!) }
        return v == 0 ? 1 : v
    }

    public static func encodeLaneHello(groupID: UInt64) -> Data {
        var d = Data(capacity: helloLength)
        d.appendBigEndian(helloMagic)
        d.appendBigEndian(groupID)
        return d
    }

    public static func decodeLaneHello(_ data: Data) -> UInt64? {
        guard data.count == helloLength else { return nil }
        guard data.readBigEndian(UInt32.self, at: 0) == helloMagic else { return nil }
        let g = data.readBigEndian(UInt64.self, at: 4)
        return g == 0 ? nil : g
    }

    public static func encodeChunk(seq: UInt64, payload: Data) -> Data {
        var d = Data(capacity: chunkHeaderLength + payload.count)
        d.appendBigEndian(seq)
        d.appendBigEndian(UInt32(payload.count))
        d.append(payload)
        return d
    }

    public static func decodeChunkHeader(_ data: Data) -> (seq: UInt64, length: Int)? {
        guard data.count == chunkHeaderLength else { return nil }
        let seq = data.readBigEndian(UInt64.self, at: 0)
        let len = Int(data.readBigEndian(UInt32.self, at: 8))
        guard len > 0, len <= maxChunkBytes else { return nil }
        return (seq, len)
    }

    public static func encodeAck(bytes: Int) -> Data {
        var d = Data(capacity: ackLength)
        d.appendBigEndian(UInt32(clamping: max(0, bytes)))
        return d
    }

    public static func decodeAck(_ data: Data) -> Int? {
        guard data.count == ackLength else { return nil }
        return Int(data.readBigEndian(UInt32.self, at: 0))
    }
}

/// Reassembles sequenced chunks arriving across parallel `sill-lane/1` connections into exact-order
/// `StreamMessage` headers and payloads. Single-threaded on the client's network queue.
public final class StripeAssembler {
    private var nextSeq: UInt64 = 0
    private var outOfOrder: [UInt64: Data] = [:]
    private var stream = Data()
    private var readOffset = 0
    private var parsedHeader: StreamHeader?

    public init() {}

    /// Inserts chunk `seq` and calls `onMessage` for every complete `StreamMessage` now contiguous.
    /// Returns `false` if a malformed/oversized message or excessive out-of-order gap was encountered.
    @discardableResult
    public func insert(seq: UInt64, payload: Data, onMessage: (StreamHeader, Data) -> Void) -> Bool {
        if seq < nextSeq { return true } // duplicate from a retransmitted dead lane
        if seq == nextSeq {
            stream.append(payload)
            nextSeq &+= 1
            while let queued = outOfOrder.removeValue(forKey: nextSeq) {
                stream.append(queued)
                nextSeq &+= 1
            }
            return drainMessages(onMessage: onMessage)
        } else {
            guard seq - nextSeq <= 2048 else { return false }
            if outOfOrder[seq] == nil {
                outOfOrder[seq] = payload
            }
            return true
        }
    }

    private func drainMessages(onMessage: (StreamHeader, Data) -> Void) -> Bool {
        while true {
            let available = stream.count - readOffset
            if parsedHeader == nil {
                guard available >= StreamMessage.headerLength else { break }
                let hdrSlice = stream.subdata(in: readOffset..<(readOffset + StreamMessage.headerLength))
                guard let h = StreamMessage.parseHeader(hdrSlice) else { return false }
                let cap = h.kind == .frame ? StreamMessage.maxFramePayload : StreamMessage.maxOtherHostPayload
                guard h.payloadLength >= 0, h.payloadLength <= cap else { return false }
                readOffset += StreamMessage.headerLength
                parsedHeader = h
            }
            if let h = parsedHeader {
                guard stream.count - readOffset >= h.payloadLength else { break }
                let body = h.payloadLength > 0
                    ? stream.subdata(in: readOffset..<(readOffset + h.payloadLength))
                    : Data()
                readOffset += h.payloadLength
                parsedHeader = nil
                onMessage(h, body)
            }
        }
        if readOffset > 0 {
            if readOffset == stream.count {
                stream.removeAll(keepingCapacity: true)
                readOffset = 0
            } else if readOffset >= 64 * 1024 {
                stream.removeSubrange(0..<readOffset)
                readOffset = 0
            }
        }
        return true
    }
}
