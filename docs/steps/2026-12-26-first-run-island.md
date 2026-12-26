**The setup's camera page on iPhones with a Dynamic Island (2026-12-26, branch `first-run-island`, pull request #727: `first-run`, #724, and #719 joined).**
Noah, 2026-12-26: the page "on a regular iPhone with dynamic island should show an iPhone in portrait and landscape so that they can get
an actual idea of what the feature would look like". The page needs #719's rules to be there at all, so it is a branch of its own.

- **Built:** the page offered where Settings offers Around the Camera (`CameraCorner.offers`); `SetupCamera.island`, an iPhone upright and,
  before it, on its side, its strip closer as well; the picked style round the iPhone's own island while the page shows; the start on the
  Mac Battery, #719's.
- **Checked:** `Tests/checks/setup` with the new cases. Drawn off screen in all five styles and compared with next/setup-split/mockup/p-4.png.
- **Not run here:** the photos on the agents' iPhone, the compiled mutants, the app's builds.
