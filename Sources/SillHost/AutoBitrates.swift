import Foundation

/// Automatic Quality (docs/auto-bitrate-plan.md) for the devices of one Mac, each with its rule (AutoBitrate). There is one stream and one Quality
/// for all, so the slowest connection whose device looks at the picture decides the bits for every one. StreamCoordinator runs it.
///
/// Off unless this Mac is told otherwise (`isOn`): then no device is in it, and nothing here is ever reached. Pure, checked with its mutants by
/// Tests/checks/auto-bitrate.
struct AutoBitrates<ID: Hashable> {
    private var rules: [ID: AutoBitrate?] = [:]
    /// The Quality the rules know: its bits per 60 fps, and its resolution.
    private var quality: LinkJudge.Quality?

    var ids: Set<ID> { Set(rules.keys) }

    mutating func joined(_ id: ID) { rules[id] = .some(nil) }
    mutating func left(_ id: ID) { rules[id] = nil }

    /// A stream starts at `quality` (nil: nothing streams), which has `top` bits a second in all. Another Quality or resolution is a person's
    /// choice, tried whole; one that stays keeps what the rules know, at another frame rate too, and the next seconds do not count.
    mutating func streams(_ new: LinkJudge.Quality?, top: Int) {
        guard let new else { return }
        let afresh = quality.map { $0.bitrate != new.bitrate || $0.captureScale != new.captureScale } ?? true
        quality = new
        for id in rules.keys {
            if afresh { rules[id] = .some(nil) } else { rules[id]??.follow(top: top); rules[id]??.restarted() }
        }
    }

    /// The bits a second the stream has now, of `top`: those of the slowest connection whose device `looks` at the picture.
    func bits(top: Int, looks: (ID) -> Bool) -> Int {
        rules.compactMap { id, rule in looks(id) ? rule?.bits : nil }.reduce(top) { min($0, $1) }
    }

    /// A second of device `id`, which is sent `fps` pictures a second, closed. The step to take now, if any; `bits` counts it already. Nothing is
    /// held back from the encoder for it beside another device that looks, whose picture would stand still for it.
    mutating func close(_ id: ID, _ second: AutoBitrate.Second, fps: Int, keyframe: Int, top: Int, looks: (ID) -> Bool) -> AutoBitrate.Move? {
        guard let known = rules[id], looks(id) else { return nil }         // it left
        var rule = known ?? AutoBitrate(top: top)
        rule.follow(top: top)
        rules[id] = rule
        let running = bits(top: top, looks: looks)
        var move = rule.close(second, load: .init(fps: fps, keyframe: keyframe, running: running))
        rules[id] = rule
        if rules.keys.contains(where: { $0 != id && looks($0) }) { move?.pause = 0 }
        return move
    }

    // MARK: Whether it runs

    /// Sill for Mac's hidden setting, for trying it (`defaults write me.saffer.sill.mac Sill.autoQuality -bool true`); no row in Settings has it, and
    /// nothing sets it. Read as a device connects.
    static var key: String { "Sill.autoQuality" }
    /// TEST ONLY: a --synthetic host runs it with this at 1.
    static var variable: String { "SILL_TEST_AUTO_QUALITY" }

    static func isOn(stored: Bool, app: Bool, testHost: Bool, environment: [String: String]) -> Bool {
        (app && stored) || (testHost && environment[variable] == "1")
    }
}
