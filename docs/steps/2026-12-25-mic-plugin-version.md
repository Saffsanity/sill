**A new Sill offers an update of Sill Microphone only when Sill Microphone changed (2026-12-25, branch `mic-plugin-version` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (Mac finding 6), still in main: make-app.sh gave the audio plug-in the
app's build number, so after every update of Sill, nightlies too, Settings said "Sill Microphone works, and an update for
this version of Sill is ready." with a button that asks for an administrator's password and restarts the Mac's sound, for
the same plug-in. To be right before the first public build that has it: later copies must number above what is installed.

- The plug-in's CFBundleVersion is its own, in `Sources/SillMicrophone/Info.plist`; make-app.sh no longer sets it (its
  short version stays the app's, for a person who looks; nothing compares it).
- `Tests/checks/mic-setup/versions.txt` keeps each number with the SHA-256 of what the plug-in was. The check fails when
  the plug-in changes under the same number, or the number changes for the same plug-in, and says the line to add.
- The numbers begin at 10000: the copies installed so far have the app's build numbers (its commits, 3,258 today), and a
  lower number here would never be offered over them. So a Mac with a copy from before is offered one more update, once.

Verified: `mic-setup`, with the five new changes of the files each caught (the check's own binary run where make-app.sh,
the plug-in's code, its Info.plist or the table is changed); PlistBuddy on a copy of the Info.plist leaves 10000 there.
Not verified: a Sill.app made by the changed make-app.sh (no builds while Noah tests), the update offered once on a Mac.
