import Foundation
import StreamProtocol
import UIKit

/// The keys the Mac does itself (kind 67): MacKeyLink joined to this client's session.
extension StreamClient {
    /// Once, as the client is made.
    func linkMacKeys() {
        macKeys.send = { [weak self] ask in self?.send(.macKey, payload: Wire.encode(ask)) }
    }

    /// Says `notice` over the picture for a moment, and to VoiceOver; the last one is the one that shows. Main thread.
    func tell(_ notice: KeyRowMac.Notice) {
        keyNotice = notice
        UIAccessibility.post(notification: .announcement, argument: notice.text)
        keyNoticeExpiry?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.keyNotice = nil }
        keyNoticeExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + notice.seconds, execute: work)
    }

    #if DEBUG
    /// Harness: `-SillMacKey "soundOutput, stayAwake=on, shortcut?, open=~/Downloads"` asks the connected Mac for each, a second
    /// apart, once its list names any key, and prints every answer. A question mark looks and does nothing. For a test host
    /// (--synthetic), which only says what it was asked; any other Mac does it.
    func runMacKeyScript() {
        guard !macKeyScriptRan, macKeys.offered != nil, let script = UserDefaults.standard.string(forKey: "SillMacKey") else { return }
        macKeyScriptRan = true
        for (i, step) in script.split(separator: ",").enumerated() {
            var word = step.trimmingCharacters(in: .whitespaces)
            let looks = word.hasSuffix("?")
            if looks { word.removeLast() }
            let parts = word.split(separator: "=", maxSplits: 1).map(String.init)
            guard let name = parts.first, let key = MacKey(rawValue: name) else { print("mac key: \(word): no such key"); continue }
            let with = parts.count > 1 ? parts[1] : nil
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i)) { [weak self] in
                guard let self else { return }
                print("mac key: \(looks ? "looking at" : "pressing") \(name)\(self.macKeys.offers(key) ? "" : ", which this Mac doesn't offer")")
                let then: MacKeyLink.Then = { answer in
                    print("mac key: \(name): \(answer.map { String(decoding: Wire.encode($0), as: UTF8.self) } ?? "no answer")")
                }
                if looks { self.macKeys.look(key, then: then) }
                else { self.macKeys.press(key, with: key.isToggle ? nil : with, on: key.isToggle ? with.map { $0 == "on" } : nil, then: then) }
            }
        }
    }
    #endif
}
