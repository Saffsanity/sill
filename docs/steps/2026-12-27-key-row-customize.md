**Your own key row: pick the keys, their order and widths, and pin some, in a new page of Settings, Bar and Keys (2026-12-27, branch `key-row-customize` from #708 at b16e889ed with #753 at e3d17c25a merged in).**

Noah, 2026-12-27, of the mockup he tried on his phone: "Your mock-up for the key row you can touch is really good. Let's work on a draft
of it for a PR. .45 by 45 feels right under my thumb. I would ship all the presets, all the new keys, everything that you think is
feasible." And at 05:30: "you should have some sort of animation that shows that tapping an icon gives the option to scale it or
customize it. Since this is a large change, I think this and any other specifically menu related items should now reside in a new menu."

- **The row nobody changed is the row as it was**, in code as in pixels: `KeyRow.body` asks first for a layout of one's own
  (`KeyRowStore.layouts`), and without one runs every line it ran before. Sill's Own is "nothing saved", so Reset gives back that very
  code. The first change starts from the same keys at 45 points, so a phone's six or seven keys come a point or two narrower then.
- **The rule is the mockup's** (`KeyRowLayout.fit`, `start`, the edits), checked against the mockup's own answers, not against a
  reading of them: `Tests/checks/key-row-layout/mockup.json` was written by its logic.js. The mockup knew nothing of a key that comes
  and goes (Mic as the Mac's switch turns, a key the Mac cannot do): such a key keeps its place and is not drawn, takes nothing of the
  pin limit, and the editor says so. A Move goes past it.
- **Two layouts for a device, not four**: an iPhone only ever draws a phone's row, an iPad only the halves', the Duo both. So
  `Slot.phone` is the iPhone's or the Duo's outer screen's, `Slot.halves` the iPad's or the Duo's inner one's.
- **Nothing new on the wire.** A key sends `InputEvent.key` and `.text`, which the first public Mac decodes; Hidden Files and AirDrop open
  Finder first with `launchApp`; Save to Photos and Copy Text ask for a keyframe (kind 44, skipped by a Mac from before it:
  the key then says that nothing came) and do the rest on the device; no word or picture leaves it. A key only the Mac can
  do has `Need.mac(name)`; `KeyRowStore.macDoes` is empty until the draft that joins this with key-row-mac-keys fills it.
- **Four keys the mockup's list had as plain combinations wait for the Mac**: Fill Screen, Quick Note, Notification Center and Control
  Center are fn combinations, and a device has no fn to send: `KeyStrokes.flags(fromDevice:)` drops the bit, by design.
- **Dragging is iOS's own drag** (`onDrag`, `DropDelegate`): it lifts after a hold, scrolls at the edges and works across the fold. So
  the words say "Hold a key and drag it" where the mockup's page said "Drag".
- **The hint** (`KeyRowHint`) is drawn over the card and changes no layout; twice at each opening, about eleven seconds, until a key was
  tapped once (`Sill.keyRowTapped`).
- **Bar and Keys** (`SettingsMenus.Page.bar`) took: the Keys group's four switches of the row (from Keyboard and Dictation), Hide Thumbnails While
  Typing (the same), Hold to Show Window Controls (Touch and Trackpad), Hide Aa When It Can’t Be Used (Look), Start in Full Screen and
  Shake to Show Controls (Picture and Display). No key of a stored setting changed. docs/settings-pane-plan.md says what stayed and why.
- **Settings' switches in a row of one's own** (`rowSwitch`): Arrow Keys, Function Keys and Sound Key say whether the row has those keys,
  and put them in at the end or take them out.

**Where it meets other drafts**: #754 (Controls in the Crease) has its own strip and takes nothing from here: while it stands over
Laptop Keyboard this row is hidden, held keys let go (`stopOwn`). The three Settings drafts (#676, #680, #681) list settings by page: Bar and
Keys and its rows are to be added there. #760 changes Hide Aa's default, not its place. #711's languages have none of these words.
**With key-row-mac-keys (#763)**: its `MacKeyLink.offers` is what `KeyRowStore.macDoes` waits for. The third draft gives each `Need.mac` name its key there,
and a set-up for Shortcut and Open.
**Learned**: `KeyRow.key` drawing `ownKey`, which draws `key`, compiles file by file and fails with the rest of the app ("opaque return type … in terms of
itself"): type-check the files that hold each other's views together. A scroll view of one's own over Settings needs `SystemEdgeEffect`, or iOS 26's
edge effect blurs what is under the header.

**GitHub's full run failed one check, full-rate (2026-12-27)**: its text rules count every sheet, popover and transition in iOSClient/, and the editor
added three of each without counting them. None needed code: a key's choices (a popover), setting a key up (a sheet) and Copy Text (a sheet of the
row's) animate nothing of Sill's, and the hint and the editor's line of words take no touch at any time, so there is none to let go of. Tests/checks/
full-rate/rules.py counts them now and holds each to that with a rule of its own (42 of 42), and mutants.py has three more that those rules catch
(49 of 49, the text ones). The check is one this branch's own list of checks by name had left out: a new sheet, popover or `.transition` means full-rate.

**Outer, not Front (Noah, 2026-12-27, from his first trial on the Duo)**: "In Bar and Keys Duo Screen should read Outer and Inner not Front and
Inner". The picker says Outer | Inner, and the sentences that name the screen say "the outer screen" and "Use These Keys on the Outer Screen"
(KeyRowCopy; `Screen.outer`). The harness argument keeps its word (`-SillKeyRowEditor …,front`), as do the mockup's own answers (mockup.json, `front`),
which are his approved mockup's and are not edited. key-row-layout holds the three words by name.

**Two more from his trial (Noah, 2026-12-27)**: (1) "the duo outer screen showed only 3 spots for pins until i added one then it showed 4": an
empty Pinned drew at most three empty spots beside its hint (`min(…, said == nil && exact ? .max : 3)` in KeyRowEditor's pinnedZone), though the
count beside it said 4. It draws a spot for each key that can still be pinned now; rules.py holds that (20 rules) and a text mutant puts the cap
back. (2) "start in full screen should be in Picture and Display?": it and Shake to Show Controls are back on Picture and Display, where main has
them; this branch had moved both to Bar and Keys. Eight settings moved to Bar and Keys, not ten. settings-menus holds both pages' rows, the two
summaries and each row's page; its mutants C2, C6, C8, C9 are main's again, C13 was rewritten and C16 is new (NOT run here: Noah was testing).

**A tapped key says what it does (Noah, 2026-12-27)**: "I can't tell what the window key does", "What does the hide button do?". A cap is a
picture and one short word (Window, Hide), and the key's name and its line were only in More Keys and in what the editor says once after adding
it. The menu a tapped key shows in the editor is headed by its full name and that line now (KeyChoices: Next Window, "The next window of the same
app."). rules.py holds it (21 rules) with a text mutant. NOT built here or photographed: Noah was testing; GitHub's run builds it.

What was run, what was not, and Noah's steps are in the pull request's description (#762).
