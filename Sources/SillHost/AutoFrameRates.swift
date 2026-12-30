import Foundation

/// The devices whose Frame Rate is Automatic (`Viewport.autoFrameRate`), each with its rule (AutoFrameRate), and when a rule may take a step: a step
/// starts the stream again, so never while something else does, and never in the way of what a person does. StreamCoordinator runs it.
///
/// What each device asks for goes through `asks`: its own rate, or fewer while its rule holds it. With no such device that is the rate it asks, and
/// nothing here is ever reached. Pure, checked with its mutants by Tests/checks/auto-rate.
struct AutoFrameRates<ID: Hashable> {
    private struct Entry {
        /// The rate the device asks for: another one is the person's own change, and starts the rule again.
        let ask: Int
        var rule: AutoFrameRate?
    }
    private var entries: [ID: Entry] = [:]

    /// What goes on at the Mac as a device's second closes.
    struct Now: Equatable {
        /// Something streams, and it is a picture of the Mac (a locked one's placeholder is still).
        var streams = true
        /// The stream is being started again, or is about to be: a pick, a turn, a setting, the Virtual Desktop made or sized anew, an encoder
        /// that hung, a capture macOS stopped.
        var changing = false
        /// Any device records: a step ends the video's part, since another rate comes with other parameter sets.
        var recording = false
        /// The device's picture is looked at.
        var watched = true

        /// A second that says something of the connection, and a moment for a step.
        var counts: Bool { streams && !changing && !recording && watched }
    }

    /// A device's viewport: Automatic or not, and what it asks for. One sent again with neither changed (a turn, a fold) keeps its rule.
    mutating func says(_ id: ID, automatic: Bool, asks ask: Int) {
        guard automatic else { entries[id] = nil; return }
        if entries[id]?.ask != ask { entries[id] = Entry(ask: ask, rule: nil) }
    }

    mutating func left(_ id: ID) { entries[id] = nil }
    mutating func allLeft() { entries = [:] }

    /// The Mac's Frame Rate is another one: a person's choice, tried whole.
    mutating func limitChanged() { for id in entries.keys { entries[id]?.rule = nil } }

    /// The stream started again, not for a step: what the rules know stays, and the next seconds do not count.
    mutating func restarted() { for id in entries.keys { entries[id]?.rule?.restarted() } }

    var ids: Set<ID> { Set(entries.keys) }
    /// Some device is held to fewer frames than it asks for.
    var holds: Bool { entries.values.contains { $0.rule?.held != nil } }

    /// What device `id`, which asks for `ask`, counts as asking for now.
    func asks(_ id: ID, _ ask: Int) -> Int { min(ask, entries[id]?.rule?.held ?? ask) }

    /// A second of device `id` closed. `steps`: the rates it could have now, from the most the Mac would give it (AutoFrameRate.steps). The step to
    /// take now, if any; `asks` counts it already.
    mutating func close(_ id: ID, _ second: AutoFrameRate.Second, load: AutoFrameRate.Load, steps: [Int], now: Now) -> AutoFrameRate.Move? {
        guard entries[id] != nil else { return nil }        // it left, or picked a rate of its own
        guard now.counts else { entries[id]?.rule?.restarted(); return nil }
        if entries[id]?.rule == nil { entries[id]?.rule = AutoFrameRate(steps: steps) } else { entries[id]?.rule?.follow(steps) }
        return entries[id]?.rule?.close(second, load: load)
    }
}
