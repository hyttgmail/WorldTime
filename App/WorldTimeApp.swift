import SwiftUI

@main
struct WorldTimeApp: App {
    @StateObject private var store = CityStore()
    @StateObject private var settings = SettingsStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(settings)
                .tint(settings.accent.color)
                // Not `preferredColorScheme`: going back to nil leaves an open sheet in the old scheme.
                .onChange(of: settings.appearance, initial: true) { _, appearance in
                    WindowAppearance.apply(appearance)
                }
                .onChange(of: scenePhase) { _, phase in
                    // A window opened later (iPad) starts without the override.
                    if phase == .active { WindowAppearance.apply(settings.appearance) }
                }
                #if DEBUG
                .task { await SnapshotExporter.runIfRequested() }
                .task { LiveActivityProbe.runIfRequested() }
                #endif
        }
    }
}

/// Applies the Appearance setting to every window of the app, sheets included.
@MainActor
enum WindowAppearance {
    static func apply(_ appearance: AppSettings.Appearance) {
        let style: UIUserInterfaceStyle
        switch appearance {
        case .system: style = .unspecified
        case .light: style = .light
        case .dark: style = .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}
