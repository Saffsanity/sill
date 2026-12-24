import SwiftUI
import WidgetKit

/// Sill's widgets: one Mac (Home Screen small, Lock Screen), several Macs (Home Screen medium), and from iOS 18 a
/// Control Center control (and so the Action button and the Lock Screen's corners). Each opens Sill straight to a
/// saved Mac through a sill://connect link. No picture of the Mac and no network: a Mac's name and Sill's look.
@main
struct SillWidgets: WidgetBundle {
    var body: some Widget {
        MacWidget()
        MacsWidget()
        if #available(iOS 18.0, *) {
            OpenMacControl()
        }
    }
}
