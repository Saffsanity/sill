import UIKit

// The menu of Sill's Home Screen icon, iOS's side of it (IconMenu says what is in it): the rows given to iOS, and a tap on one
// taken to the window iOS chose for it. UIKit alone: no App Group, no extension, nothing asked of the person. Main thread.

/// Each Sill window's scene delegate, beside SwiftUI's own (SillAppDelegate.application(_:configurationForConnecting:options:)):
/// iOS says which row was tapped to nothing else. It does only that; links and shared files stay with ContentView's `onOpenURL`.
final class SillSceneDelegate: UIResponder, UIWindowSceneDelegate {
    /// The tap that launched Sill, or opened this window.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem { IconMenuDoor.knock(item, at: scene) }
    }

    /// A tap while this window was there already.
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(IconMenuDoor.knock(shortcutItem, at: windowScene))
    }
}

/// Between a window's scene and its client, whichever is there first.
enum IconMenuDoor {
    static let knocked = Notification.Name("Sill.iconMenuKnocked")
    /// What iOS was given last, since Sill launched.
    static var listed: [IconMenu.Row]?
    /// The Mac tapped, by the scene's session, until that window's client takes it.
    private static var waiting: [String: String] = [:]

    @discardableResult
    static func knock(_ item: UIApplicationShortcutItem, at scene: UIScene) -> Bool {
        guard let macID = IconMenu.macID(type: item.type, mac: item.userInfo?[IconMenu.key]) else { return false }
        waiting[scene.session.persistentIdentifier] = macID
        NotificationCenter.default.post(name: knocked, object: scene)
        return true
    }

    static func take(at scene: UIScene) -> String? { waiting.removeValue(forKey: scene.session.persistentIdentifier) }
}

extension StreamClient {
    /// The rows given to iOS again when they changed: a Mac paired, forgotten, renamed or used, or its kind learned. Never the
    /// harness's Macs, nor those a run was seeded with.
    func publishIconMenu() {
        guard !savedMacsSeeded, !macNicknamesSeeded else { return }
        #if DEBUG
        guard !mockDiscovery else { return }
        #endif
        let rows = IconMenu.rows(savedMacs, name: displayName)
        guard rows != IconMenuDoor.listed else { return }
        IconMenuDoor.listed = rows
        UIApplication.shared.shortcutItems = rows.map { row in
            UIApplicationShortcutItem(type: IconMenu.type, localizedTitle: row.name, localizedSubtitle: nil,
                                      icon: UIApplicationShortcutIcon(systemImageName: row.symbol),
                                      userInfo: [IconMenu.key: row.macID as NSString])
        }
        #if DEBUG
        print("icon menu: \(rows.map { "\($0.name) (\($0.symbol))" })")
        #endif
    }

    /// The Mac tapped in the icon's menu for this window, if one waits: gone to as a tap on its row would (`quickOpen`). A turn
    /// later, so that it runs neither inside a view's update nor before the scene's own words of its return.
    func takeIconMenu() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let scene = self.windowScene, let macID = IconMenuDoor.take(at: scene) else { return }
            guard let request = IconMenu.request(macID, connected: self.connected, session: self.session?.macID) else { return }
            self.quickOpen(request)
        }
    }
}
