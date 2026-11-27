import SwiftUI

/// User preferences shared by the app and its widgets through the App Group defaults.
/// Every read goes to the defaults: the widget extension stays alive between timeline reloads,
/// and a value cached in a static would outlive a change made in the app.
enum AppSettings {
    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark

        var id: String { rawValue }
    }

    enum Accent: String, CaseIterable, Identifiable {
        case orange, blue, green, indigo

        var id: String { rawValue }

        var color: Color {
            switch self {
            case .orange: return .orange
            case .blue: return .blue
            case .green: return .green
            case .indigo: return .indigo
            }
        }
    }

    /// `system` follows the device's 12- or 24-hour setting.
    enum HourCycle: String, CaseIterable, Identifiable {
        case system, twelve, twentyFour

        var id: String { rawValue }
    }

    private enum Key {
        static let appearance = "appearance"
        static let accent = "accent"
        static let hourCycle = "hourCycle"
        static let hidesDayNight = "hidesDayNight"
        static let showsLocalOnLockScreen = "showsLocalOnLockScreen"
    }

    static var appearance: Appearance {
        get { SharedStore.defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .system }
        set { SharedStore.defaults.set(newValue.rawValue, forKey: Key.appearance) }
    }

    static var accent: Accent {
        get { SharedStore.defaults.string(forKey: Key.accent).flatMap(Accent.init(rawValue:)) ?? .orange }
        set { SharedStore.defaults.set(newValue.rawValue, forKey: Key.accent) }
    }

    static var hourCycle: HourCycle {
        get { SharedStore.defaults.string(forKey: Key.hourCycle).flatMap(HourCycle.init(rawValue:)) ?? .system }
        set { SharedStore.defaults.set(newValue.rawValue, forKey: Key.hourCycle) }
    }

    /// Sun and moon next to each city. Stored inverted so that a missing value means "shown".
    static var showsDayNight: Bool {
        get { !SharedStore.defaults.bool(forKey: Key.hidesDayNight) }
        set { SharedStore.defaults.set(!newValue, forKey: Key.hidesDayNight) }
    }

    /// Whether a Lock Screen widget that follows the app list includes Local Time. Off unless
    /// chosen: the Lock Screen's own clock already shows the local time.
    static var showsLocalOnLockScreen: Bool {
        get { SharedStore.defaults.bool(forKey: Key.showsLocalOnLockScreen) }
        set { SharedStore.defaults.set(newValue, forKey: Key.showsLocalOnLockScreen) }
    }
}
