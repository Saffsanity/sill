**What Sill does with your microphone and camera, on the privacy page and in the App Store's notes (2026-12-28, branch `mic-privacy` from main at d46c44f).**
Noah asked for the defects named before the merge of Live Activities (#725) to be mended; one was that the privacy page said
nothing of the microphone. Worse, what it said of the camera was no longer true: "only to scan the pairing code", "Nothing the
camera sees is saved or sent", since Share Camera (#401).

- **Found and mended:** site/privacy.html (the short version, both lists of what travels, a section of its own, what each side
  keeps, the Mac's log, both lists of permissions, deleting), README.md's permissions, docs/app-store-metadata.md (App Privacy's
  reasons, which also said the camera reads codes alone, and lines for App Review's notes, guideline 2.5.14).
- **Read and true as they are:** both permission sentences (iOSClient/Info.plist), Sill for Mac's camera sentence (Scripts/make-app.sh),
  the privacy manifests (nothing collected, no tracking), the App Privacy answer (Data Not Collected: it all goes to the person's own
  Mac), the words beside every switch, SECURITY.md, the support page (names neither).
- **Each sentence was read in the code:** the switches off at launch (`MicrophoneSwitch`, `resetShareCameraAtLaunch`) and at another Mac
  (`SharedWith`); recording only while the Mac says `inUse`; the camera only in front (`CameraPolicy`); the microphone away only under
  its card (`LiveActivities.Board`); paired devices alone and never at a locked Mac (`CameraHostPolicy`, `MicrophonePolicy.Host`, `LockPolicy`);
  nothing written to a file on either side but a test host's.
- **The date** on the page is this branch's. The site is another repository: its copy goes live with the version that has these features,
  never before, since 0.7.0 has neither.
