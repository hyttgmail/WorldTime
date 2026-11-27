import SwiftUI

/// App-side owner of the preferences: publishes changes to the views, writes them to the shared
/// defaults and reloads the widgets, which read the same values.
@MainActor
final class SettingsStore: ObservableObject {
    @Published var appearance = AppSettings.appearance {
        didSet { AppSettings.appearance = appearance }
    }

    @Published var accent = AppSettings.accent {
        didSet {
            AppSettings.accent = accent
            SharedStore.reloadWidgets()
        }
    }

    @Published var hourCycle = AppSettings.hourCycle {
        didSet {
            AppSettings.hourCycle = hourCycle
            SharedStore.reloadWidgets()
        }
    }

    @Published var showsDayNight = AppSettings.showsDayNight {
        didSet {
            AppSettings.showsDayNight = showsDayNight
            SharedStore.reloadWidgets()
        }
    }

    @Published var showsLocalOnLockScreen = AppSettings.showsLocalOnLockScreen {
        didSet {
            AppSettings.showsLocalOnLockScreen = showsLocalOnLockScreen
            SharedStore.reloadWidgets()
        }
    }

    init() {
        #if DEBUG
        // Screenshot hooks: -demoAccent blue -demoHourCycle twelve -demoAppearance dark -demoHideDayNight YES
        // Written straight to the shared values: property observers do not run inside an initializer.
        let args = UserDefaults.standard
        if let value = args.string(forKey: "demoAccent").flatMap(AppSettings.Accent.init(rawValue:)) {
            AppSettings.accent = value
            accent = value
        }
        if let value = args.string(forKey: "demoHourCycle").flatMap(AppSettings.HourCycle.init(rawValue:)) {
            AppSettings.hourCycle = value
            hourCycle = value
        }
        if let value = args.string(forKey: "demoAppearance").flatMap(AppSettings.Appearance.init(rawValue:)) {
            AppSettings.appearance = value
            appearance = value
        }
        if args.object(forKey: "demoHideDayNight") != nil {
            AppSettings.showsDayNight = !args.bool(forKey: "demoHideDayNight")
            showsDayNight = AppSettings.showsDayNight
        }
        #endif
    }
}
