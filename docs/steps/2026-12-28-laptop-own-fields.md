**Sill's own text fields are typed on Laptop Keyboard, never with iOS's keyboard on top of it (2026-12-28, branch `laptop-own-fields` from `wave-5-check` at 3672f8d0e, as #597, #754, #755 and #770 were not in main yet).**
Noah, 2026-12-28, on his iPhone Duo: "when I open that apps button and I go to type in laptop mode, it pulls up the system keyboard instead of using the laptop
mode keyboard. So it looks pretty dumb because you have two keyboards on the screen overlaid. So if laptop mode is enabled and the keyboard is shown, then use
the laptop mode keyboard. If the keyboard's not shown but laptop mode is enabled, then show the laptop keyboard. Obviously, if laptop mode is not enabled,
everything should work as it usually does."

**How.** A field that gets the cursor where Laptop Keyboard is the keyboard (`LaptopKeyboard.Situation.takesPlace`, asked and not said again) has an empty input view, so iOS
draws nothing, as Sill's own input view does while a hardware keyboard is held. The keys stand in a small window of their own, just where they are over the stream, and
go through UIKit's text calls into the field. A window, because the fields are in four kinds of places: over the stream (the Apps list, whose dim lies over the stream's
own keys), in Settings, which covers the lower half, in a sheet (a key's set-up) and in alerts. It can never become the key window, or the field would lose the cursor.
Making the keyboard itself the field's input view was the other way; iOS 27.1 reports every keyboard in the laptop pose as the whole lower page wherever it is
(InputOverlay.swift, KeyboardFrameMonitor), so where it would have put one of ours was a guess.

**The fields**, all of them (`Tests/checks/own-field-keys` counts them, so a new one cannot be forgotten):

| Field | Where |
|---|---|
| Apps' search | StreamScreen.swift, `AppDrawer.searchField` |
| Settings' search, and Add a Favorite's | SettingsSearchView.swift, `SettingsSearchField` |
| This device's name | HostSettingsPanel.swift, `NameRow` |
| Add a Mac's address and code, a pairing's code over the stream, Add an Address | AddMacCard.swift, `PairingField` |
| A key's set-up: its key, a place, a snippet, the name on it, finding a shortcut or an app | KeyRowEditor.swift, `KeyRowSetUp` (five) |
| New Group, Rename | ContentView.swift, two alerts |
| The Mac's password for Unlock | UnlockChip.swift, an alert |

iOS's own pages (Files, Photos) are not Sill's: they bring iOS's keyboard, over a sheet that covers the stream.

**The picks.** iOS's keyboard for one field: the same hold on the Keyboard key as over the stream, for that field until it is left; Sill's makes way under it. The other way was
a button beside each field. A code takes the number row's digits with or without shift, whatever the Mac's layout. The password is typed on Laptop Keyboard too, as the Mac's lock
screen is, but no cap lights up; the other way is iOS's own keyboard there, which offers a saved password by itself. Swipe to Type is off in these fields.

**What makes way.** The Apps list opens over the picture whenever the keys are up or its field has the cursor (with Controls in the Crease off it hung over the keys). Settings' rows and
a sheet's end above the keys; an alert goes up, as iOS moves one for its own keyboard alone.

Battery: nothing runs at rest; a timer only while a delete or an arrow is held.

**On an iPad held upright (#780), settled in the test tree test-all-1227i:** `ownFieldScreen` and `ConnectFields` ask `LaptopScreen.place` for the bend, the one the
stream's own keys stand under, and `OwnField.Place` has those keys' height, so a field's keys lie exactly over the stream's. The note on a test build's Trials page (#795) is
the thirteenth field.

Checks: `own-field-keys` (new); `settings-favorites` brought up to date. Photos: `Scripts/harness-photos/own-fields-duo.cases`.
