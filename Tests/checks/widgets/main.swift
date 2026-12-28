import Foundation

// The laptop widgets (kind 67, Widgets.swift) and what the host makes of Spotify (SpotifyNews.swift).
var failures = 0, checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func command(_ json: String) -> WidgetCommand? { WidgetCommand.read(Data(json.utf8)) }
func state(_ json: String) -> WidgetState? { WidgetState.read(Data(json.utf8)) }

// A command.
check(command(#"{"subscribe":true}"#)?.wantedKinds == Widgets.kinds, "a subscription that names no kinds asks for all")
check(command(#"{"subscribe":true,"kinds":["volume"]}"#)?.wantedKinds == ["volume"], "for the volume alone")
check(command(#"{"subscribe":true,"kinds":["later","spotify"]}"#)?.wantedKinds == ["spotify"], "a kind from a later device is skipped")
check(command(#"{"subscribe":true,"kinds":[]}"#)?.wantedKinds == [], "none is none")
check(WidgetCommand.read(Wire.encode(WidgetCommand(subscribe: true, kinds: ["volume"]))) == WidgetCommand(subscribe: true, kinds: ["volume"]), "round trip")
check(!String(data: Wire.encode(WidgetCommand(subscribe: true)), encoding: .utf8)!.contains("kinds"), "no kinds, no key")
check(command(#"{"volume":0.5}"#)?.volume == 0.5 && command(#"{"volume":0}"#)?.volume == 0 && command(#"{"volume":1}"#)?.volume == 1, "a volume from 0 to 1")
check(command(#"{"volume":1.01}"#) == nil && command(#"{"volume":-0.1}"#) == nil, "one out of range is no command")
check(command(#"{"volume":7,"muted":true}"#) == WidgetCommand(muted: true), "nor spoils the rest of it")
check(Widgets.spotifyActions.allSatisfy { command(#"{"spotify":"\#($0)"}"#)?.spotify == $0 }, "the three actions")
check(command(#"{"spotify":"quit"}"#) == nil && command("{}") == nil && command("no") == nil && command(#"{"later":1}"#) == nil, "an unknown one, nothing, and no JSON")
check(WidgetCommand.read(Data(#"{"muted":true}"#.utf8) + Data(repeating: 0x20, count: 4096)) == nil, "too long")

// The state.
check(state(#"{"volume":1.5}"#)?.volume == 1 && state(#"{"volume":-1}"#)?.volume == 0 && state("{}") == WidgetState(), "a volume held to 0…1")
check(state(#"{"spotify":{"status":"dancing","track":"T"}}"#)?.spotify == SpotifyWireState(status: Widgets.spotifyUnavailable), "a status from a later host")
check(state(#"{"spotify":{"status":"playing","artwork":"file:///etc/x"}}"#)?.spotify?.artwork == nil
      && state(#"{"spotify":{"status":"playing","artwork":"https://i.scdn.co/a"}}"#)?.spotify?.artwork == "https://i.scdn.co/a", "artwork from the web alone")
let song = SpotifyWireState(status: Widgets.spotifyPlaying, track: "T", artist: "A", album: "B", artwork: "https://i.scdn.co/a")
let full = WidgetState(volume: 0.5, muted: false, spotify: song)
check(full.only(Widgets.kinds) == full && full.only([Widgets.volumeKind]) == WidgetState(volume: 0.5, muted: false)
      && full.only([Widgets.spotifyKind]) == WidgetState(spotify: song) && full.only([]) == WidgetState(), "a device is sent what it shows")

// What a device is sent: its news alone, and nothing at all before there is something to say. Once it was sent something,
// an empty state is news: the output that has no volume takes the slider away.
let volumeOnly: Set<String> = [Widgets.volumeKind], loud = WidgetState(volume: 0.5, muted: false)
check(WidgetState().news(for: volumeOnly, last: nil, told: false) == nil, "nothing known yet: not sent")
check(full.news(for: volumeOnly, last: nil, told: false) == loud, "the first state")
check(full.news(for: volumeOnly, last: loud, told: true) == nil, "the same again: not sent, whatever Spotify does")
check(WidgetState(spotify: song).news(for: volumeOnly, last: loud, told: true) == WidgetState(), "the output changed to one without a volume: told")
check(WidgetState().news(for: volumeOnly, last: WidgetState(), told: true) == nil, "once")
check(WidgetState().news(for: volumeOnly, last: nil, told: true) == WidgetState(), "also when it asks afresh, having been told a volume before")

// Asking Spotify: one script at a time, and no answer from before the news.
do {
    var a = SpotifyAsk()
    check(a.ask() && !a.ask(), "one at a time")
    check(a.answered() == .again && a.ask() && a.answered() == .use, "asked meanwhile: asked again, and that answer counts")
    check(a.ask(), "asked")
    a.news()
    check(a.answered() == .drop, "it quit or paused meanwhile: the answer is from before, and the news stands")
    check(a.ask() && a.answered() == .use, "the next answer counts again")
    a.news()
    check(a.ask() && a.answered() == .use, "news from before the question drops nothing")
    check(a.ask(), "asked")
    a.news()
    check(!a.ask() && a.answered() == .again, "news that needs an answer: asked again")
}

// Spotify's own word.
func info(_ state: String, _ name: String? = "T", artist: String = "A") -> [AnyHashable: Any] {
    var i: [AnyHashable: Any] = ["Player State": state, "Artist": artist, "Album": "B"]
    i["Name"] = name
    return i
}
var paused = song; paused.status = Widgets.spotifyPaused
check(SpotifyNews.after(info("Paused"), was: song) == (paused, false), "paused: known at once, its artwork kept, Spotify not asked")
check(SpotifyNews.after(info("Playing"), was: paused) == (song, false), "and on")
var next = song; next.track = "U"; next.artwork = nil
check(SpotifyNews.after(info("Playing", "U"), was: song) == (next, true), "another track: shown at once, asked for its artwork")
check(SpotifyNews.after(info("Playing", artist: "Z"), was: song).ask, "the same name by another artist is another track")
check(SpotifyNews.after(info("Playing"), was: nil).ask && SpotifyNews.after(info("Stopped", nil), was: song) == (SpotifyWireState(status: Widgets.spotifyStopped), false),
      "the first word; and stopped")
check(SpotifyNews.after(nil, was: song) == (song, true) && SpotifyNews.after(info("Dancing"), was: song) == (song, true)
      && SpotifyNews.after(info("Playing", nil), was: song) == (song, true), "a word this does not read: nothing changes, and Spotify is asked")
let refused = SpotifyWireState(status: Widgets.spotifyPermission)
check(SpotifyNews.after(info("Playing"), was: refused) == (refused, true), "not allowed: asked again, never shown as if its buttons worked")

// Its answers.
check(SpotifyNews.state(out: "playing\nT\nA\nB\nhttps://i.scdn.co/a\n", err: "") == song, "playing")
check(SpotifyNews.state(out: "paused\nT\n\n\nmissing value\n", err: "") == SpotifyWireState(status: Widgets.spotifyPaused, track: "T"), "with gaps")
check(SpotifyNews.state(out: "stopped\n", err: "").status == Widgets.spotifyStopped && SpotifyNews.state(out: "notRunning\n", err: "").status == Widgets.spotifyNotRunning
      && SpotifyNews.state(out: "", err: "").status == Widgets.spotifyUnavailable, "stopped, not running, nothing")
check(SpotifyNews.state(out: "", err: "Not authorized to send Apple events to Spotify. (-1743)").status == Widgets.spotifyPermission
      && SpotifyNews.state(out: "", err: "Application isn’t running. (-600)").status == Widgets.spotifyNotRunning
      && SpotifyNews.state(out: "", err: "timeout").status == Widgets.spotifyUnavailable && SpotifyNews.problem(" \n") == nil, "what went wrong")

// No script launches it.
for script in [SpotifyNews.stateScript] + Widgets.spotifyActions.sorted().compactMap(SpotifyNews.script(for:)) {
    check(script.hasPrefix("if application \"Spotify\" is running then\ntell application \"Spotify\"\n") && script.hasSuffix("\nend if"), "told only while it runs: \(script)")
}
check(Widgets.spotifyActions.allSatisfy { SpotifyNews.script(for: $0) != nil } && SpotifyNews.script(for: "quit") == nil, "a script for each action and no other")

print(failures == 0 ? "widgets: all \(checks) checks passed" : "widgets: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
