#if DEBUG
import SwiftUI
import WidgetKit

/// Debug-only: renders every widget layout to PNG so layouts can be checked without placing
/// widgets by hand. Launch with `-exportWidgetSnapshots YES`; files go to Documents/snapshots.
/// `-exportNames YES` writes Documents/names.txt: every city name and the formatted labels in the
/// launch language (`-AppleLanguages "(de)" -AppleLocale de_DE`), to diff languages as text.
@MainActor
enum SnapshotExporter {
    static let sizeSets: [(String, [(WidgetFamily, CGSize, String)])] = [
        ("390", WidgetSizes.compact),
        ("440", WidgetSizes.wide),
        ("pad", WidgetSizes.pad),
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
        if UserDefaults.standard.bool(forKey: "exportNames") { exportNames() }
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
                        scrubTarget: v.scrub ? scrubTarget : nil,
                        // -demoAnchor buenos_aires: draw with an anchor city.
                        anchorID: UserDefaults.standard.string(forKey: "demoAnchor")
                    )
                    let view = WidgetFrame(family: family, size: size, mode: v.mode) {
                        WorldTimeWidgetView(snapshot: snapshot, family: family)
                    }
                    .environment(\.colorScheme, v.scheme)
                    .environment(\.widgetRenderingMode, v.mode)
                    // ImageRenderer starts from a default environment, not the window's.
                    .environment(\.layoutDirection, layoutDirection)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 3
                    if let data = renderer.uiImage?.pngData() {
                        try? data.write(to: dir.appendingPathComponent("\(setName)-\(name)-\(v.name).png"))
                    }
                }
            }
        }
        let status = "appGroup=\(SharedStore.isAppGroupAvailable) cities=\(SharedStore.cityIDs.joined(separator: ","))"
            + "\nlock=\(WidgetLimits.listCities(for: .accessoryRectangular).prefix(3).map(\.shortName).joined(separator: ","))"
            + "\nnames=\(SharedStore.cities.map { "\($0.name) [\($0.shortName)]" }.joined(separator: ", "))"
        try? status.write(to: dir.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
    }

    private static var layoutDirection: LayoutDirection {
        UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    private static func exportNames() {
        let now = Date()
        let utc = TimeZone(identifier: "UTC")!
        let afternoon = Date(timeIntervalSince1970: 1_700_000_000 + 17 * 3600)   // 15:13 UTC
        func offset(_ id: String) -> String { TimeMath.offsetLabel(now, TimeZone(identifier: id)!, reference: utc) }
        func delta(_ minutes: Int) -> String { TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(TimeInterval(minutes) * 60)) }
        var lines = [
            "language=\(Bundle.main.preferredLocalizations.first ?? "?") locale=\(Locale.current.identifier) rtl=\(layoutDirection == .rightToLeft)",
            "day: " + [-2, -1, 0, 1, 2].map(TimeMath.dayLabel).joined(separator: " | "),
            "offset: " + ["Asia/Shanghai", "Asia/Kolkata", "America/Los_Angeles", "UTC"].map(offset).joined(separator: " | "),
            "delta: " + [195, -45, 720, -720].map(delta).joined(separator: " | "),
            "join: " + TimeMath.dayAndZone(TimeMath.dayLabel(0), offset("Asia/Tokyo")),
            "sections: " + UILocalizedIndexedCollation.current().sectionTitles.joined(separator: " "),
            // Large clock + marker next to the one-piece short time: both must use the same hour cycle.
            "clock: \(TimeMath.clock(afternoon, utc)) \(TimeMath.meridiem(afternoon, utc)) | \(TimeMath.shortTime(afternoon, utc))",
        ]
        lines += CityCatalog.sorted.map { "\($0.id)\t\($0.name)\t\($0.shortName)" }
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("names.txt")
        try? lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    }
}
#endif
