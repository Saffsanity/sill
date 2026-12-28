// Pure standalone check for iOSClient/TrackpadHapticPolicy.swift:
//
//   Tests/checks/trackpad-haptics/run.sh
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0

func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "ok" : "FAIL") \(what)")
    if !ok { failures += 1 }
}

func eq<T: Equatable>(_ a: T, _ b: T, _ what: String) {
    check(a == b, "\(what): \(a)" + (a == b ? "" : " (want \(b))"))
}

func approx(_ a: Double, _ b: Double, tol: Double = 1e-9, _ what: String) {
    check(abs(a - b) <= tol, "\(what): \(a)" + (abs(a - b) <= tol ? "" : " (want \(b))"))
}

// MARK: - Keys & stored defaults

eq(TrackpadHapticPolicy.enabledKey, "Sill.trackpadHaptics", "enabledKey")
eq(TrackpadHapticPolicy.strengthKey, "Sill.trackpadHapticStrength", "strengthKey")

eq(TrackpadHapticPolicy.enabled(stored: nil), true, "enabled(stored: nil) defaults true")
eq(TrackpadHapticPolicy.enabled(stored: true), true, "enabled(stored: true)")
eq(TrackpadHapticPolicy.enabled(stored: false), false, "enabled(stored: false)")
// A launch argument (`-Sill.trackpadHaptics 0`) is a string, read as the Settings switch reads it.
for (text, on) in [("0", false), ("NO", false), ("false", false), ("1", true), ("YES", true), ("true", true)] {
    eq(TrackpadHapticPolicy.enabled(stored: text), on, "enabled(stored: \"\(text)\")")
}
eq(TrackpadHapticPolicy.enabled(stored: Data()), true, "enabled(stored: neither) defaults true")

eq(TrackpadHapticPolicy.Strength.stored(nil), .medium, "Strength.stored(nil) defaults medium")
eq(TrackpadHapticPolicy.Strength.stored(""), .medium, "Strength.stored(empty) defaults medium")
eq(TrackpadHapticPolicy.Strength.stored("heavy"), .medium, "Strength.stored(unknown) defaults medium")
eq(TrackpadHapticPolicy.Strength.stored("light"), .light, "Strength.stored(light)")
eq(TrackpadHapticPolicy.Strength.stored("medium"), .medium, "Strength.stored(medium)")
eq(TrackpadHapticPolicy.Strength.stored("firm"), .firm, "Strength.stored(firm)")

// MARK: - Strength metadata

eq(TrackpadHapticPolicy.Strength.allCases, [.light, .medium, .firm], "Strength.allCases order")
eq(TrackpadHapticPolicy.Strength.light.label, "Light", "light label")
eq(TrackpadHapticPolicy.Strength.medium.label, "Medium", "medium label")
eq(TrackpadHapticPolicy.Strength.firm.label, "Firm", "firm label")
approx(TrackpadHapticPolicy.Strength.light.scale, 0.70, "light scale")
approx(TrackpadHapticPolicy.Strength.medium.scale, 1.0, "medium scale")
approx(TrackpadHapticPolicy.Strength.firm.scale, 1.25, "firm scale")

// MARK: - Intensity clamping

approx(TrackpadHapticPolicy.clamp(-0.5), 0.1, "clamp negative -> 0.1")
approx(TrackpadHapticPolicy.clamp(0.0), 0.1, "clamp 0.0 -> 0.1")
approx(TrackpadHapticPolicy.clamp(0.09), 0.1, "clamp 0.09 -> 0.1")
approx(TrackpadHapticPolicy.clamp(0.5), 0.5, "clamp 0.5 -> 0.5")
approx(TrackpadHapticPolicy.clamp(1.0), 1.0, "clamp 1.0 -> 1.0")
approx(TrackpadHapticPolicy.clamp(1.25), 1.0, "clamp 1.25 -> 1.0")
approx(TrackpadHapticPolicy.Feedback(style: .rigid, intensity: 0.01).intensity, 0.1, "Feedback init clamps low")
approx(TrackpadHapticPolicy.Feedback(style: .rigid, intensity: 2.0).intensity, 1.0, "Feedback init clamps high")

