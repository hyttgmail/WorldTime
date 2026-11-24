#if DEBUG
import SwiftUI
import WidgetKit

/// Debug-only: renders every widget layout to PNG so layouts can be checked without placing
/// widgets by hand. Launch with `-exportWidgetSnapshots YES`; files go to Documents/snapshots.
@MainActor
enum SnapshotExporter {
    // Widget sizes in points for a 390×844 iPhone (e.g. iPhone 17e).
    static let layouts: [(WidgetFamily, CGSize, String)] = [
        (.systemSmall, CGSize(width: 158, height: 158), "small"),
        (.systemMedium, CGSize(width: 338, height: 158), "medium"),
        (.systemLarge, CGSize(width: 338, height: 354), "large"),
        (.accessoryRectangular, CGSize(width: 160, height: 72), "lock-rect"),
        (.accessoryCircular, CGSize(width: 72, height: 72), "lock-circle"),
        (.accessoryInline, CGSize(width: 234, height: 26), "lock-inline"),
    ]

    // Long names on purpose, to catch truncation.
    static let cityIDs = ["local", "ho_chi_minh", "buenos_aires", "san_francisco",
                          "st_johns", "addis_ababa", "kathmandu", "auckland"]

    static func runIfRequested() async {
        guard UserDefaults.standard.bool(forKey: "exportWidgetSnapshots") else { return }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("snapshots", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let cities = cityIDs.compactMap(CityCatalog.city(id:))
        let now = Date()
        let scrubTarget = TimeMath.topOfHour(now).addingTimeInterval(6 * 3600)

        for (family, size, name) in layouts {
            let variants: [(Bool, ColorScheme)] = family.isAccessory
                ? [(false, .dark)]
                : [(false, .light), (false, .dark), (true, .dark)]
            for (scrub, scheme) in variants {
                let snapshot = WidgetSnapshot(
                    now: now,
                    cities: Array(cities.prefix(WidgetLimits.maxCities(for: family))),
                    scrubTarget: scrub ? scrubTarget : nil
                )
                let view = SnapshotFrame(family: family, size: size) {
                    WorldTimeWidgetView(snapshot: snapshot, family: family)
                }
                .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 3
                let file = "\(name)-\(scheme == .dark ? "dark" : "light")\(scrub ? "-scrub" : "").png"
                if let data = renderer.uiImage?.pngData() {
                    try? data.write(to: dir.appendingPathComponent(file))
                }
            }
        }
        let status = "appGroup=\(SharedStore.isAppGroupAvailable) cities=\(SharedStore.cityIDs.joined(separator: ","))"
        try? status.write(to: dir.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
    }
}

/// Approximates how the system frames a widget: rounded tile for Home Screen, wallpaper for Lock Screen.
private struct SnapshotFrame<Content: View>: View {
    let family: WidgetFamily
    let size: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        if family.isAccessory {
            content
                .frame(width: size.width, height: size.height)
                .foregroundStyle(.white)
                .padding(8)
                .background(LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom))
        } else {
            content
                .padding(WidgetMetrics.homePadding)
                .frame(width: size.width, height: size.height)
                .background(Color(uiColor: .systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(8)
                .background(Color.gray.opacity(0.35))
        }
    }
}
#endif
