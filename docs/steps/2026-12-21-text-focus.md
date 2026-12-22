**Keyboard for Text Fields, and a switch for the keyboard that comes up with Apps (2026-12-21, branch `text-focus` from `test-build-071` at 2eb9748, pull request #500 merged in).**

Noah, 2026-12-21: "Also can we have an agent work on the request to automatically invoke the iOS keyboard when a text field
is engaged on the Mac? And can we make the keyboard envoke on app button press a toggle?" The request is issues #310
(kevin850209) and #470 (alexfoxtm). The Mac's half began as #500 (jeremiahAI), whose commits are in this branch and whose
own notes are in 2026-12-09-text-focus.md: kind 64, the hello's `textFocus`, the watcher and its first rules.

**What it does.** Tap a text field on the Mac and the device's keyboard comes up by itself; it goes away when the cursor
leaves the field. On a screen on its side the picture moves up so the field shows over the keyboard. Settings › Keyboard
and Dictation has Keyboard for Text Fields and, under Keys, Keyboard When Apps Opens, both off unless turned on.

**The wire** (docs/COMPATIBILITY.md): #500's message says when the state changes, so a tap in a field that has the cursor
already (a note, a chat's text box, Terminal: most taps) says nothing. The Mac now also says `tap`, to the device that
clicked alone, at every click in the field with the cursor. The device's switch off sends `{"stop":true}`: the Mac then looks
at no field while no device wants it. The window list's `textFocus` 1 says a host does both.

**The Mac.**
- `TextFocusPolicy` (pure): which elements take text, whether a click was in one, `TextFocusTracker` (what is said to whom).
  A click is looked at 0.08 s to 1.7 s after it, and at each focus notification between; the last look decides.
- The looks left the main actor (`TextFocusReader`, a queue of its own): #500 asked there, up to 1.25 s for an app that
  hangs, while every device's input waits for the same actor.
- What Accessibility says of real fields was read on macOS 27.3 with a fixture (an app of the prohibited policy, its window at
  -20000, never key; AppKit's fields and a WKWebView), roles and flags only; the table is in Tests/checks/text-focus. A field
  that takes text has a settable value. `AXEditable`, which #500 also asked for, does not exist in AppKit, WebKit or
  Chromium. An editable page (Mail's message, design mode) is an AXWebArea with a settable value.
- Terminal's text says its value cannot be set (`-[TTView ttaxIsValueAttributeMutable]` returns 0, read in its code), as a
  read-only text's does: terminals are known by their bundle identifiers.
- Spotlight has the keyboard while another app is in front, so the Desktop's focus is the system-wide element's: it asks the
  process with the key focus (`_copyFocusedApplication`, CPSGetKeyFocusProcess, read in HIServices).
- Apps built on a browser: current Chromium and Electron turn a page's accessibility on when asked the role of the page's
  view (`-[RenderWidgetHostViewCocoa accessibilityRole]`, mode 0x203: read in the frameworks of Chrome 159, Edge 159, Brave
  143, and the Electrons 43 to 45 of Visual Studio Code, 1Password, Discord and Claude). The look at a click asks what lies
  under it, which is that view, and its role: no page is woken that was not tapped. `AXManualAccessibility`, the attribute
  issue #310 and #500 name, is not set: it puts such an app in its screen reader mode, and Visual Studio Code then says
  "Screen reader usage detected"; only Electrons without the ordinary way (18 has none) would need it.
- An app that names no element at all goes by the Mac's own text cursor under the click, at the last look: old Electrons,
  editors that draw their own text. A code editor's hidden text area goes by it too.
- `Text focus: a tap on text that says it takes none (AXTextArea)` in the log is a page or a text one only reads, or an app
  whose field the rules do not know: then its role says what to add.

**No switch on the Mac.** Nothing of the Mac's changes for it: no app is put in another mode, a page is asked what any
assistive app asks, no text is read, no new permission is needed (Accessibility, which Sill has for input), and the
device's switch stops the looking too.

**The device.** `TextFieldKeyboard` (pure) is the rule: up only for the Mac's `tap`, or as Spotlight is opened from here;
never with a hardware keyboard, anything open over the stream, or Full Screen; away 0.4 s after the cursor left, only a
keyboard the rule brought up; put away by hand it stays away until the next tap in a field. `TextFieldKeyboardLink` is its
glue on the InputOverlayProxy, which says of every change who made it (the rule, the person, or Settings, the tour and Full
Screen putting it aside). `TextFieldLift` and `TextFieldInView` move the picture on its side. `ownKeyboard` in the
rule's situation is for #403's keyboard, and `fullScreen` for #528's swipe: each is one word to change there.

**The switches' defaults (Noah, 2026-12-22: "Both off by default").** Both were on until then. Keyboard for Text Fields off:
the Mac is told to stop as soon as its window list says it reads that, so it looks at no field unless a device wants it.
Keyboard When Apps Opens off changes what 0.7.0 and the test build do: Apps opens its list without the keyboard. Only a value
that was never stored reads as the default, so a choice made in a test build stays.

**One `AppsKeyboard` with branch fix-071-keys-2 (#582), which has the same switch.** The type, its check and mutants, the row
(first in Keys, after Arrow Keys), `AppDrawer.searchesOnOpen` and the documents' lines are that branch's, letter for letter
and in the same places, so either branch may land first. This branch adds one thing where the list opens: a keyboard that
came up by itself for a text field goes to the search box, or goes.

**Defaults taken, for Noah to confirm.** Spotlight's button brings the keyboard up; none in Full
Screen; a button that opens a field (New Note) brings up none, only a tap in the field does; the picture moves up on its
side; with a hardware keyboard the Apps list is ready to type in whatever its switch says, since no keyboard comes up for it.

**Verified (2026-12-21).** The checks: text-focus 261 with 48 mutants, text-field-keyboard 131 with 53, compatibility with
17 for kind 64, settings-menus 371 (36 of its mutants run again), lock-policy (22 run again). The loopback gate
(`Scripts/focus-check/live.py`), 23 of 23: one made-up app, four clients; the tap reaches its client 0.06 to 0.3 s after the
click, a tap in the field that has the cursor too; one that never said it takes the kind gets nothing; one whose switch is
off gets nothing until it is on; nothing while the Mac is locked. `swift build -c release` and the iOS app for the
simulator. 27 photos on the agents' Duo (`Scripts/harness-photos/text-fields-duo.cases`): both rows on the cover, open
flat, on its side, in large type, off, and dimmed for an older Mac; the keyboard for a tap, for Spotlight and with Apps,
and none for a field the app moves to, with the switch off, after the hand, in Full Screen and with a hardware keyboard.

**Verified (2026-12-22, both off).** text-field-keyboard 108 with 49 mutants, hardware-keyboard 82 with the Apps switch's 8,
settings-menus 366 with the row's 4; the app's sources typechecked. The photos of 2026-12-21 show both on, the Apps row second on
the page; the cases now turn a switch on where they show it at work.

**Found on the way.** The touch rig (Tests/touchrig) no longer compiled in the test build: it lacked PenStrokes.swift and the
video rectangle's `screenScale`. It compiles again. The agents' simulator had seen a hardware keyboard, so iOS there kept every software keyboard off the
screen and photos showed the button lit over none: harness-photos.sh now tells it otherwise when a case has
`-SillHardwareKeyboard 0`.

**Untested, for Noah.** Everything on a real Mac's screen and a real device (the pull request's steps): real apps' fields,
Spotlight's panel, a page in Chrome or in an app built on a browser waking its accessibility at the first tap.
