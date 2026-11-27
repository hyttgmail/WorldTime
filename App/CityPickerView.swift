import SwiftUI

struct CityPickerView: View {
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    /// Towns and cities outside the catalog, found through Apple Maps for the current query.
    @State private var places: [City] = []
    @State private var isSearchingPlaces = false

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                // A place added from the map section stays in that section while the query stands.
                let results = CityCatalog.search(query).filter { city in !places.contains { $0.id == city.id } }
                List {
                    ForEach(sections(results), id: \.key) { section in
                        Section {
                            ForEach(section.cities) { city in
                                row(city, now: context.date)
                            }
                        } header: {
                            if !section.key.isEmpty { Text(section.key) }
                        }
                        .indexLabel(section.key)
                    }
                    if !places.isEmpty || isSearchingPlaces {
                        Section {
                            if places.isEmpty {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text("Searching…").foregroundStyle(.secondary)
                                }
                            }
                            ForEach(places) { city in
                                row(city, now: context.date)
                            }
                        } header: {
                            Text("More Places")
                        }
                    }
                }
                .listStyle(.plain)
                .indexVisible()
                .overlay {
                    if results.isEmpty, places.isEmpty, !isSearchingPlaces {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .task(id: query) { await searchPlaces() }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search cities"))
            .navigationTitle("Add City")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    /// Asks Apple Maps once the typing pauses; a new keystroke cancels the wait and the request.
    private func searchPlaces() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard #available(iOS 18.0, *), text.count >= 2 else {
            places = []
            isSearchingPlaces = false
            return
        }
        isSearchingPlaces = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let found = await PlaceSearch.cities(matching: text)
        guard !Task.isCancelled else { return }
        places = found
        isSearchingPlaces = false
    }

    private func row(_ city: City, now: Date) -> some View {
        let added = store.contains(city)
        return Button {
            store.toggle(city)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(city.name)
                        .foregroundStyle(.primary)
                    Text(detail(city, now: now))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(TimeMath.shortTime(now, city.timeZone))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(settings.accent.color)
                    .opacity(added ? 1 : 0)
                    .frame(width: 20)
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(added ? .isSelected : [])
    }

    private func detail(_ city: City, now: Date) -> String {
        if city.isLocal {
            // French, Spanish and others name zones in lower case ("heure du Pacifique"); here it starts a line.
            let zone = TimeMath.zoneName(city.timeZone, at: now)
            return zone.prefix(1).uppercased(with: .current) + zone.dropFirst()
        }
        return [city.countryName, TimeMath.offsetLabel(now, city.timeZone)].compactMap { $0 }.joined(separator: " · ")
    }

    private struct CitySection {
        let key: String
        let cities: [City]
    }

    /// Local time first (no header), then the sections and order the system uses for the app's
    /// language: A–Z, pinyin initials for Chinese, kana rows for Japanese, and so on.
    private func sections(_ cities: [City]) -> [CitySection] {
        let collation = UILocalizedIndexedCollation.current()
        let name = #selector(getter: IndexedCity.name)
        var buckets = Array(repeating: [IndexedCity](), count: collation.sectionTitles.count)
        for city in cities where !city.isLocal {
            let item = IndexedCity(city)
            buckets[collation.section(for: item, collationStringSelector: name)].append(item)
        }
        let local = cities.filter(\.isLocal)
        var result = local.isEmpty ? [] : [CitySection(key: "", cities: local)]
        // A hundred cities leave many of a language's sections empty.
        for (index, bucket) in buckets.enumerated() where !bucket.isEmpty {
            let sorted = collation.sortedArray(from: bucket, collationStringSelector: name) as? [IndexedCity] ?? bucket
            result.append(CitySection(key: collation.sectionTitles[index], cities: sorted.map(\.city)))
        }
        return result
    }
}

/// `UILocalizedIndexedCollation` reads the string to sort by through an Objective-C selector.
private final class IndexedCity: NSObject {
    let city: City
    @objc let name: String

    init(_ city: City) {
        self.city = city
        name = city.name
    }
}

private extension View {
    /// Section index letter on iOS 26+.
    @ViewBuilder
    func indexLabel(_ key: String) -> some View {
        if #available(iOS 26.0, *), !key.isEmpty {
            self.sectionIndexLabel(key)
        } else {
            self
        }
    }

    @ViewBuilder
    func indexVisible() -> some View {
        if #available(iOS 26.0, *) {
            self.listSectionIndexVisibility(.visible)
        } else {
            self
        }
    }
}
