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
                    ForEach(store.cities) { city in
                        CityRow(city: city, date: shown, now: now, isPreviewing: offsetMinutes != 0)
                    }
                    .onDelete(perform: store.remove)
                    .onMove(perform: store.move)

                    if !store.cities.isEmpty {
                        Text("Widgets show the first cities in this list: Small 2, Medium 4, Large 8, Lock Screen 1–3. Drag to reorder, or long-press a widget and choose Edit Widget to pick its own cities.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .listRowSeparator(.hidden)
                            .padding(.top, 8)
                    }
                }
                .listStyle(.plain)
                .overlay {
                    if store.cities.isEmpty {
                        ContentUnavailableView {
                            Label("No cities yet", systemImage: "globe")
                        } description: {
                            Text("Add the cities you want to compare.")
                        } actions: {
                            Button("Add City") { showingPicker = true }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
                .bottomBar {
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

/// One city, laid out like the system Clock app: context line above the name, large time trailing.
struct CityRow: View {
    let city: City
    let date: Date
    let now: Date
    let isPreviewing: Bool

    var body: some View {
        let tz = city.timeZone
        let offset = TimeMath.dayOffset(date, tz, today: now)
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    AppDayNightSymbol(date: date, tz: tz)
                    Text(subtitle(offset: offset, tz: tz))
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Text(city.name)
                    .font(.title2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(TimeMath.clock(date, tz))
                    .font(.system(size: 44, weight: .regular))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                let meridiem = TimeMath.meridiem(date, tz)
                if !meridiem.isEmpty {
                    Text(meridiem).font(.title3)
                }
            }
            .foregroundStyle(isPreviewing ? Palette.accent : .primary)
            .lineLimit(1)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    /// "Today, +8 hrs" / "Tomorrow, −9:30"; the local row shows its time zone name instead.
    private func subtitle(offset: Int, tz: TimeZone) -> String {
        let day = TimeMath.dayLabel(offset)
        if city.isLocal {
            let zone = tz.localizedName(for: .generic, locale: .current) ?? tz.identifier
            return L10n.isChinese ? "\(day)，\(zone)" : "\(day), \(zone)"
        }
        let diff = TimeMath.offsetLabel(date, tz)
        return L10n.isChinese ? "\(day)，\(diff)" : "\(day), \(diff)"
    }
}

/// Sun or moon in the app list; the symbol shape carries the meaning, color only reinforces it.
struct AppDayNightSymbol: View {
    let date: Date
    let tz: TimeZone

    var body: some View {
        let day = TimeMath.isDaytime(date, tz)
        Image(systemName: day ? "sun.max.fill" : "moon.fill")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(day ? Color.orange : Color.indigo)
            .accessibilityLabel(Text(day ? "Daytime" : "Night"))
    }
}

extension View {
    /// Liquid Glass panel on iOS 26+, regular material before that.
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    /// Bottom bar that participates in the scroll edge effect on iOS 26+.
    @ViewBuilder
    func bottomBar<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if #available(iOS 26.0, *) {
            self.safeAreaBar(edge: .bottom) { content() }
        } else {
            self.safeAreaInset(edge: .bottom) { content() }
        }
    }
}