// MARK: - Disabled returns nil for every Event x Strength

for event in TrackpadHapticPolicy.Event.allCases {
    for strength in TrackpadHapticPolicy.Strength.allCases {
        check(
            TrackpadHapticPolicy.feedback(for: event, enabled: false, strength: strength) == nil,
            "disabled \(event) @ \(strength) -> nil"
        )
    }
}

// MARK: - Every Event x Strength mapping

let expectedBase: [(TrackpadHapticPolicy.Event, TrackpadHapticPolicy.GeneratorStyle, Double)] = [
    (.leftClick, .heavy, 1.00),
    (.rightClick, .rigid, 0.95),
    (.dragEngage, .heavy, 1.00),
    (.dragRelease, .rigid, 0.85),
    (.gestureCommit, .heavy, 0.95),
    (.keyTap, .rigid, 0.80),
    (.modifierLock, .heavy, 1.00),
]

eq(expectedBase.count, TrackpadHapticPolicy.Event.allCases.count, "all Event cases covered")

for (event, expectedStyle, baseIntensity) in expectedBase {
    for strength in TrackpadHapticPolicy.Strength.allCases {
        guard let fb = TrackpadHapticPolicy.feedback(for: event, enabled: true, strength: strength) else {
            check(false, "enabled \(event) @ \(strength) returned nil")
            continue
        }
        eq(fb.style, expectedStyle, "\(event) @ \(strength) style")
        let expectedIntensity = min(1.0, max(0.1, baseIntensity * strength.scale))
        approx(fb.intensity, expectedIntensity, "\(event) @ \(strength) intensity")
        check(
            fb.intensity >= 0.1 && fb.intensity <= 1.0,
            "\(event) @ \(strength) intensity within 0.1...1.0"
        )
    }
}

// Verify firm clamping explicitly on high-base events
if let leftFirm = TrackpadHapticPolicy.feedback(for: .leftClick, enabled: true, strength: .firm) {
    approx(leftFirm.intensity, 1.0, "leftClick @ firm clamps to 1.0")
}
if let dragFirm = TrackpadHapticPolicy.feedback(for: .dragEngage, enabled: true, strength: .firm) {
    approx(dragFirm.intensity, 1.0, "dragEngage @ firm clamps to 1.0")
}

// MARK: - leftClick != rightClick distinction

for strength in TrackpadHapticPolicy.Strength.allCases {
    let left = TrackpadHapticPolicy.feedback(for: .leftClick, enabled: true, strength: strength)
    let right = TrackpadHapticPolicy.feedback(for: .rightClick, enabled: true, strength: strength)
    check(left != nil && right != nil, "left & right non-nil @ \(strength)")
    check(left != right, "leftClick != rightClick @ \(strength)")
    check(left?.style != right?.style, "leftClick style != rightClick style @ \(strength)")
    // `style` is the UIKit fallback's alone: what Core Haptics plays differs too.
    check(left?.sharpness != right?.sharpness && left?.secondPulseDelay != right?.secondPulseDelay,
          "leftClick's sharpness and second pulse != rightClick's @ \(strength)")
}

// MARK: - Firm's extra thump: a button going down, never what is meant to be softer

for event in TrackpadHapticPolicy.Event.allCases {
    for strength in TrackpadHapticPolicy.Strength.allCases {
        let reinforced = TrackpadHapticPolicy.feedback(for: event, enabled: true, strength: strength)?.reinforced
        eq(reinforced, strength == .firm && [.leftClick, .rightClick, .dragEngage].contains(event),
           "\(event) @ \(strength) reinforced")
    }
}

// MARK: - Copy strings non-empty

check(!TrackpadHapticPolicy.Copy.sectionTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Copy.sectionTitle non-empty")
check(!TrackpadHapticPolicy.Copy.toggleTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Copy.toggleTitle non-empty")
check(!TrackpadHapticPolicy.Copy.strengthTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Copy.strengthTitle non-empty")
check(!TrackpadHapticPolicy.Copy.footnote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Copy.footnote non-empty")

print("Summary: \(failures == 0 ? "PASS" : "FAIL (\(failures) failures)")")
exit(failures == 0 ? 0 : 1)
