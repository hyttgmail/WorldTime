import SwiftUI

struct CityPickerView: View {
    @EnvironmentObject private var store: CityStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let results = CityCatalog.search(query)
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
                }
                .listStyle(.plain)
                .indexVisible()
                .overlay {
                    if results.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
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
                    .foregroundStyle(Palette.accent)
                    .opacity(added ? 1 : 0)
                    .frame(width: 20)
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(added ? .isSelected : [])
    }

    private func detail(_ city: City, now: Date) -> String {
        if city.isLocal {
            return city.timeZone.localizedName(for: .generic, locale: .current) ?? city.timeZone.identifier
        }
        return [city.countryName, TimeMath.offsetLabel(now, city.timeZone)].compactMap { $0 }.joined(separator: " · ")
    }

    private struct CitySection {
        let key: String
        let cities: [City]
    }

    /// Local time first (no header), then A–Z by English name or by pinyin for Chinese names.
    private func sections(_ cities: [City]) -> [CitySection] {
        let local = cities.filter(\.isLocal)
        let rest = cities.filter { !$0.isLocal }
        let grouped = Dictionary(grouping: rest, by: Self.indexKey)
        var result = local.isEmpty ? [] : [CitySection(key: "", cities: local)]
        for key in grouped.keys.sorted() {
            let sorted = grouped[key]!.sorted { Self.sortKey($0) < Self.sortKey($1) }
            result.append(CitySection(key: key, cities: sorted))
        }
        return result
    }

    private static func sortKey(_ city: City) -> String {
        let base = L10n.isChinese
            ? (city.nameZH.applyingTransform(.mandarinToLatin, reverse: false) ?? city.nameEN)
            : city.nameEN
        return base.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    private static func indexKey(_ city: City) -> String {
        let first = sortKey(city).first.map { String($0).uppercased() } ?? "#"
        return first.range(of: "[A-Z]", options: .regularExpression) != nil ? first : "#"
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
