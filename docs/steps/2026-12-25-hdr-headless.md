**HDR on a Mac with no screen: the display Sill makes for it is an HDR one when Color says HDR (2026-12-25, branch `hdr-headless` from `hdr` at f1e914a1f).**

Noah, 2026-12-25: "Why can't a Mac with no screen attached get HDR on the display". Nothing in macOS was the reason: the trial left it out ("its Desktop stays as it is,
without HDR"), as a default taken. It is the same private display as the Virtual Desktop, made in another place in the code, which never asked for HDR.

**Which display a device streams on a Mac with no working screen, and HDR there before this branch.** Pairing plays no part in either.

| What the device shows | The display | HDR until now | What decides it |
|---|---|---|---|
| the Desktop, Virtual Desktop off or on | Sill's own for a Mac with no screen | no | VirtualDesktopLife makes the Virtual Desktop only beside a working screen, so `ensureHeadlessDisplayIfNeeded` makes this one, without `hdr:` |
| the same, the Virtual Desktop in HDR already there as the last screen went | that same display, now the Mac's only one | yes | the display keeps what it was made with; only its role changes |
| a window, Virtual Display off | the window, on that display | as that display | `hdrShown(on:)` |
| a window, Virtual Display on | Sill's display for the window | as the display the window came from | `HDRPolicy.stageHDR` |
| the Desktop, "Make a display when this Mac has no screen" off | macOS's stand-in, 1920×1080 | no | macOS says it goes to 1.00 times white; it is not Sill's to change |

**Now**: that display is made as an HDR one, a reference one where macOS has that, by the very rule of the Virtual Desktop (`HDRPolicy.displayHDR`): Color on HDR, every connected device's
screen showing HDR, this Mac able. So the first, third and fourth rows stream in HDR. All else about it is as it was: when it is made (after the displays settled, never while a screen
is only asleep, at once as the lid closes), its size and rate, that it stays between connections, and when it goes.
- One that can't be made as an HDR display, or never comes up, is made again at once as the ordinary one, with a line: such a Mac never goes without.
- A device without HDR that joins: everyone gets SDR, the display stays, as with the Virtual Desktop.
- **Color changed while it is there.** To SDR: the picture is SDR at once, the display stays an HDR one. To HDR: this display is the Mac's only one and is never taken away for that, so the picture stays
  SDR until it is made again, and the log says so once (`HDRPolicy.noScreenLine`). With branch `hdr-color-switch`, another display takes its place instead, and this wait is gone: the few lines
  that join the two are ready and tried as text (next/hdr-after/MEET.patch in the handoff folder).

Verified: the two changed files of the host type-check; the checks `hdr` 233, `sill-displays` 100, `virtual-display-api` 333, `lid-lock` 96, `repo-rules` 13 of 13; every pattern of the mutants that is
in a changed file is there once. NOT verified: nothing was built, no display was made, no gate and no mutant was run. **UNTRIED on a Mac with no screen**, and no test here can stand for one: Noah's has two monitors.

Mutants to run: `hdr` D5 and D6; `sill-displays` H1 to H6. The gate: `Scripts/headless-check/live.py OUT hdr hdrlate` (new).

For somebody at a Mac with no screen (a Mac mini with no monitor, or a MacBook on power with its lid closed), macOS 15 or later, Apple silicon, about three minutes:
1. Sill for Mac: Settings, Displays, Color on HDR; Settings, Virtual Display, "Make a display when this Mac has no screen" on. Quit Sill and open it, so that it makes the display anew. Unplug the monitor, or close the lid.
2. Connect an iPhone and tap Desktop. Failure: no picture within about 5 seconds.
3. On it, play an HDR film in Safari or TV. The highlights shine brighter than a white page. Failure: grey or flat.
4. Sill's log has "HDR: Sill's display for this Mac, which has no screen, is an HDR display (id …), a reference display: macOS tells its apps there is room for 10.00 times white." Another number there is a failure.
5. Lock the Mac from the iPhone and unlock it again: the lock screen and its password field show as before.
6. Plug the monitor in, or open the lid: about 2 seconds later the iPhone shows that screen and Sill's display is gone.
