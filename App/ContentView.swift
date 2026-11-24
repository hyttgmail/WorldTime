import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: CityStore
    @State private var showingPicker = ContentView.initialShowPicker
    /// Minutes from now chosen on the scrubber; 0 means live time. Local to the app on purpose.
    @State private var offsetMinutes: Int = ContentView.initialOffset

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let now = context.date
                let shown = now.addingTimeInterval(TimeInterval(offsetMinutes) * 60)
                List {
                    Section {
                        ForEach(store.cities) { city in
                            CityRow(city: city, date: shown, now: now, isScrubbing: offsetMinutes != 0)
                        }
                        .onDelete(perform: store.remove)
                        .onMove(perform: store.move)
                    } footer: {
                        Text("Widgets show the first cities in this list: Small 2, Medium 4, Large 8, Lock Screen 1–3. Drag to reorder, or long-press a widget and choose Edit Widget to pick its own cities.")
                    }
                }
                .overlay {
                    if store.cities.isEmpty {
                        ContentUnavailableView {
                            Label("No cities yet", systemImage: "globe")
                        } actions: {
                            Button("Add City") { showingPicker = true }
                        }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    ScrubberPanel(now: now, offsetMinutes: $offsetMinutes)
                }
            }
            .navigationTitle("World Time")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingPicker = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel(Text("Add City"))
                }
            }
            .sheet(isPresented: $showingPicker) {
                CityPickerView()
            }
        }
    }

    private static var initialShowPicker: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "demoShowPicker")
        #else
        return false
        #endif
    }

    private static var initialOffset: Int {
        #if DEBUG
        return UserDefaults.standard.integer(forKey: "demoScrubMinutes")
        #else
        return 0
        #endif
    }
}

struct CityRow: View {
    let city: City
    let date: Date
    let now: Date
    let isScrubbing: Bool

    var body: some View {
        let tz = city.timeZone
        let offset = TimeMath.dayOffset(date, tz, today: now)
        HStack(spacing: 12) {
            DayNightIcon(date: date, tz: tz)
                .font(.title3)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(city.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle(offset: offset, tz: tz))
                    .font(.subheadline)
                    .foregroundStyle(offset == 0 ? Color.secondary : Palette.base)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(TimeMath.clock(date, tz))
                    .font(.system(size: 34, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(TimeMath.meridiem(date, tz))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(isScrubbing ? Palette.accent : .primary)
            .lineLimit(1)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func subtitle(offset: Int, tz: TimeZone) -> String {
        let day = TimeMath.dayLabel(offset)
        if city.isLocal {
            return [day, tz.localizedName(for: .generic, locale: .current)].compactMap { $0 }.joined(separator: " · ")
        }
        return "\(day) · \(TimeMath.offsetLabel(date, tz))"
    }
}
