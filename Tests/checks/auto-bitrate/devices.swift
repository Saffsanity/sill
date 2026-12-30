// AutoBitrates (Sources/SillHost/AutoBitrates.swift): the devices of one Mac, each with its rule; one stream for all. And whether it runs at all.
import Foundation

func checkDevices() {
    typealias All = AutoBitrates<String>
    let top = 15_000_000, picked = LinkJudge.Quality(bitrate: 15_000_000, fps: 60, captureScale: 2)
    let slow = AutoBitrate.Second(link: .init(sent: 30, withheld: 30, taken: 500_000, waiting: 0, heard: true), ageMs: 30, carriedKbps: 9000, queued: 1_000_000)
    let fine = AutoBitrate.Second(link: .init(sent: 60, withheld: 0, taken: 1_800_000, waiting: 0, heard: true), ageMs: 30)
    /// Two slow seconds of `id`: the step they bring.
    func falls(_ a: inout All, _ id: String, top: Int = top, looks: @escaping (String) -> Bool = { _ in true }) -> AutoBitrate.Move? {
        _ = a.close(id, slow, fps: 60, keyframe: 0, top: top, looks: looks)
        return a.close(id, slow, fps: 60, keyframe: 0, top: top, looks: looks)
    }

    var a = All()
    a.streams(picked, top: top)
    eq(falls(&a, "iPad"), nil, "a device that never joined: nothing")
    eq(a.ids, [], "nobody")
    eq(a.bits(top: top) { _ in true }, top, "the Quality's bits")
    a.joined("iPad")
    eq(a.ids, ["iPad"], "one that joined")
    eq(a.bits(top: top) { _ in true }, top, "is at the Quality picked")
    let m = falls(&a, "iPad")
    eq(m?.to, 7_200_000, "and goes down by its own seconds")
    check((m?.pause ?? 0) > 0.8, "what waits goes first")
    eq(a.bits(top: top) { _ in true }, 7_200_000, "the stream with it")

    a.joined("iPhone")
    eq(a.bits(top: top) { _ in true }, 7_200_000, "a second device: the slowest decides for all")
    eq(a.bits(top: top) { $0 == "iPhone" }, top, "but not one that nobody looks at")
    var c = All()
    c.joined("iPad")
    eq(falls(&c, "iPad", looks: { _ in false }), nil, "whose seconds say nothing either")
    for _ in 0..<60 { _ = a.close("iPhone", fine, fps: 60, keyframe: 0, top: top) { _ in true } }
    eq(a.bits(top: top) { _ in true }, 7_200_000, "a good connection beside it changes nothing")
    var b = a
    _ = b.close("iPad", slow, fps: 60, keyframe: 0, top: top) { _ in true }; _ = b.close("iPad", slow, fps: 60, keyframe: 0, top: top) { _ in true }
    let beside = { () -> AutoBitrate.Move? in for _ in 0..<12 { if let m = b.close("iPad", slow, fps: 60, keyframe: 0, top: top, looks: { _ in true }) { return m } }; return nil }()
    check(beside != nil && beside?.pause == 0, "beside a device that looks nothing is held back from the encoder")
    for k in 0..<8 {
        var many = All()
        for i in 0..<8 { many.joined("device \(i)"); _ = many.close("device \(i)", fine, fps: 60, keyframe: 0, top: top) { _ in true } }
        _ = falls(&many, "device \(k)")
        eq(many.bits(top: top) { _ in true }, 7_200_000, "the slowest of 8, whichever it is")
    }
    a.left("iPad")
    eq(a.bits(top: top) { _ in true }, top, "the slow one left: the Quality again")
    eq(falls(&a, "iPad"), nil, "a second of it that comes late: nothing")
    eq(a.ids, ["iPhone"], "and it stays gone")

    a = All()
    a.streams(picked, top: top)
    a.joined("iPad")
    _ = falls(&a, "iPad")
    for _ in 0..<10 { _ = a.close("iPad", fine, fps: 60, keyframe: 0, top: top) { _ in true } }
    a.streams(picked, top: top)
    eq(a.bits(top: top) { _ in true }, 7_200_000, "the stream starts again (a window picked): what it knows stays")
    eq(falls(&a, "iPad"), nil, "and the next seconds do not count")
    a.streams(nil, top: top); a.streams(picked, top: top)
    eq(a.bits(top: top) { _ in true }, 7_200_000, "nothing streamed for a while: the same")
    a.streams(.init(bitrate: 15_000_000, fps: 120, captureScale: 2), top: 30_000_000)
    eq(a.bits(top: 30_000_000) { _ in true }, 7_200_000, "another frame rate: the same connection")
    a.streams(.init(bitrate: 15_000_000, fps: 30, captureScale: 2), top: 5_000_000)
    eq(a.bits(top: 5_000_000) { _ in true }, 5_000_000, "never over what it asks for in all")
    a.streams(picked, top: top)
    eq(a.bits(top: top) { _ in true }, top, "which it had whole: whole again at 60")
    a.streams(.init(bitrate: 25_000_000, fps: 30, captureScale: 2), top: 12_500_000)
    eq(a.bits(top: 12_500_000) { _ in true }, 12_500_000, "another Quality: a person's choice, tried whole")
    _ = falls(&a, "iPad", top: 12_500_000)
    check(a.bits(top: 12_500_000) { _ in true } < 12_500_000, "and judged again")
    a.streams(.init(bitrate: 25_000_000, fps: 30, captureScale: 1), top: 12_500_000)
    eq(a.bits(top: 12_500_000) { _ in true }, 12_500_000, "another Resolution too")

    // Off: for everyone, until this Mac is told otherwise.
    let on = { (stored: Bool, app: Bool, test: Bool, value: String?) in
        All.isOn(stored: stored, app: app, testHost: test, environment: value.map { [All.variable: $0] } ?? [:])
    }
    check(!on(false, true, false, nil), "Sill for Mac as it is, new or old: off")
    check(on(true, true, false, nil), "told by its hidden setting: on")
    check(!on(false, true, false, "1") && !on(false, false, false, "1"), "the test's variable: not outside a test host")
    check(on(false, false, true, "1") && !on(false, false, true, nil) && !on(false, false, true, "0"), "on a test host by it alone")
    check(!on(true, false, false, nil) && !on(true, false, true, nil), "the hidden setting is Sill.app's")
    eq(All.key, "Sill.autoQuality", "its name")
}
