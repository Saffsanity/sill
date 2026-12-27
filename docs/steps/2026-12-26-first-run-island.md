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

**The page starts on None round an island (2026-12-27).** Noah: "if they don't set something up in the setup, then it should just default to
none, but that's their choice." `island-default` (draft #749) is merged in: until somebody chooses, nothing is drawn there. The page had
started on the Mac Battery and stored it at Continue, a choice nobody made. Now (`SetupPicks`, `SetupRun.styleKept`):

- On an iPhone with an island None is selected, the first tile. Continue with it stores nothing where nothing is stored, and Not Now
  stores nothing anywhere. Another style is stored as before, and None over a style chosen earlier is stored too.
- On the Duo nothing changed: the Mac Battery selected, and Continue stores it.
- A choice made before is where the page starts on both.
- The page asks what Settings asks (the hinge), once it is on screen; until then the pick is "nobody chose", not a style.
