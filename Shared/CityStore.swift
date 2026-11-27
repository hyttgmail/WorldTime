import SwiftUI

/// App-side owner of the city list; every change is written to the shared defaults and widgets reload.
@MainActor
final class CityStore: ObservableObject {
    @Published private(set) var cities: [City]
    /// See `SharedStore.anchorID`; nil is local time.
    @Published private(set) var anchorID: String? = SharedStore.anchorID

    init() {
        #if DEBUG
        // Screenshot hook: -demoCities "local,beijing,london"
        if let ids = UserDefaults.standard.string(forKey: "demoCities") {
            SharedStore.cityIDs = ids.split(separator: ",").map(String.init)
        }
        #endif
        cities = SharedStore.cities
    }

    func contains(_ city: City) -> Bool { cities.contains { $0.id == city.id } }

    /// The anchor city; a widget may have picked one that is not in the list.
    var anchor: City? { anchorID.flatMap(CityCatalog.city(id:)) }

    func toggleAnchor(_ city: City) {
        SharedStore.toggleAnchor(city.id)
        anchorID = SharedStore.anchorID
        SharedStore.reloadWidgets()
    }

    /// A widget may have changed the anchor while the app was away.
    func reloadAnchor() {
        anchorID = SharedStore.anchorID
    }

    func toggle(_ city: City) {
        // A place from a map search is recorded before its id goes into the list.
        if city.isCustom { CustomCities.add(city) }
        if contains(city) { cities.removeAll { $0.id == city.id } } else { cities.append(city) }
        save()
    }

    func remove(at offsets: IndexSet) {
        cities.remove(atOffsets: offsets)
        save()
    }

    func remove(ids: Set<City.ID>) {
        cities.removeAll { ids.contains($0.id) }
        save()
    }

    func move(from source: IndexSet, to destination: Int) {
        cities.move(fromOffsets: source, toOffset: destination)
        save()
    }

    /// Puts back an earlier list, for undo.
    func restore(_ list: [City]) {
        cities = list
        save()
    }

    private func save() {
        SharedStore.cityIDs = cities.map(\.id)
        // An anchor that left the list goes with it.
        if let anchorID, !cities.contains(where: { $0.id == anchorID }) {
            SharedStore.anchorID = nil
            self.anchorID = nil
        }
        SharedStore.reloadWidgets()
    }
}
