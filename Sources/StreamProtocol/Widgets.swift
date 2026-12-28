import Foundation

// Laptop widgets on the iPhone Duo (Trackpad Only, laptop pose): the Mac's output volume and a
// Spotify bar. Kind 67, both ways, additive and capability-gated:
//   • A host says `WindowList.widgets` 1 (`Widgets.generation`) when it takes commands and sends
//     state; a device sends kind 67 only to such a host. A device says `Hello.widgets` 1 when it
//     reads state; a host sends kind 67 only to such a device.
//   • Device → host: WidgetCommand (JSON) — subscribe/unsubscribe, to the widgets it shows (`kinds`)
//     or all, set volume or mute, or a Spotify transport action. Host → device: WidgetState (JSON) — current volume/mute and the
//     Spotify state, pushed whenever it changes and at each subscribe.
//   • Nothing is sent or acted on while the Mac is locked; the list leaves `widgets` out then, as
//     it does for the other capabilities that act on the Mac.

public enum Widgets {
    /// `WindowList.widgets` and `Hello.widgets`: 1, volume and Spotify state.
    public static let generation = 1
    /// Widget kind keys as stored in a device's local laptop widget layout.
    public static let volumeKind = "volume"
    public static let spotifyKind = "spotify"
    public static let kinds: Set<String> = [volumeKind, spotifyKind]
    /// Spotify transport actions a device may ask for.
    public static let playPause = "playPause"
    public static let next = "next"
    public static let previous = "previous"
    public static let spotifyActions: Set<String> = [playPause, next, previous]

    public static func hostTakes(_ said: Int?) -> Bool { (said ?? 0) >= generation }
    public static func deviceTakes(_ said: Int?) -> Bool { (said ?? 0) >= generation }
    /// Spotify states, as plain strings so a newer host's word is read as unavailable by an older
    /// reader rather than failing the whole state.
    public static let spotifyPlaying = "playing"
    public static let spotifyPaused = "paused"
    public static let spotifyStopped = "stopped"
    public static let spotifyNotRunning = "notRunning"
    public static let spotifyNotInstalled = "notInstalled"
    public static let spotifyPermission = "permissionDenied"
    public static let spotifyUnavailable = "unavailable"
}

/// Device → host, kind 67. Every field optional: `{"subscribe":true}` asks for state (pushed on
/// each change), `{"subscribe":false}` stops it; `volume` is 0...1 of the Mac's output volume;
/// `muted` sets output mute; `spotify` is one of `Widgets.spotifyActions`; `kinds`, beside `subscribe`, the
/// widgets it shows, so the Mac follows (and asks Spotify for) nothing no one looks at.
public struct WidgetCommand: Codable, Equatable, Sendable {
    public var subscribe: Bool?
    public var volume: Double?
    public var muted: Bool?
    public var spotify: String?
    /// `Widgets.volumeKind`, `Widgets.spotifyKind`; left out, every one. A kind the host does not know is skipped.
    public var kinds: [String]?

    public init(subscribe: Bool? = nil, volume: Double? = nil, muted: Bool? = nil, spotify: String? = nil, kinds: [String]? = nil) {
        self.subscribe = subscribe; self.volume = volume; self.muted = muted; self.spotify = spotify; self.kinds = kinds
    }

    /// The kinds a subscription asks for, of those this host knows.
    public var wantedKinds: Set<String> { kinds.map { Widgets.kinds.intersection($0) } ?? Widgets.kinds }

    /// A command as the host parses it: a non-finite or out-of-range volume and an unknown Spotify
    /// action are dropped (nil), so they neither act nor fail the rest of the message.
    public static func read(_ payload: Data) -> WidgetCommand? {
        guard payload.count <= 4096, var cmd = Wire.decode(WidgetCommand.self, from: payload) else { return nil }
        if let v = cmd.volume, !(v.isFinite && v >= 0 && v <= 1) { cmd.volume = nil }
        if let a = cmd.spotify, !Widgets.spotifyActions.contains(a) { cmd.spotify = nil }
        guard cmd.subscribe != nil || cmd.volume != nil || cmd.muted != nil || cmd.spotify != nil else { return nil }
        return cmd
    }
}

/// Spotify's state as the Mac's AppleScript bridge reads it.
public struct SpotifyWireState: Codable, Equatable, Sendable {
    /// One of `Widgets.spotifyPlaying`…`spotifyUnavailable` (an unknown word from a newer host is
    /// treated as unavailable).
    public var status: String
    public var track: String?
    public var artist: String?
    public var album: String?
    /// The current track's artwork URL (https://i.scdn.co/...); nil when Spotify has none.
    public var artwork: String?

    public init(status: String, track: String? = nil, artist: String? = nil, album: String? = nil, artwork: String? = nil) {
        self.status = status; self.track = track; self.artist = artist; self.album = album; self.artwork = artwork
    }

    public var isPlaying: Bool { status == Widgets.spotifyPlaying }
}

/// Host → device, kind 67: the Mac's output volume and Spotify state.
public struct WidgetState: Codable, Equatable, Sendable {
    /// 0...1, the Mac's default output volume; nil when the Mac has no settable output.
    public var volume: Double?
    public var muted: Bool?
    public var spotify: SpotifyWireState?

    public init(volume: Double? = nil, muted: Bool? = nil, spotify: SpotifyWireState? = nil) {
        self.volume = volume; self.muted = muted; self.spotify = spotify
    }

    /// What of it a device that shows `kinds` is sent.
    public func only(_ kinds: Set<String>) -> WidgetState {
        let volume = kinds.contains(Widgets.volumeKind)
        return WidgetState(volume: volume ? self.volume : nil, muted: volume ? muted : nil,
                           spotify: kinds.contains(Widgets.spotifyKind) ? spotify : nil)
    }

    /// What a device that shows `kinds` is sent now, nil for nothing new. `last`: what it was sent since it asked;
    /// `told`: whether its connection was ever sent any. An empty state is news only then: it takes away what the device
    /// still shows, such as the slider of an output that made way for one without a volume.
    public func news(for kinds: Set<String>, last: WidgetState?, told: Bool) -> WidgetState? {
        let shown = only(kinds)
        if shown == last || (!told && shown == WidgetState()) { return nil }
        return shown
    }

    /// The state as a device reads it: out-of-range volume is clamped, and nothing else dropped.
    public static func read(_ payload: Data) -> WidgetState? {
        guard payload.count <= 8192, var s = Wire.decode(WidgetState.self, from: payload) else { return nil }
        if let v = s.volume { s.volume = v.isFinite ? min(1, max(0, v)) : nil }
        if let spot = s.spotify {
            let known: Set<String> = [Widgets.spotifyPlaying, Widgets.spotifyPaused, Widgets.spotifyStopped,
                                      Widgets.spotifyNotRunning, Widgets.spotifyNotInstalled, Widgets.spotifyPermission,
                                      Widgets.spotifyUnavailable]
            if !known.contains(spot.status) { s.spotify = SpotifyWireState(status: Widgets.spotifyUnavailable) }
            if let a = s.spotify?.artwork, !(a.hasPrefix("https://") || a.hasPrefix("http://")) { s.spotify?.artwork = nil }
        }
        return s
    }
}
