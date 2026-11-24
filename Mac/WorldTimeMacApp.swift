import AppKit
import SwiftUI

@main
struct WorldTimeMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var store = AppModel.shared.store
    @ObservedObject private var clock = AppModel.shared.clock
    @ObservedObject private var model = AppModel.shared.window
    @AppStorage(MenuBarSettings.showsItemKey) private var showsMenuBarItem = true
    @AppStorage(MenuBarSettings.cityCountKey) private var menuBarCityCount = 1

    var body: some Scene {
        // One window: the list is a single thing to arrange, not a document.
        Window("World Time", id: MainWindow.windowID) {
            MainWindow()
                .environmentObject(store)
                .environmentObject(clock)
                .environmentObject(model)
                #if DEBUG
                // Screenshot hook: -demoDark YES
                .preferredColorScheme(UserDefaults.standard.bool(forKey: "demoDark") ? .dark : nil)
                #endif
        }
        .defaultSize(width: 900, height: 440)
        .commands { AppCommands(model: model) }

        // The user decides whether the item is in the menu bar (Settings).
        MenuBarExtra(isInserted: $showsMenuBarItem) {
            MenuBarMenu(cities: store.cities, now: clock.now)
        } label: {
            MenuBarLabel(cities: store.cities, now: clock.now, count: menuBarCityCount)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The menu bar item keeps working after the window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        DockMenu.shared.make()
    }
}

/// Every command of the window, in the menu bar with a keyboard shortcut.
struct AppCommands: Commands {
    @ObservedObject var model: WindowModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(String(localized: "Add City") + "…") {
                AppModel.shared.showMainWindow()
                model.showingPicker = true
            }
            .keyboardShortcut("n")
        }
        // Time navigation, with the shortcuts Calendar uses for Today, Previous and Next.
        CommandGroup(before: .toolbar) {
            Button("Back to Now") { model.reset() }
                .keyboardShortcut("t")
                .disabled(!model.isPreviewing)
            // Off while the search field of the Add City popover is in use: there Command-arrows
            // move the insertion point, and a menu shortcut would take them first.
            Button("Earlier") { model.shift(by: -60) }
                .keyboardShortcut(.leftArrow)
                .disabled(model.showingPicker || model.offsetMinutes <= -TimelineScale.rangeMinutes)
            Button("Later") { model.shift(by: 60) }
                .keyboardShortcut(.rightArrow)
                .disabled(model.showingPicker || model.offsetMinutes >= TimelineScale.rangeMinutes)
            Divider()
        }
        // The way back to the window once it is closed: a single-window scene gets no entry of
        // its own in the Window menu.
        CommandGroup(before: .windowList) {
            Button("World Time") { AppModel.shared.showMainWindow() }
                .keyboardShortcut("0")
        }
        // There is no help book to open.
        CommandGroup(replacing: .help) { }
    }
}

/// App-level settings only: whether the menu bar item is shown and how much it says.
struct SettingsView: View {
    @AppStorage(MenuBarSettings.showsItemKey) private var showsMenuBarItem = true
    @AppStorage(MenuBarSettings.cityCountKey) private var menuBarCityCount = 1

    var body: some View {
        Form {
            Section {
                Toggle("Show in Menu Bar", isOn: $showsMenuBarItem)
                Picker("Cities in Menu Bar", selection: $menuBarCityCount) {
                    Text("None").tag(0)
                    ForEach(1...MenuBarSettings.maxCities, id: \.self) { count in
                        Text(count.formatted()).tag(count)
                    }
                }
                .disabled(!showsMenuBarItem)
            } footer: {
                Text("The menu bar shows the first cities in your list, skipping Local Time. Drag cities in the window to reorder them.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
