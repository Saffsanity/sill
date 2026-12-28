**The privacy page for 0.8: the microphone, the camera, Face ID and the Mac's saved password, and what else the version sends or keeps (2026-12-28, branch `mic-privacy` from main at d46c44f, #783).**
Noah asked for the defects named before the merge of Live Activities (#725) to be mended; one was that the privacy page said
nothing of the microphone. Worse, what it said of the camera was no longer true: "only to scan the pairing code", "Nothing the
camera sees is saved or sent", since Share Camera (#401).

- **Found and mended:** site/privacy.html (the short version, both lists of what travels, a section of its own, what each side
  keeps, the Mac's log, both lists of permissions, deleting), README.md's permissions. App Privacy's reasons and the lines for App
  Review are in the App Store texts' own draft (#647), so that two drafts don't change docs/app-store-metadata.md at once.
- **Read and true as they are:** both permission sentences (iOSClient/Info.plist), Sill for Mac's camera sentence (Scripts/make-app.sh),
  the privacy manifests (nothing collected, no tracking), the App Privacy answer (Data Not Collected: it all goes to the person's own
  Mac), the words beside every switch, SECURITY.md, the support page (names neither).
- **Each sentence was read in the code:** the switches off at launch (`MicrophoneSwitch`, `resetShareCameraAtLaunch`) and at another Mac
  (`SharedWith`); recording only while the Mac says `inUse`; the camera only in front (`CameraPolicy`); the microphone away only under
  its card (`LiveActivities.Board`); paired devices alone and never at a locked Mac (`CameraHostPolicy`, `MicrophonePolicy.Host`, `LockPolicy`);
  nothing written to a file on either side but a test host's.
- **The date** on the page is this branch's. The site is another repository: its copy goes live with the version that has these features,
  never before, since 0.7.0 has neither.

**Face ID, the Mac's password and the rest (the same day, for the release rehearsal's blocker, #792).** The page said nothing of Face ID or
of the password Unlock keeps. The words come from the site's own draft (sill-site #7), said again without version numbers and read
against the code at wave-5-check 3672f8d0e:

- **Unlock** has a section of its own: off in both apps until turned on (`HostConfig.unlockByDevices`, `UnlockPolicy`); the password in the
  device's keychain behind `.biometryCurrentSet`, `WhenPasscodeSetThisDeviceOnly`, not synchronizable (`UnlockPasswordStore`); sent as kind 51
  after a tap and the check, only to the saved Mac by its proven key, only while it says it is locked; typed and not kept
  (`StreamCoordinator`, `UnlockTyping`), never logged; deleted by the switch, by Forget (`StreamClient+Remote`), and when the biometry changed.
- **Also new on the page:** files from the Mac and the Sill Folder, controllers, text fields (yes or no, and whether a password field), app dates,
  the Mac's kind and battery, keys the Mac does itself (a Shortcut key's list of names), Stats for Nerds and Connection Test, how Sill last
  closed (one line in a paired Mac's log), the widgets' shelf and the icon's menu, a Live Activity's names on the Lock Screen, the
  sealed Ethernet address, the add-only Photos permission, the three folders macOS asks about.
- **The Tip Jar** (#759) has a sentence and a short section, each between `<!-- Tip Jar: …` and `<!-- /Tip Jar -->`: take both out if the version goes
  without it. The words are the ones written with the Tip Jar's plan.
- **Pairing over the cable** still says a device pairs by itself: true on main, changed by the draft that makes the Mac ask (#772), which edits
  those lines itself. The draft that keeps the Mac's sound on in a call (#782) edits its own line too.
