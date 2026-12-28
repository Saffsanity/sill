**The setup's Desktop page and its way to the Mac (2026-12-26, branch `first-run-desktop`, pull request #726, stacked on `first-run`, #724).**
Noah, 2026-12-26: "Anything we set up on the phone should be applied to the Mac"; "Virtual desktop should be the default option and on the
top selected"; "A second Mac you pair later should get the same choices if nobody chose there"; "The one notice is right when a Mac
keeps its own choice." docs/first-run-setup-plan.md, "The desktop, on its way to the Mac".

- **Built:** `SetupCarry` (pure, both sides' rules), kind 16's `unchosen` and kind 17's `firstSetup` (both optional, no new kind),
  Sill for Mac's saying what nobody chose, `StreamClient+Setup` on the device, the notice (`SetupKeptCard`); the Desktop page shown.
- **Two traps, both held by a check:** Sill for Mac saves a setting only when it changes, so a first "off" would leave no mark and the
  next new device would turn it on: an answer taken is always written. And `object(forKey:)` answers for registered defaults and launch
  arguments: what nobody chose is read from what the app itself saved.
- **The Virtual Desktop first:** today the Desktop button begins with it only on a device whose Start on the Virtual Desktop is on, which
  is off by default (it is on on Noah's devices). So the setup's Continue turns that on for this device; its default stays off for all others.
- **A Mac that already ran Sill where nobody ever chose** takes a new device's answer too; no update changes such a Mac by itself.
- **Checked:** `Tests/checks/setup-carry` (new, with its mutants), `setup`, `compatibility`, `home-records`, `ledger`, `away-quality`.
- **Not run here, for lack of a quiet Mac:** the release build and the gate `Scripts/desktop-check/setup.py` (never run), the compiled mutants,
  the photos. Nothing was tried between a real iPhone and a real Mac: Noah's.

Photographed for the first time on 2026-12-26 (d58b5a16e: the iPhone and the Duo's cover): the page and the walk as the mockup. The notice
that a Mac kept its own let the trackpad's words shine through it, faintly (its card was 95 percent opaque). It is opaque now.
