import AVFAudio

/// Starts a player node on an engine that has just been started, for both apps.
///
/// AVAudioPlayerNode's `play()` has no way to say it could not: where it cannot it raises an exception, which Swift cannot
/// catch, and the app ends. That is the moment headphones come or go: the engine has started, the hardware changes under it,
/// and `play()`, which waits for the output's next cycle, finds none ("player did not see an IO cycle.", iOS 27.1). On an
/// engine that has stopped itself (AVAudioEngineConfigurationChange) iOS 27 plays nothing and says nothing. From iOS 27 and
/// macOS 27 `playAudio()` gives each of these as an error, so that is what is called, and nothing calls `play()` itself.
///
/// Before them there is no such call. The engine is looked at right before `play()`, which finds one that has stopped; an
/// output that stalls in the same instant can still end the app there.
public enum PlayerStart {
    /// Starts `player`; what kept it from starting, for the log, or nil. The caller has it as an engine that would not start.
    public static func play(_ player: AVAudioPlayerNode, on engine: AVAudioEngine) -> String? {
        if #available(iOS 27, macOS 27, *) { return asked(player, on: engine) }
        return looked(player, on: engine)
    }

    static let stopped = "the engine stopped as it started"

    @available(iOS 27, macOS 27, *)
    static func asked(_ player: AVAudioPlayerNode, on engine: AVAudioEngine) -> String? {
        do {
            try player.playAudio()
            return nil
        } catch {
            return engine.isRunning ? "the player, error \((error as NSError).code)" : stopped
        }
    }

    static func looked(_ player: AVAudioPlayerNode, on engine: AVAudioEngine) -> String? {
        guard engine.isRunning else { return stopped }
        player.play()
        return nil
    }
}
