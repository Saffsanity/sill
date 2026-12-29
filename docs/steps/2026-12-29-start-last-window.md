**Start on the Last Window: connecting goes back to the window that was watched (2026-12-29, branch `start-last-window` from main at 4bb0e6e5).**
Issue #510 (jsruinedmylife): coming back to Sill always showed the Desktop, and the one window used had to be picked again.
A dropped connection that came back did the same (part of what #346 told).

- **What:** a switch, Start on the Last Window, off unless turned on, in Settings › Connection and Security. This device's
  own, never sent; nothing on the wire. It acts on every new connection to a saved Mac, the reconnect's too.
- **How:** a quick launch for Last Window (the widgets', `QuickOpenPolicy`), begun at the connection's first window list
  (`startOnLastWindow`). So the window is found by its app and title, else the app's first; gone, the Desktop stays; a
  locked Mac is waited for, up to a minute; the person's own tap, key or scroll ends it. The Desktop shows for a moment
  first, as it does for the widgets: a request before something streams would race the device's own.
- **Never another device's stream:** only when nothing streams at that first list.
- **The Desktop chosen last stays the Desktop.** The memory held only windows, so a drop on the Desktop would have opened an
  old one. `Memory.onDesktop` keeps the person's last choice (`StreamClient.chose`): the Desktop by its button, a pick or a
  widget; a window or an app by a pick, a launch or being brought to the Desktop. Optional, so a memory from before reads,
  and counts as a window. The first version read it off what streamed, and the review found the switch then did nothing for
  most people: with Bring Windows to the Desktop on (the default) the Desktop streams whatever window is picked, and a Mac
  that locks makes it stream too.
- **With Bring Windows to the Desktop on**, going back to the window brings it to the Desktop, as tapping it does.
- **No row** in a build without the App Group, which remembers nothing (`QuickOpen.file` nil).
- **Not done:** the issue's second wish, the zoom level kept too.
- **Verified:** `quick-open`, `settings-menus`, `settings-favorites`, `wire-registry`, `localization`; the iOS app builds.
- **Untested, for a device:** all of it live: leave and come back, a dropped connection, the window closed meanwhile, a locked
  Mac, a second device already streaming, and with Start on the Virtual Desktop on as well. The new words are English in every
  language until someone translates them.
