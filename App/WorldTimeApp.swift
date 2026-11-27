import SwiftUI

@main
struct WorldTimeApp: App {
    @StateObject private var store = CityStore()
    @StateObject private var settings = SettingsStore()
    @StateObject private var scrub = ScrubModel()
    @StateObject private var flight = FlightStore()
    @StateObject private var liveClock = LiveClock()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(settings)
                .environmentObject(scrub)
                .environmentObject(flight)
                .environmentObject(liveClock)
                // What the Live Activity shows: the first cities, the accent, the time format,
                // and whether Local Time is among them.
                .onChange(of: store.cities) { _, _ in liveClock.refresh() }
                .onChange(of: settings.accent) { _, _ in liveClock.refresh() }
                .onChange(of: settings.hourCycle) { _, _ in liveClock.refresh() }
                .onChange(of: settings.showsLocalOnLockScreen) { _, _ in liveClock.refresh() }
                .tint(settings.accent.color)
                // Not `preferredColorScheme`: going back to nil leaves an open sheet in the old scheme.
                .onChange(of: settings.appearance, initial: true) { _, appearance in
                    WindowAppearance.apply(appearance)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        // A window opened later (iPad) starts without the override.
                        WindowAppearance.apply(settings.appearance)
                        // A widget may have changed or ended the preview while the app was away.
                        scrub.adoptShared()
                        store.reloadAnchor()
                        // It may have ended meanwhile, and the local time zone may have changed.
                        liveClock.sync()
                        liveClock.refresh()
                        liveClock.renewIfOld()
                        #if DEBUG
                        liveClock.startDemoIfRequested()
                        #endif
                    } else {
                        scrub.flush()
                    }
                }
                #if DEBUG
                .task { await SnapshotExporter.runIfRequested() }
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
