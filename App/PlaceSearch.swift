import MapKit
import os

/// Looks up towns and cities outside the built-in catalog through Apple Maps.
/// iOS 18 and later only: the address filter is what keeps streets and businesses out, and
/// without it a street would be offered as a city.
@available(iOS 18.0, *)
enum PlaceSearch {
    static func cities(matching query: String) async -> [City] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = .address
        request.addressFilter = MKAddressFilter(including: .locality)
        let response: MKLocalSearch.Response
        do {
            response = try await MKLocalSearch(request: request).start()
        } catch {
            // Offline, or nothing found: the picker simply shows no map section.
            Logger(subsystem: "com.alphapengwang.worldtime", category: "places")
                .notice("No map results: \(String(describing: error), privacy: .public)")
            return []
        }

        let known = CityCatalog.sorted
        var found: [City] = []
        for item in response.mapItems.prefix(8) {
            guard let zone = item.timeZone,
                  let name = item.placemark.locality ?? item.name, !name.isEmpty else { continue }
            let city = City.custom(name: name, region: item.placemark.isoCountryCode, timeZone: zone)
            // Leave out what the list above already offers: a catalog city under the same name,
            // or this very place, added earlier.
            let isKnown = known.contains { other in
                other.id == city.id || (other.tzID == city.tzID
                    && [other.name, other.nameEN].contains { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame })
            }
            if !isKnown, !found.contains(where: { $0.id == city.id }) { found.append(city) }
        }
        return found
    }
}
