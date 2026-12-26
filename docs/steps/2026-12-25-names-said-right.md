**Four places said a device's or this Mac's name wrong (2026-12-25, branch `names-said-right` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (Mac findings 2, 7, 10 and 13), all still in main and all from the names
work (docs/names-plan.md), which gave devices and Macs names of their own.

- The Mac's menu cut a device's chosen name at its first " (": "iPad (Noah)" and "iPad (work)" were both "iPad" in Send
  Files To, the files' lines, the camera's and the microphone's. Now a model description alone is cut ("iPad (iPad14,1)").
  Files went to the right device already (by its key).
- Return on a device's name in Settings › Devices with nothing typed counted as a rename, so the Mac kept that name when
  the device later changed its own. Now it changes nothing.
- A new Name for this Mac said for about a second that another device on the network uses it. Now only a number that
  Bonjour added ("Kitchen (2)") says so.
- `Sill --pair-code` told the person to tap the computer's name; now the name devices list (Settings › General's Name).

Words: no sentence changed; the names in them are right.

Verified: `names` and `terminal-pairing` with their new rows, `listener-retry`, `direct-rest`; the six changed files
type-checked with their modules. Not verified: the new mutants (listed, patterns found once each; heavy work waited for
Noah's test), the menu in a preview, the command in a terminal.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; the 12 new and changed mutants of `names`:
eleven caught, one missed (a chosen name with a number inside its parentheses, cut). "iPad (room14)" in the check catches it:
12 of 12.
