import Foundation
import StreamProtocol

/// Asking Spotify by script, which can take seconds (its permission prompt): one at a time, and an answer to a question from
/// before Spotify's own news is dropped, or a song it was playing would stay up after it quit.
struct SpotifyAsk {
    enum Answer: Equatable {
        case use
        /// Older than the news, which says all there is.
        case drop
        /// Older than another question: that one is asked now.
        case again
    }
    private var asking = false
    private var askAgain = false
    private var revision = 0
    private var askedAt = 0

    /// Whether to ask now; else once the question under way is answered.
    mutating func ask() -> Bool {
        guard !asking else { askAgain = true; return false }
        asking = true
        askedAt = revision
        return true
    }

    /// Spotify said something itself, or quit or began.
    mutating func news() { revision += 1 }

    mutating func answered() -> Answer {
        defer { asking = false; askAgain = false }
        return askAgain ? .again : askedAt == revision ? .use : .drop
    }
}

/// What Spotify says of itself and what it is asked, for the laptop widget (WidgetHub). The Mac app posts a distributed
/// notification at every change of what plays, so nothing has to ask it once a second; it is asked once as a device
/// begins to watch, and for what the notification leaves out, the artwork.
///
/// Pure: Foundation and StreamProtocol (Tests/checks/widgets). Nothing here runs a script.
enum SpotifyNews {
    static let bundleID = "com.spotify.client"
    static let notification = "com.spotify.client.PlaybackStateChanged"

    /// The state after a notification with `info`, and whether Spotify is to be asked: for the artwork of another track,
    /// or when the notification says nothing this reads. `was` a refusal (no permission): asked again rather than shown
    /// as playing, since its buttons would do nothing; the person may have allowed it since.
    static func after(_ info: [AnyHashable: Any]?, was: SpotifyWireState?) -> (state: SpotifyWireState?, ask: Bool) {
        if was?.status == Widgets.spotifyPermission { return (was, true) }
        func word(_ key: String) -> String? {
            (info?[key] as? String).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        let status: String
        switch word("Player State")?.lowercased() {
        case "playing": status = Widgets.spotifyPlaying
        case "paused": status = Widgets.spotifyPaused
        case "stopped": return (SpotifyWireState(status: Widgets.spotifyStopped), false)
        default: return (was, true)
        }
        var state = SpotifyWireState(status: status, track: word("Name"), artist: word("Artist"), album: word("Album"))
        guard state.track != nil else { return (was, true) }
        let same = was.map { $0.track == state.track && $0.artist == state.artist && $0.album == state.album } ?? false
        if same { state.artwork = was?.artwork }
        return (state, state.artwork == nil)
    }

    /// `body` told to Spotify only while it runs: a `tell` alone launches it, and it may quit between a look and the script.
    private static func whileRunning(_ body: String) -> String {
        """
        if application "Spotify" is running then
        tell application "Spotify"
        \(body)
        end tell
        else
        return "\(Widgets.spotifyNotRunning)"
        end if
        """
    }

    /// Asks for the state: the status, then the track's name, artist, album and artwork, a line each. A stopped player has
    /// no track to ask for, which would be an error.
    static var stateScript: String {
        whileRunning("""
        if player state is playing then
            set s to "\(Widgets.spotifyPlaying)"
        else if player state is paused then
            set s to "\(Widgets.spotifyPaused)"
        else
            return "\(Widgets.spotifyStopped)"
        end if
        set t to current track
        return s & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (artwork url of t)
        """)
    }

    /// Nil for an action this host does not know.
    static func script(for action: String) -> String? {
        switch action {
        case Widgets.playPause: return whileRunning("playpause")
        case Widgets.next: return whileRunning("next track")
        case Widgets.previous: return whileRunning("previous track")
        default: return nil
        }
    }

    /// The state from `stateScript`'s output, or from what went wrong.
    static func state(out: String, err: String) -> SpotifyWireState {
        if let problem = problem(err) { return SpotifyWireState(status: problem) }
        let lines = out.trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        func field(_ index: Int) -> String? {
            guard lines.count > index else { return nil }
            let s = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
        let status = field(0) ?? ""
        switch status {
        case Widgets.spotifyStopped, Widgets.spotifyNotRunning: return SpotifyWireState(status: status)
        case Widgets.spotifyPlaying, Widgets.spotifyPaused:
            let art = field(4).flatMap { $0.hasPrefix("https://") || $0.hasPrefix("http://") ? $0 : nil }
            return SpotifyWireState(status: status, track: field(1), artist: field(2), album: field(3), artwork: art)
        default: return SpotifyWireState(status: Widgets.spotifyUnavailable)
        }
    }

    /// The status an error stands for; nil for none.
    static func problem(_ err: String) -> String? {
        let e = err.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !e.isEmpty else { return nil }
        if e.contains("-1743") || e.contains("not authorized") || e.contains("not allowed") { return Widgets.spotifyPermission }
        if e.contains("-600") || e.contains("isn't running") || e.contains("isn’t running") || e.contains("is not running") {
            return Widgets.spotifyNotRunning
        }
        return Widgets.spotifyUnavailable
    }
}
