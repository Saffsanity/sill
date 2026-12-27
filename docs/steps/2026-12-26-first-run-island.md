**The setup's camera page on iPhones with a Dynamic Island (2026-12-26, branch `first-run-island`, pull request #727: `first-run`, #724, and #719 joined).**
Noah, 2026-12-26: the page "on a regular iPhone with dynamic island should show an iPhone in portrait and landscape so that they can get
an actual idea of what the feature would look like". The page needs #719's rules to be there at all, so it is a branch of its own.

- **Built:** the page offered where Settings offers Around the Camera (`CameraCorner.offers`); `SetupCamera.island`, an iPhone upright and,
  before it, on its side, its strip closer as well; the picked style round the iPhone's own island while the page shows; the start on the
  Mac Battery, #719's.
- **Checked:** `Tests/checks/setup` with the new cases. Drawn off screen in all five styles and compared with next/setup-split/mockup/p-4.png.
- **Not run here:** the photos on the agents' iPhone, the compiled mutants, the app's builds.

Photographed for the first time on 2026-12-26 (f7216327b). On its side the page is as the mockup. Upright all seven photos showed the icon's page:
the harness asks for the camera's before iOS has said where the island is, and the setup goes to the page before one that is not
there. A person never meets that at the start, but the same rule would leave the camera's page if iOS said nothing of its island for a
moment as the iPhone turns, and turning it is what the page is for. So the page, once offered, stays while the setup is up
(`cameraOffered`), and the harness's own ask keeps it.

**The page opens on the Mac Battery (2026-12-27).** Noah: "The setups camera page should open with Start Mac Batteries selected." For an hour it
had opened on None round an island and stored nothing with it (#749 merged in, 34d271962); that merge is reverted, not rebased away. As
before: the Mac Battery selected, Continue stores what is selected, Not Now stores nothing, a style chosen before is where it opens, no page
with a notch or without an island. `Tests/checks/setup` has a case for each now. Who sees what: docs/steps/2026-12-26-camera-island.md.
