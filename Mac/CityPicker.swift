import SwiftUI

/// Search and tick cities, in a popover under the Add button. Several cities can be added in one
/// go; it closes when the user clicks elsewhere.
struct CityPicker: View {
    @EnvironmentObject private var store: CityStore
    let now: Date
    /// The main window's undo manager: the popover is a window of its own.
    let undoManager: UndoManager?

    @State private var query = CityPicker.initialQuery
    @FocusState private var searchFocused: Bool

    var body: some View {
        let results = CityCatalog.search(query)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search cities", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Divider()
            List {
                ForEach(results) { city in
                    row(city)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .frame(width: 340, height: 420)
        .onAppear { searchFocused = true }
    }

    private func row(_ city: City) -> some View {
        let isOn = Binding(
            get: { store.contains(city) },
            set: { _ in store.change(undo: undoManager) { $0.toggle(city) } }
        )
        return Toggle(isOn: isOn) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(city.name)
                    Text(detail(city))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                Text(TimeMath.shortTime(now, city.timeZone))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .toggleStyle(.checkbox)
    }

    private static var initialQuery: String {
        #if DEBUG
        // Screenshot hook: -demoQuery tok
        return UserDefaults.standard.string(forKey: "demoQuery") ?? ""
        #else
        return ""
        #endif
    }

    /// "Japan · +17h"; Local Time shows the name of its zone.
    private func detail(_ city: City) -> String {
        if city.isLocal {
            // French, Spanish and others name zones in lower case; here the name starts a line.
            let zone = TimeMath.zoneName(city.timeZone, at: now)
            return zone.prefix(1).uppercased(with: .current) + zone.dropFirst()
        }
        return [city.countryName, TimeMath.offsetLabel(now, city.timeZone)].compactMap { $0 }.joined(separator: " · ")
    }
}
