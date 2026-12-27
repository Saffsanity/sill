// What macOS's Game Controller framework hands an app of the controllers it knows: each as it comes and goes, each button
// down and up under macOS's own name, and the sticks at most twice a second, with the clock. The other listener beside it
// is sdl-listen.c, for Steam's library. docs/game-controller-plan.md §3c.
//
//   swift Scripts/pad-check/gc-listen.swift [SECONDS]      600 unless given; Control-C ends it
//
// It only listens: it makes no controller, presses nothing, opens no window and needs no permission. Home never comes: macOS keeps it.
import Foundation
import GameController

setvbuf(stdout, nil, _IOLBF, 0)
GCController.shouldMonitorBackgroundEvents = true
let clock = DateFormatter()
clock.dateFormat = "HH:mm:ss.SSS"
func say(_ what: String) { print(clock.string(from: Date()) + " macOS: " + what) }

var known: Set<ObjectIdentifier> = []
func listen(_ c: GCController) {
    guard known.insert(ObjectIdentifier(c)).inserted else { return }
    let input = c.physicalInputProfile
    say("CONNECTED \(c.vendorName ?? "?") (\(c.productCategory)), \(input.buttons.count) buttons")
    for (name, button) in input.buttons {
        button.pressedChangedHandler = { _, _, down in say("\(name) \(down ? "down" : "up")") }
    }
    for (name, stick) in input.dpads where name.contains("Thumbstick") {
        var last = Date.distantPast
        stick.valueChangedHandler = { _, x, y in
            guard Date().timeIntervalSince(last) > 0.5 || (x == 0 && y == 0) else { return }
            last = Date()
            say(String(format: "%@ %.2f %.2f", name, x, y))
        }
    }
}
let center = NotificationCenter.default
center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { note in
    if let c = note.object as? GCController { listen(c) }
}
center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { note in
    guard let c = note.object as? GCController else { return }
    known.remove(ObjectIdentifier(c))
    say("DISCONNECTED \(c.vendorName ?? "?")")
}
GCController.controllers().forEach(listen)
say("listening")
RunLoop.main.run(until: Date().addingTimeInterval(CommandLine.arguments.dropFirst().first.flatMap(Double.init) ?? 600))
say("end")
