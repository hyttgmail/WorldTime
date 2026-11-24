import AppKit
import SwiftUI

/// What the menu bar item shows. Like the widgets on iPhone it follows the order of the list, so
/// reordering the list is how a city is chosen.
enum MenuBarSettings {
    static let showsItemKey = "showsMenuBarItem"
    static let cityCountKey = "menuBarCityCount"
    /// Same cap as the inline Lock Screen widget: two times are about 200 points of menu bar.
    static let maxCities = 2

    /// The first cities of the list. Local Time is skipped: the system clock sits next to the item.
    static func cities(from list: [City], count: Int) -> [City] {
        Array(list.filter { !$0.isLocal }.prefix(max(0, min(count, maxCities))))
    }
}

/// The item itself: "☾ TYO 21:41", the format of the inline Lock Screen widget.
// Driven by values from the app's minute clock. A TimelineView here spins the app at full CPU and
// the item never appears (macOS 27.2), and a Label shows only its icon.
struct MenuBarLabel: View {
    let cities: [City]
    let now: Date
    let count: Int

    var body: some View {
        let shown = MenuBarSettings.cities(from: cities, count: count)
        if shown.isEmpty {
            Image(systemName: "globe")
                .accessibilityLabel(Text("World Time"))
        } else {
            // One city has room for its sun or moon; two need every point for text.
            if shown.count == 1, let city = shown.first {
                Image(systemName: TimeMath.isDaytime(now, city.timeZone) ? "sun.max.fill" : "moon.fill")
            }
            Text(shown.map { "\($0.shortName) \(TimeMath.shortTime(now, $0.timeZone))" }.joined(separator: " · "))
        }
    }
}

/// The menu under the item: every city at a glance, then the way into the window.
struct MenuBarMenu: View {
    let cities: [City]
    let now: Date
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        items.labelStyle(.titleAndIcon)
    }

    // Menus on the Mac leave out a label's icon unless asked.
    @ViewBuilder private var items: some View {
        ForEach(cities) { city in
            Button {
                show(city)
            } label: {
                // A label for the icon and the name, then the second line: with both lines inside
                // the label the menu shows only the first.
                Label {
                    Text(city.name)
                } icon: {
                    Image(systemName: TimeMath.isDaytime(now, city.timeZone) ? "sun.max.fill" : "moon.fill")
                }
                Text(city.contextLine(at: now, now: now))
            }
            .badge(Text(TimeMath.shortTime(now, city.timeZone)))
        }
        if !cities.isEmpty {
            Divider()
        }
        // An icon, because Settings in the same group has one.
        Button { show(nil) } label: { Label("Open World Time", systemImage: "macwindow") }
        SettingsLink()
        Divider()
        Button("Quit WorldTime") { NSApp.terminate(nil) }
    }

    private func show(_ city: City?) {
        AppModel.shared.openMainWindow = { [openWindow] in openWindow(id: MainWindow.windowID) }
        AppModel.shared.showMainWindow(selecting: city)
    }
}

/// The Dock menu lists the same times: the system hides menu bar items when space runs out, and
/// the Dock icon is always there.
@MainActor
final class DockMenu: NSObject {
    static let shared = DockMenu()

    func make() -> NSMenu {
        let menu = NSMenu()
        let now = Date()
        for city in AppModel.shared.store.cities {
            // The Dock draws only an item's title (no subtitle, no badge), so the time goes in it.
            let title = "\(city.name)  \(TimeMath.shortTime(now, city.timeZone))"
            let item = NSMenuItem(title: title, action: #selector(show(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = city.id
            menu.addItem(item)
        }
        return menu
    }

    @objc private func show(_ sender: NSMenuItem) {
        let city = (sender.representedObject as? String).flatMap(CityCatalog.city(id:))
        AppModel.shared.showMainWindow(selecting: city)
    }
}
