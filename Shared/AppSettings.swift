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

    private enum Key {
        static let appearance = "appearance"
        static let accent = "accent"
        static let hidesDayNight = "hidesDayNight"
    }

    static var appearance: Appearance {
        get { SharedStore.defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .system }
        set { SharedStore.defaults.set(newValue.rawValue, forKey: Key.appearance) }
    }

    static var accent: Accent {
        get { SharedStore.defaults.string(forKey: Key.accent).flatMap(Accent.init(rawValue:)) ?? .orange }
        set { SharedStore.defaults.set(newValue.rawValue, forKey: Key.accent) }
    }

    /// Sun and moon next to each city. Stored inverted so that a missing value means "shown".
    static var showsDayNight: Bool {
        get { !SharedStore.defaults.bool(forKey: Key.hidesDayNight) }
        set { SharedStore.defaults.set(!newValue, forKey: Key.hidesDayNight) }
    }
}
