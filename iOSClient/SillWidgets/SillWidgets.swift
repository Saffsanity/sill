import SwiftUI
import WidgetKit

/// Sill's widgets: one Mac (the square one and the Lock Screen's), the wide one offered three ways, each its own entry in the
/// gallery (Noah, 2026-12-25: "I'd like options A, B, and C to all be available"), and from iOS 18 the Control Center button.
/// And Sill's Live Activity (SillLiveActivity).
/// Each widget opens Sill at a paired Mac. They hold no key and make no connection, and are drawn again only when the app says that
/// what they show has changed (StreamClient.tellWidgets).
@main
struct SillWidgets: WidgetBundle {
    var body: some Widget {
        MacWidget()
        MacAppsWidget()
        MacPlacesWidget()
        MacsWidget()
        SillLiveActivity()
        if #available(iOS 18.0, *) { OpenMacControl() }
    }
}
