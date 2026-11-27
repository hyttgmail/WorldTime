import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var scrub: ScrubModel
    @EnvironmentObject private var flight: FlightStore
    @EnvironmentObject private var liveClock: LiveClock
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showingFlight = ContentView.initialShowFlight
    @State private var showingPicker = ContentView.initialShowPicker
    @State private var showingSettings = ContentView.initialShowSettings
    @State private var showingWidgetPreview = ContentView.initialShowWidgetPreview

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let now = context.date
                arranged(now: now)
            }
            .navigationTitle("World Time")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { previewBestMeetingTime() } label: { Label("Best Meeting Time", systemImage: "calendar.badge.clock") }
                            .disabled(store.cities.count < 2)
                        Button { showingFlight = true } label: { Label("Flight", systemImage: "airplane") }
                        Button { showingWidgetPreview = true } label: { Label("Widget Preview", systemImage: "rectangle.3.group") }
                        if liveClock.isAvailable {
                            // The cities on the Lock Screen and in the Dynamic Island, for up to eight hours.
                            Toggle(isOn: Binding(get: { liveClock.isRunning }, set: { liveClock.setRunning($0) })) {
                                Label("Live Activities", systemImage: "lock.iphone")
                            }
                        }
                        Divider()
                        Button { showingSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                    } label: {
                        Label("More", systemImage: "ellipsis")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // Title and symbol: on iPhone Duo the bar can move to a vertical edge,
                    // and the HIG asks for both on every item that isn't text-only.
                    Button { showingPicker = true } label: { Label("Add City", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingPicker) {
                CityPickerView()
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showingWidgetPreview) {
                WidgetPreviewView()
            }
            .sheet(isPresented: $showingFlight) {
                FlightView()
            }
        }
    }

    /// Jumps the preview to the hour, within the coming day, at which the listed cities overlap
    /// best in working and waking hours.
    private func previewBestMeetingTime() {
        let now = Date()
        let best = MeetingFinder.bestHour(for: store.cities, now: now)
        withAnimation(.snappy) {
            // The current hour is the best: that is now, not a preview of a few minutes ago.
            if best <= now { scrub.reset() } else { scrub.setTarget(best, now: now) }
            scrub.announce(String(localized: "Best overlap of working hours"))
        }
    }

    /// A wide window has room for a second column: an iPad, or an iPhone on its side, where the
    /// floating scrubber would leave about two rows of the list in view.
    private var isWide: Bool {
        horizontalSizeClass == .regular || verticalSizeClass == .compact
    }

    /// Narrow: the list with the scrubber floating over its bottom edge.
    /// Wide: the list beside the overview pane, which holds the scrubber. The two halves are
    /// equal, so the fold of an open iPhone Duo falls on the divider.
    // The narrow form is a scroll-edge bottom bar rather than an overlay ArrangementView
    // (iOS 27.1+), which by default pins the panel to the top and does not inset the list. The
    // fold of a partly folded iPhone Duo is handled by `avoidingFold()` instead.
    @ViewBuilder private func arranged(now: Date) -> some View {
        if isWide {
            HStack(spacing: 0) {
                cityList(now: now)
                    .frame(maxWidth: .infinity)
                Divider()
                OverviewPane(now: now)
                    .frame(maxWidth: .infinity)
            }
        } else {
            cityList(now: now).bottomBar {
                ScrubberPanel(now: now)
                    .avoidingFold()
            }
        }
    }

    private func cityList(now: Date) -> some View {
        let target = scrub.target(at: now)
        let route = flight.shownRoute(in: store.cities, now: now)
        return List {
            if let route {
                Button { showingFlight = true } label: { FlightRow(route: route) }
                    .buttonStyle(.plain)
            }
            ForEach(store.cities) { city in
                CityRow(city: city, date: target ?? now, now: now, isPreviewing: target != nil)
            }
            .onDelete(perform: store.remove)
            .onMove(perform: store.move)

            if !store.cities.isEmpty {
                Text("Widgets show the first cities in this list: Small 2, Medium 4, Large 8, Lock Screen 1–3. Drag to reorder, or long-press a widget and choose Edit Widget to pick its own cities.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                    .padding(.top, 8)
                if !settings.showsLocalOnLockScreen, store.cities.contains(where: \.isLocal), store.cities.count > 1 {
                    Text("Lock Screen widgets leave out Local Time. You can change this in Settings.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                }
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
    }

    private static var initialShowPicker: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "demoShowPicker")
        #else
        return false
        #endif
    }

    private static var initialShowFlight: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "demoShowFlight")
        #else
        return false
        #endif
    }

    private static var initialShowWidgetPreview: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "demoShowWidgetPreview")
        #else
        return false
        #endif
    }

    private static var initialShowSettings: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "demoShowSettings")
        #else
        return false
        #endif
    }
}

/// One city, laid out like the system Clock app: context line above the name, large time trailing.
struct CityRow: View {
    let city: City
    let date: Date
    let now: Date
    let isPreviewing: Bool
    /// Observed so that a change in Settings redraws the row at once, not at the next minute.
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var flight: FlightStore
    @Environment(\.editMode) private var editMode

    /// Tapping a row makes its city the anchor: the clock the scrubber's summary is read on.
    var body: some View {
        let isAnchor = store.anchorID == city.id
        Button {
            // While editing, a tap belongs to the delete and reorder controls.
            guard editMode?.wrappedValue.isEditing != true else { return }
            withAnimation(.snappy) { store.toggleAnchor(city) }
        } label: {
            content(isAnchor: isAnchor)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isAnchor ? .isSelected : [])
        .accessibilityHint(Text("Reads the preview on this city's clock"))
    }

    private func content(isAnchor: Bool) -> some View {
        let tz = city.timeZone
        let offset = TimeMath.dayOffset(date, tz, today: now)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if settings.showsDayNight { AppDayNightSymbol(date: date, tz: tz) }
                    subtitle(offset: offset, tz: tz)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                HStack(spacing: 6) {
                    Text(city.name)
                        .font(.title2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if isAnchor {
                        Circle()
                            .fill(settings.accent.color)
                            .frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                    }
                    if let route = flight.shownRoute(in: store.cities, now: now) {
                        if route.from.id == city.id {
                            Image(systemName: "airplane.departure")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel(Text("Departure"))
                        } else if route.to.id == city.id {
                            Image(systemName: "airplane.arrival")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel(Text("Arrival"))
                        }
                    }
                }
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
            .foregroundStyle(isPreviewing ? settings.accent.color : .primary)
            .lineLimit(1)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "Today, +8h" / "Tomorrow, −9:30"; the local row shows its time zone name instead: in full,
    /// in full a size smaller, or in the short form, whichever fits first.
    @ViewBuilder private func subtitle(offset: Int, tz: TimeZone) -> some View {
        let day = TimeMath.dayLabel(offset)
        if city.isLocal {
            let full = TimeMath.dayAndZone(day, TimeMath.zoneName(tz, at: date))
            ViewThatFits(in: .horizontal) {
                Text(full)
                Text(full).font(.footnote)
                Text(TimeMath.dayAndZone(day, TimeMath.zoneName(tz, at: date, short: true)))
            }
        } else {
            Text(TimeMath.dayAndZone(day, TimeMath.offsetLabel(date, tz)))
        }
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
