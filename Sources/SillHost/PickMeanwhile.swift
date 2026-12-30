/// A pick that comes while the Mac is still changing to another one: a second tap before the first window shows. The change
/// is not broken off (its capture and its place on Sill's display are half made), so the pick waits for it to end; the newest
/// wins. Until 2026-12-30 it was thrown away without a line, and the first tap's window stayed.
///
/// The rule is for a change from one source to another. While what streams already only starts again, any other pick waits
/// (`StreamCoordinator.handlePick`), as it did.
///
/// Pure: checked by `Tests/checks/pick-meanwhile`.
enum PickMeanwhile {
    enum Does: Equatable {
        /// Runs once the change is over, in place of one that waited.
        case waits
        /// The Mac is on its way there: nothing more to do, and what waited is not wanted any more.
        case clears
        /// Dropped, and what waited stays. A Desktop that a device may ask for by itself, once the window it watched closed:
        /// it cannot be told from a tap, and must not take the place of the window a person has just picked.
        case dropped
    }

    /// `desktop`: the Desktop is what is picked, not a window. `asked`: by a person for certain (a window or an app brought to
    /// the Desktop, kind 54). `going`: it is what the Mac is changing to.
    static func does(desktop: Bool, asked: Bool, going: Bool) -> Does {
        if desktop, !asked { return .dropped }
        return going ? .clears : .waits
    }
}
