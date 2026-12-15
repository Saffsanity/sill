**What the support mail taught, as troubleshooting steps on the support page and in the docs (2026-12-15, branch
`support-notes` from main at 0280a4c).** Noah, 2026-12-15: "If anything is learned from emails please pass along to
repo when relevant, i.e. troubleshooting steps." From the mail of 2026-12-07 to 12-15 and the issues of the same week
(#502, #515). People who wrote are private: nothing here points at them.

## What it adds

- `site/support.html` (the same page goes to Saffsanity/sill-site on its own branch `support-notes`):
  - "Which Mac, iPhone and iPad Sill works with": macOS 14, iOS/iPadOS 17 (the deployment target, 17.0), Macs only.
  - "The picture stops until you reopen Sill": update to 0.7.0, which restarts a capture macOS stopped
    (`CaptureRestart`, docs/steps/2026-11-29-capture-restart.md); the menu's "isn't answering" words quoted from it.
  - "Your Mac isn't listed": a home router's AP isolation keeps devices apart, as a guest network does.
  - Pairing: a Mac with no monitor opens its code window on a screen nobody sees (`WindowPlacement.showInFront`);
    a USB cable pairs with no code, or Screen Sharing with the switch on.
  - "Typing on your Mac with your voice": tap the field, Keyboard, the keyboard's microphone; "new line" presses
    Return (`TextComposition.fence`; issue #437 may change that in 0.8, and then this line goes).
  - "The picture takes half of your iPad held upright" (`DuoPosture.portraitSplit`, `.inferred`: half and half):
    on its side, or Full Screen.
  - "The picture stutters or lags": Up to 60 fps and Standard ask least of the Mac (the menu's Frame Rate and
    Resolution, Settings › Streaming).
- docs/DEVELOPMENT.md, Troubleshooting: one item for AP isolation, one for the capture that 0.7.0 restarts.

## Left out

- The second copy of an app streaming blank with Virtual Display on (#331, PR #350): a fix is planned.
- Tailscale on cellular and the app closing on cellular: causes not known.
- A MacBook with its lid closed going to sleep (#517): 0.7.1 changes it.
- Running the iPad app on a Mac to control another Mac (#129): whether the App Store offers it is not settled.

## Verified

Every claim read against main 0280a4c's code or step files, named above. No build: HTML and Markdown only.
`Tests/checks/run-all.sh repo-rules`. The page not looked at in a browser beyond its markup.
