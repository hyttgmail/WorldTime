import SwiftUI

/// App-side owner of the city list; every change is written to the shared defaults and widgets reload.
@MainActor
final class CityStore: ObservableObject {
    @Published private(set) var cities: [City]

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

    func toggle(_ city: City) {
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
        SharedStore.reloadWidgets()
    }
}
