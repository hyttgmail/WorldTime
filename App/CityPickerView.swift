import SwiftUI

struct CityPickerView: View {
    @EnvironmentObject private var store: CityStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                List(CityCatalog.search(query)) { city in
                    Button {
                        store.toggle(city)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(city.name).foregroundStyle(.primary)
                                Text(detail(city, now: context.date))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(TimeMath.shortTime(context.date, city.timeZone))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Image(systemName: store.contains(city) ? "checkmark.circle.fill" : "plus.circle")
                                .foregroundStyle(store.contains(city) ? Palette.accent : .secondary)
                                .font(.title3)
                        }
                    }
                }
                .listStyle(.plain)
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

    private func detail(_ city: City, now: Date) -> String {
        if city.isLocal {
            return city.timeZone.localizedName(for: .generic, locale: .current) ?? city.timeZone.identifier
        }
        return [city.countryName, TimeMath.offsetLabel(now, city.timeZone)].compactMap { $0 }.joined(separator: " · ")
    }
}
