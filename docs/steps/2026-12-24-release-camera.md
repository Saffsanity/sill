**Releases and nightlies carry Sill Camera, and none ships with a part missing (2026-12-24, branch `release-camera` from main at c325b0c).**

Noah, 2026-12-24: "Fix GitHub's copy of the signing profile and the release workflow building still camera." Asked whether
nightlies carry Sill Camera too: "One yes." The profile was replaced first (the secret `SILL_PROVISION_PROFILE` of the
environments `release` and `nightly`, the profile of 2026-12-23, since 08:11 UTC that day). This is the rest. Until now
neither workflow set `SILL_CAMERA_EXTENSION`, and nothing would have said that a release lacked Sill Camera or the game
controllers: make-app.sh signs without what the profile doesn't grant and says so only in its log.

- **Built in.** `SILL_CAMERA_EXTENSION=1` in the environment of release.yml's `publish` and `verify` jobs and nightly.yml's
  `mac` job. The ad hoc builds too: what is checked is then what ships, but for its signature. An ad hoc build can't install
  Sill Camera and says so.
- **Refused without.** `release.sh`'s `require_parts`, right after `check_signature` and before the zip, for a release and a
  nightly alike: Sill Camera inside, and in every slice, as true, `com.apple.developer.system-extension.install`,
  `com.apple.security.device.camera` and `com.apple.developer.hid.virtual.device`. It names the missing part and the cure.
  The variable, and a profile that is missing or grants too little, are refused before the build as well. So a release now
  needs the profile, as a nightly did: without it, it would have moved to the login keychain.
- **Test builds.** `release.sh --dry-run` only warns, and `make-app.sh --release` by itself (what the test builds for
  Noah's Mac use) asks for nothing new. There is no switch to publish without a part.
- **Time limits.** 180 minutes for both signing jobs, 150 for `verify`: the pure checks alone took 85 in CI on 2026-12-24.
- **On every pull request.** ci.yml runs `Scripts/camera-check/package.sh --universal` after `swift build`, before the pure
  checks: ad hoc, checked, removed, nothing installed. What it adds to the job: the pull request says.
  `.build/universal` stays out of the build cache.
- `make-app.sh` changed in a comment only: Sill Camera's stamp is what it was, so this replaces nobody's Sill Camera.
- The release checklist describes the profile in use, and no longer says that releases from GitHub have none.

**Verified**: `Tests/checks/release-parts` (new; 58 checks, and its 28 mutants), on stand-in bundles signed ad hoc and on
release.sh's own `main` with stand-ins for the build and for Apple; `camera-stamp`, `release-ios` and `repo-rules`;
release.sh's look at the profile before the build on the real files: the one of 2026-12-20 refused for the controllers, the
one of 2026-12-23 passed. The rest: the pull request says.
**Not verified**: a build signed on GitHub. The proof is a nightly started by hand once this is on main; the command and what
its log must say are in the pull request.
