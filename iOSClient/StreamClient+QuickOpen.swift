import Foundation
import StreamProtocol
import WidgetKit

// Sill's widgets and its Control Center control (the SillWidgets extension), on the app's side: the saved Macs'
// IDs and names shared with them (QuickOpen), and the window watched last on each Mac, kept for a widget's Last
// Window (QuickOpenPolicy). What they open comes through `handleOpenURL` (sill://connect…&open=…) and
// `quickOpenNow` (StreamClient.swift). Main thread.

extension StreamClient {
    /// The saved Macs' IDs and the names the connect screen shows them by, in the App Group's defaults for the
    /// widgets and the control: nothing else of a Mac, and nothing of this device's key (QuickOpen). Written when
    /// it changed, and then the widgets and controls are told to read it again. A DEBUG run seeded with
    /// `-Sill.savedMacs` writes nothing.
    func publishWidgetMacs() {
        guard !savedMacsSeeded else { return }
        let names = SavedMacs.displayNames(savedMacs)
        let shelf = QuickOpen.shelf(savedMacs.map { (id: $0.macID, name: names[$0.macID] ?? $0.name) })
        let text = QuickOpen.encode(shelf)
        // The last windows of Macs no longer saved go too.
        let kept = Set(savedMacs.map(\.macID))
        if lastWindows.keys.contains(where: { !kept.contains($0) }) {
            lastWindows = lastWindows.filter { kept.contains($0.key) }
            UserDefaults.standard.set(QuickOpenPolicy.encodeLastWindows(lastWindows), forKey: QuickOpenPolicy.lastWindowsKey)
        }
        guard let shared = UserDefaults(suiteName: QuickOpen.appGroup),
              shared.string(forKey: QuickOpen.macsKey) != text else { return }
        shared.set(text, forKey: QuickOpen.macsKey)
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadAllControls() }
    }

    /// The window this list streams to this device, as its Mac's last (QuickOpenPolicy.remembering), written
    /// only when it changed.
    func rememberLastWindow(_ list: WindowList) {
        guard case .window(let id) = list.active, let window = list.windows.first(where: { $0.id == id }),
              let macID = session?.macID, !savedMacsSeeded else { return }
        let next = QuickOpenPolicy.remembering(lastWindows, macID: macID, window: window, saved: Set(savedMacs.map(\.macID)))
        guard next != lastWindows else { return }
        lastWindows = next
        UserDefaults.standard.set(QuickOpenPolicy.encodeLastWindows(next), forKey: QuickOpenPolicy.lastWindowsKey)
    }
}
