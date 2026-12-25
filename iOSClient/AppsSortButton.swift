import StreamProtocol
import SwiftUI
import UIKit

// The Apps list's button beside its search box: how All apps is sorted, Show Favorites and Edit Favorites (AppsList has the
// rules and the words), and what the client keeps for them.

/// While Edit Favorites is on it reads Done.
struct AppsSortButton: View {
    let sort: AppSort
    let showsFavorites: Bool
    let macHasDates: Bool
    let mac: String
    let editing: Bool
    let choose: (AppsList.Item.Does) -> Void
    let done: () -> Void

    var body: some View {
        if editing {
            Button(action: done) {
                Text(AppsList.Copy.done)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.controlOpen))
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Ends editing favorites")
        } else {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 17))
                .foregroundStyle(Palette.text)
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.control))
                .accessibilityHidden(true)
                .overlay(Trigger(sort: sort, showsFavorites: showsFavorites, macHasDates: macHasDates, mac: mac, choose: choose))
        }
    }

    /// The clear UIKit button over the look, whose menu keeps its order whichever way it opens (as MacMenuTrigger's).
    private struct Trigger: UIViewRepresentable {
        let sort: AppSort
        let showsFavorites: Bool
        let macHasDates: Bool
        let mac: String
        let choose: (AppsList.Item.Does) -> Void

        func makeUIView(context: Context) -> UIButton {
            let button = UIButton(type: .custom)
            button.showsMenuAsPrimaryAction = true
            button.preferredMenuElementOrder = .fixed
            button.isAccessibilityElement = true
            button.accessibilityLabel = AppsList.Copy.button
            #if DEBUG
            // `-SillAppsMenu 1`: the menu opened as a tap opens it, for a photo.
            if UserDefaults.standard.bool(forKey: "SillAppsMenu") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak button] in
                    if #available(iOS 17.4, *) { button?.performPrimaryAction() }
                }
            }
            #endif
            return button
        }

        func updateUIView(_ button: UIButton, context: Context) {
            let items = AppsList.menu(sort: sort, showsFavorites: showsFavorites, macHasDates: macHasDates, mac: mac)
            button.accessibilityValue = sort.shown(macHasDates: macHasDates).title
            button.menu = UIMenu(children: [UIMenu(title: AppsList.Copy.sortTitle, options: .displayInline, children: items.sorts.map(action)),
                                            UIMenu(options: .displayInline, children: items.favorites.map(action))])
        }

        private func action(_ item: AppsList.Item) -> UIAction {
            let choose = self.choose
            let action = UIAction(title: item.title, image: item.symbol.flatMap { UIImage(systemName: $0) },
                                  attributes: item.enabled ? [] : .disabled, state: item.on ? .on : .off) { _ in choose(item.does) }
            action.subtitle = item.note
            return action
        }
    }
}

extension StreamClient {
    /// This device's favorites on the Mac connected now (FavoriteApps).
    var favorites: [String] {
        get { FavoriteApps.list(favoriteApps, id: session?.macID, name: macName) }
        set { storeFavorites(FavoriteApps.setting(newValue, in: favoriteApps, id: session?.macID, name: macName)) }
    }

    func storeFavorites(_ next: [String: [String]]) {
        guard next != favoriteApps else { return }
        favoriteApps = next
        UserDefaults.standard.set(next, forKey: FavoriteApps.key)
        rememberForQuickOpen()
        publishQuickOpenShelf()
    }

    /// Asks the Mac for a date of its apps (kind 63), while the Apps list is open and sorted by it (`AppSort.asks`).
    func askForAppDates(_ of: String?) {
        guard let of, AppDates.hostTakes(hostAppDates) else { return }
        #if DEBUG
        if mockDiscovery { return }     // the harness's Mac: nobody to ask
        #endif
        send(.appDates, payload: Wire.encode(AppDatesAsk(of: of)))
        #if DEBUG
        print("apps list: asked the Mac when its apps were last \(of)")
        #endif
    }
}
