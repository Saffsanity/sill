**A window an app's helper draws is named and drawn as that app: Steam, not "Steam Helper" (2026-12-25, branch `helper-app-name` from main at 6f4f3c6).**

Noah, 2026-12-25: "in the app switcher, for some reason, the Steam icon doesn't show. And it's called Steam Helper, I think."

- **The cause.** ScreenCaptureKit names the process that owns a window. Steam's windows belong to
  `…/Steam.AppBundle/Steam/Contents/Frameworks/Steam Helper.app` (com.valvesoftware.steam.helper, an agent, no icon file), and
  the list sent the owner's name, bundle ID and icon.
- **The rule** (`ShownApp.identity`): a process with no place in the Dock whose bundle lies inside an application's is listed as
  the nearest such application. A regular app inside another's bundle stays itself (Simulator, Docker Desktop), and so does a
  helper inside macOS's own interface (the Dock's), whose windows are no app's. Read once for each process and again when what
  it goes by changes. Two fields of the window list say another app; nothing is new on the wire, and every device out there
  shows the difference.
- **The icon** (`announceIconIfNeeded`): the enclosing app's. Steam runs from a directory called "Steam", for which macOS draws
  a folder, so a directory with no ".app" takes the icon of the copy macOS or the Apps list knows.
- **"Steam showed no window within 30 s"** (three times that day) had two causes. The window waited for was looked for under
  Steam's bundle ID and in Steam's process alone; now also in each process a window listed as Steam belongs to
  (`WindowCatalog.processes(of:own:)`: Open Apps on the Virtual Desktop, Bring Windows to the Desktop, back from the Dock). And
  Steam, asked for a window as its Dock icon would, was opened by the directory it runs from: "The application “Steam” could not
  be launched because it is corrupt." It is opened by a copy called "….app" now (`ShownApp.opens`).
- **Two processes, one bundle ID.** While a game runs, Steam's overlay is a second process with Steam's own identifier, an agent.
  Every pick took the first of the two; `WindowCatalog.running` takes the one with a place in the Dock.
- An app opened hidden whose window a helper draws: the helper's window is brought, then the app shows too
  (`showOpened`), or it would have stayed hidden.
- Kept: Sill.log's lines about a window name the process that owns it ("Selecting window … Steam Helper"), with one line
  a helper that says what its windows are listed as; the capture, the sound and the menus go by the process, as before.
- **Added by a review, 2026-12-26: two places where a helper still counted as itself.** The Apps list's Last Used notes the app that
  comes to the front, and only one with a place in the Dock: with Steam's window in front that is Steam Helper, so Steam stayed as old as
  its last own moment (`AppDatesHub.watch`). Now it is the app the helper draws for (`ShownApp.used`). And the name with a window's menus
  (VoiceOver's "… menus", an iPad's menu bar, the note that an app does not answer) was the process's (`menuTarget`). Four mutants.
