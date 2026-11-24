#if DEBUG
import SwiftUI
import WidgetKit

/// Debug-only: renders every widget layout to PNG so layouts can be checked without placing
/// widgets by hand. Launch with `-exportWidgetSnapshots YES`; files go to Documents/snapshots.
@MainActor
enum SnapshotExporter {
    // Widget sizes in points: a 390-pt iPhone (iPhone 17e) and a 440-pt one (Pro Max).
    static let sizeSets: [(String, [(WidgetFamily, CGSize, String)])] = [
        ("390", [
            (.systemSmall, CGSize(width: 158, height: 158), "small"),
            (.systemMedium, CGSize(width: 338, height: 158), "medium"),
            (.systemLarge, CGSize(width: 338, height: 354), "large"),
            (.accessoryRectangular, CGSize(width: 160, height: 72), "lock-rect"),
            (.accessoryCircular, CGSize(width: 72, height: 72), "lock-circle"),
            (.accessoryInline, CGSize(width: 234, height: 26), "lock-inline"),
        ]),
        ("440", [
            (.systemSmall, CGSize(width: 170, height: 170), "small"),
            (.systemMedium, CGSize(width: 364, height: 170), "medium"),
            (.systemLarge, CGSize(width: 364, height: 382), "large"),
            (.accessoryRectangular, CGSize(width: 172, height: 76), "lock-rect"),
            (.accessoryCircular, CGSize(width: 76, height: 76), "lock-circle"),
            (.accessoryInline, CGSize(width: 257, height: 26), "lock-inline"),
        ]),
    ]

    // Long names on purpose, to catch truncation.
    static let cityIDs = ["local", "ho_chi_minh", "buenos_aires", "san_francisco",
                          "st_johns", "addis_ababa", "kathmandu", "auckland"]

    private struct Variant {
        let name: String
        let scheme: ColorScheme
        let mode: WidgetRenderingMode
        let scrub: Bool
        let cityCount: Int?
    }

    static func runIfRequested() async {
        guard UserDefaults.standard.bool(forKey: "exportWidgetSnapshots") else { return }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("snapshots", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let cities = cityIDs.compactMap(CityCatalog.city(id:))
        let now = Date()
        let scrubTarget = TimeMath.topOfHour(now).addingTimeInterval(6 * 3600)

        let homeVariants = [
            Variant(name: "light", scheme: .light, mode: .fullColor, scrub: false, cityCount: nil),
            Variant(name: "dark", scheme: .dark, mode: .fullColor, scrub: false, cityCount: nil),
            Variant(name: "light-scrub", scheme: .light, mode: .fullColor, scrub: true, cityCount: nil),
            Variant(name: "dark-scrub", scheme: .dark, mode: .fullColor, scrub: true, cityCount: nil),
            Variant(name: "tinted-scrub", scheme: .dark, mode: .accented, scrub: true, cityCount: nil),
            Variant(name: "light-one", scheme: .light, mode: .fullColor, scrub: false, cityCount: 1),
        ]
        let lockVariants = [
            Variant(name: "vibrant", scheme: .dark, mode: .vibrant, scrub: false, cityCount: nil),
            Variant(name: "vibrant-one", scheme: .dark, mode: .vibrant, scrub: false, cityCount: 1),
            Variant(name: "vibrant-two", scheme: .dark, mode: .vibrant, scrub: false, cityCount: 2),
        ]

        for (setName, layouts) in sizeSets {
            for (family, size, name) in layouts {
                for v in family.isAccessory ? lockVariants : homeVariants {
                    let count = min(v.cityCount ?? .max, WidgetLimits.maxCities(for: family))
                    let snapshot = WidgetSnapshot(
                        now: now,
                        cities: Array(cities.prefix(count)),
                        scrubTarget: v.scrub ? scrubTarget : nil
                    )
                    let view = SnapshotFrame(family: family, size: size, mode: v.mode) {
                        WorldTimeWidgetView(snapshot: snapshot, family: family)
                    }
                    .environment(\.colorScheme, v.scheme)
                    .environment(\.widgetRenderingMode, v.mode)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 3
                    if let data = renderer.uiImage?.pngData() {
                        try? data.write(to: dir.appendingPathComponent("\(setName)-\(name)-\(v.name).png"))
                    }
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
    let mode: WidgetRenderingMode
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
                .foregroundStyle(mode == .fullColor ? Color.primary : Color.white)
                .background(mode == .fullColor ? AnyShapeStyle(Color(uiColor: .systemBackground)) : AnyShapeStyle(Color.white.opacity(0.18)))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(8)
                .background(mode == .fullColor ? Color.gray.opacity(0.35) : Color(white: 0.12))
        }
    }
}
#endif
