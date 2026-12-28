import Foundation

// The first public build's readers, frozen (Sill 0.3.0, the tag v0.3.0, 2026-09-26): every Codable type its
// Sources/StreamProtocol had, with exactly the fields and cases it had, by their names and types, read from the tag by the
// wire-registry check's own reader (89 fields of 18 messages, 20 cases of 5 enums). That build wrote no coder by hand, so the
// compiler's are its coders. NEVER EDITED: the floor does not change. What every later build must still say to it, and
// read from it, is checked in main.swift.
enum Floor {
    struct Hello: Codable, Equatable { var appVersion: String?; var build: String?; var device: String?; var `protocol`: Int? }
    struct WindowInfo: Codable, Equatable { var appName: String; var bundleID: String; var height: Int; var id: UInt32; var title: String; var width: Int }
    struct WindowList: Codable, Equatable { var active: StreamSource; var hostVersion: String?; var launchID: String?; var macName: String; var `protocol`: Int?; var windows: [WindowInfo] }
    struct AppInfo: Codable, Equatable { var bundleID: String; var name: String }
    struct LaunchApp: Codable, Equatable { var bundleID: String }
    struct Viewport: Codable, Equatable { var fps: Int?; var height: Double; var localCursor: Bool?; var scale: Double?; var width: Double }
    struct ClientStats: Codable, Equatable { var device: String; var fps: Int; var frameAgeMaxMs: Int?; var frameAgeMs: Int; var rttMaxMs: Int?; var rttMs: Int }
    struct StreamSettings: Codable, Equatable { var bitrate: Int; var captureScale: Double; var directWireless: Bool?; var maxFPS: Int; var prioritizeSpeed: Bool; var virtualDisplay: Bool }
    struct RunningStream: Codable, Equatable { var fps: Int; var height: Int; var mbps: Int; var onVirtualDisplay: Bool; var width: Int }
    struct HostSettingsState: Codable, Equatable { var answering: Int?; var persistent: Bool; var settings: StreamSettings; var softwareEncoder: Bool; var stream: RunningStream?; var virtualDisplayAvailable: Bool; var virtualDisplayNote: String? }
    struct HostSettingsChange: Codable, Equatable { var bitrate: Int?; var captureScale: Double?; var directWireless: Bool?; var maxFPS: Int?; var prioritizeSpeed: Bool?; var token: Int?; var virtualDisplay: Bool? }
    struct MacAddress: Codable, Equatable { var host: String; var kind: String; var port: Int?; var via: String }
    struct MacInfo: Codable, Equatable { var addresses: [MacAddress]; var internet: Bool; var issuedAt: Double; var macID: String; var name: String; var remoteAccess: Bool; var remotePort: Int; var v: Int }
    struct SignedMacInfo: Codable, Equatable { var info: String; var key: String; var sig: String }
    struct PairRequest: Codable, Equatable { var method: String; var model: String?; var name: String; var proof: String; var v: Int }
    struct PairResult: Codable, Equatable { var macID: String?; var name: String?; var ok: Bool; var proof: String?; var reason: String?; var recognitionKey: String?; var retryAfter: Double?; var triesLeft: Int? }
    struct Goodbye: Codable, Equatable { var message: String?; var minimumVersion: String?; var reason: String; var reconnect: Bool? }
    struct WindowCommand: Codable, Equatable {
        enum Action: String, Codable { case close, minimize, fullScreen }
        var id: UInt32; var action: Action
    }
    enum StreamSource: Codable, Equatable { case none; case window(UInt32); case desktop }
    enum PointerAction: String, Codable { case move, leftDown, leftUp, rightDown, rightUp }
    enum ScrollPhase: String, Codable { case began, ended, momentumBegan, momentumEnded }
    enum InputEvent: Codable, Equatable {
        case pointer(PointerAction, x: Double, y: Double)
        case scroll(x: Double, y: Double, dx: Double, dy: Double)
        case text(String)
        case scrollGesture(ScrollPhase, x: Double, y: Double)
        case key(hidUsage: UInt16, down: Bool, modifiers: UInt64)
    }
}
