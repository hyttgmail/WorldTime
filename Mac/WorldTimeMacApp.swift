import AppKit
import SwiftUI

@main
struct WorldTimeMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var store = AppModel.shared.store
    @ObservedObject private var clock = AppModel.shared.clock
    @ObservedObject private var model = AppModel.shared.window
    @ObservedObject private var settings = AppModel.shared.settings
    @AppStorage(MenuBarSettings.showsItemKey) private var showsMenuBarItem = true
    @AppStorage(MenuBarSettings.cityCountKey) private var menuBarCityCount = 1

    var body: some Scene {
        // One window: the list is a single thing to arrange, not a document.
        Window(AppName.title, id: MainWindow.windowID) {
            MainWindow()
                .modifier(SharedObjects())
        }
        .defaultSize(width: 900, height: 440)
        .commands { AppCommands(model: model, store: store) }

        // The user decides whether the item is in the menu bar (Settings).
        MenuBarExtra(isInserted: $showsMenuBarItem) {
            MenuBarPanel()
                .modifier(SharedObjects())
        } label: {
            MenuBarLabel(cities: store.cities, now: clock.now, count: menuBarCityCount, showsDayNight: settings.showsDayNight)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .modifier(SharedObjects())
        }
    }
}

/// The app's long-lived objects, for every scene.
private struct SharedObjects: ViewModifier {
    func body(content: Content) -> some View {
        let app = AppModel.shared
        content
            .environmentObject(app.store)
            .environmentObject(app.clock)
            .environmentObject(app.window)
            .environmentObject(app.settings)
            .environmentObject(app.flight)
            .environmentObject(app.hover)
            .environmentObject(app.loginItem)
    }
}

extension AppSettings.Accent {
    /// The color's name, for VoiceOver and the swatch's tooltip.
    var name: LocalizedStringKey {
        switch self {
        case .orange: return "Orange"
        case .blue: return "Blue"
        case .green: return "Green"
        case .indigo: return "Indigo"
        }
    }
}

extension AppSettings.Appearance {
    /// The app-wide appearance; nil follows the system. Set on the application rather than per
    /// view: the menu bar panel and the Settings window take it from there.
    var appAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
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
    @ObservedObject var store: CityStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(String(localized: "Add City") + "…") {
                AppModel.shared.showMainWindow()
                model.showingPicker = true
            }
            .keyboardShortcut("n")
        }
        // Edit > Copy copies the selected rows; this copies the whole list.
        CommandGroup(after: .pasteboard) {
            Button("Copy Times") { model.copyTimes(of: store.cities) }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(store.cities.isEmpty)
        }
        // Time navigation, with the shortcuts Calendar uses for Today, Previous and Next.
        CommandGroup(before: .toolbar) {
            let offset = model.offsetMinutes(at: AppModel.shared.clock.now)
            Button("Back to Now") { model.reset() }
                .keyboardShortcut("t")
                .disabled(!model.isPreviewing)
            // Off while the search field of the Add City popover is in use: there Command-arrows
            // move the insertion point, and a menu shortcut would take them first.
            Button("Earlier") { model.shift(by: -60) }
                .keyboardShortcut(.leftArrow)
                .disabled(model.showingPicker || offset <= -WindowModel.reachMinutes)
            Button("Later") { model.shift(by: 60) }
                .keyboardShortcut(.rightArrow)
                .disabled(model.showingPicker || offset >= WindowModel.reachMinutes)
            Button("Best Meeting Time") {
                AppModel.shared.showMainWindow()
                model.previewBestMeetingTime(for: store.cities)
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])
            .disabled(store.cities.count < 2)
            Button(String(localized: "Flight") + "…") {
                AppModel.shared.showMainWindow()
                model.showingFlight = true
            }
            Divider()
        }
        // The way back to the window once it is closed: a single-window scene gets no entry of
        // its own in the Window menu.
        CommandGroup(before: .windowList) {
            Button(AppName.title) { AppModel.shared.showMainWindow() }
                .keyboardShortcut("0")
        }
        // There is no help book to open.
        CommandGroup(replacing: .help) { }
    }
}

/// The app's settings: the menu bar item, the same display choices as on iPhone, and login.
struct SettingsView: View {
    @AppStorage(MenuBarSettings.showsItemKey) private var showsMenuBarItem = true
    @AppStorage(MenuBarSettings.cityCountKey) private var menuBarCityCount = 1
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var loginItem: LoginItem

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
            Section {
                Picker("Appearance", selection: $settings.appearance) {
                    Text("System").tag(AppSettings.Appearance.system)
                    Text("Light").tag(AppSettings.Appearance.light)
                    Text("Dark").tag(AppSettings.Appearance.dark)
                }
                LabeledContent("Accent Color") { accentSwatches }
                Picker("Time Format", selection: $settings.hourCycle) {
                    Text("System").tag(AppSettings.HourCycle.system)
                    Text("12-Hour").tag(AppSettings.HourCycle.twelve)
                    Text("24-Hour").tag(AppSettings.HourCycle.twentyFour)
                }
                Toggle("Day and Night Symbols", isOn: $settings.showsDayNight)
            }
            Section {
                Toggle("Open at Login", isOn: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) }))
            } footer: {
                if loginItem.needsApproval {
                    Button("Allow in Login Items…") { loginItem.openSystemSettings() }
                        .buttonStyle(.link)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .tint(settings.accent.color)
        .onAppear { loginItem.refresh() }
        // Changed in System Settings while this window was open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem.refresh()
        }
    }

    /// The four accents as swatches, the chosen one checked, as on iPhone.
    private var accentSwatches: some View {
        HStack(spacing: 10) {
            ForEach(AppSettings.Accent.allCases) { accent in
                let selected = settings.accent == accent
                Button {
                    settings.accent = accent
                } label: {
                    Circle()
                        .fill(accent.color)
                        .frame(width: 18, height: 18)
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(accent.name))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(Text(accent.name))
            }
        }
    }
}
