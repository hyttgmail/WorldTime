import SwiftUI

@main
struct WorldTimeApp: App {
    @StateObject private var store = CityStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(Palette.accent)
                #if DEBUG
                .task { await SnapshotExporter.runIfRequested() }
                .task { LiveActivityProbe.runIfRequested() }
                #endif
        }
    }
}
