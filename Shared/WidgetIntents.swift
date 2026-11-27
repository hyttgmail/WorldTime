import AppIntents
import Foundation
import WidgetKit

// MARK: City entity used by the widget configuration picker

struct CityEntity: AppEntity, Identifiable {
    let id: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "City" }
    static var defaultQuery: CityQuery { CityQuery() }

    var city: City? { CityCatalog.city(id: id) }

    var displayRepresentation: DisplayRepresentation {
        guard let city else { return DisplayRepresentation(title: "\(id)") }
        let subtitle = [city.countryName, TimeMath.offsetLabel(.now, city.timeZone)]
            .compactMap { $0 }
            .joined(separator: " · ")
        return DisplayRepresentation(title: "\(city.name)", subtitle: "\(subtitle)")
    }
}

struct CityQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [CityEntity] {
        identifiers.filter { CityCatalog.city(id: $0) != nil }.map(CityEntity.init(id:))
    }

    /// The picker opens on the user's own list from the app.
    func suggestedEntities() async throws -> [CityEntity] {
        SharedStore.cityIDs.map(CityEntity.init(id:))
    }

    /// Searching reaches every city in the catalog, not just the app list.
    func entities(matching string: String) async throws -> [CityEntity] {
        CityCatalog.search(string).map { CityEntity(id: $0.id) }
    }
}

// MARK: Widget configuration (long-press → Edit Widget)

struct SelectCitiesIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Choose Cities" }
    static var description: IntentDescription {
        IntentDescription("Leave empty to show the first cities from your list in the app.")
    }

    // Per-size caps; they must be literals. Keep in sync with WidgetLimits.
    @Parameter(
        title: "Cities",
        size: [
            .systemSmall: 2,
            .systemMedium: 4,
            .systemLarge: 8,
            .systemExtraLarge: 8,
            .accessoryRectangular: 3,
            .accessoryCircular: 1,
            .accessoryInline: 2,
        ]
    )
    var cities: [CityEntity]?

    init() {}
}

enum WidgetLimits {
    static func maxCities(for family: WidgetFamily) -> Int {
        switch family {
        case .systemSmall: return 2
        case .systemMedium: return 4
        case .systemLarge, .systemExtraLarge: return 8
        case .accessoryRectangular: return 3
        case .accessoryCircular: return 1
        case .accessoryInline: return 2
        default: return 4
        }
    }

    /// Configured cities if any, otherwise the first N cities from the app list.
    static func cities(for family: WidgetFamily, configured: [CityEntity]?) -> [City] {
        let picked = (configured ?? []).compactMap(\.city)
        let source = picked.isEmpty ? listCities(for: family) : picked
        return Array(source.prefix(maxCities(for: family)))
    }

    /// The app list as a widget of this family follows it. A Lock Screen widget leaves out Local
    /// Time unless the setting says otherwise, and keeps it when it is the only city: an empty
    /// widget would tell the user to add cities they already have.
    static func listCities(for family: WidgetFamily) -> [City] {
        let list = SharedStore.cities
        guard family.isAccessory, !AppSettings.showsLocalOnLockScreen else { return list }
        let others = list.filter { !$0.isLocal }
        return others.isEmpty ? list : others
    }
}

// MARK: Interactive actions for Home Screen widgets

struct ShiftHoursIntent: AppIntent {
    static var title: LocalizedStringResource { "Shift Time" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Hours") var hours: Int

    init() {}
    init(hours: Int) { self.hours = hours }

    func perform() async throws -> some IntentResult {
        SharedStore.shiftScrub(hours: hours)
        // The preview is shared: reload every widget, not only the one that was tapped.
        SharedStore.reloadWidgets()
        return .result()
    }
}

struct SetScrubTimeIntent: AppIntent {
    static var title: LocalizedStringResource { "Preview Time" }
    static var isDiscoverable: Bool { false }

    /// Seconds since 1970; a Date parameter would be resolved in the user's calendar.
    @Parameter(title: "Target") var target: Double

    init() {}
    init(target: Date) { self.target = target.timeIntervalSince1970 }

    func perform() async throws -> some IntentResult {
        let date = Date(timeIntervalSince1970: target)
        if abs(date.timeIntervalSince(TimeMath.topOfHour(.now))) < 1 {
            SharedStore.setScrub(target: nil)
        } else {
            SharedStore.setScrub(target: date)
        }
        SharedStore.reloadWidgets()
        return .result()
    }
}

struct ToggleAnchorIntent: AppIntent {
    static var title: LocalizedStringResource { "Set Anchor City" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "City") var cityID: String

    init() {}
    init(cityID: String) { self.cityID = cityID }

    func perform() async throws -> some IntentResult {
        SharedStore.toggleAnchor(cityID)
        // The anchor is shared: other widgets showing this city follow it too.
        SharedStore.reloadWidgets()
        return .result()
    }
}

struct ResetScrubIntent: AppIntent {
    static var title: LocalizedStringResource { "Back to Now" }
    static var isDiscoverable: Bool { false }

    init() {}

    func perform() async throws -> some IntentResult {
        SharedStore.setScrub(target: nil)
        SharedStore.reloadWidgets()
        return .result()
    }
}
