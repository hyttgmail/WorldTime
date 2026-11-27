import AppKit
import SwiftUI

/// The comparison table: one row per city with its time and a 24-hour timeline. Dragging on any
/// timeline previews another moment in every row, which is what the scrubber does on iPhone.
struct MainWindow: View {
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var clock: MinuteClock
    @EnvironmentObject private var model: WindowModel
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var flight: FlightStore
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    @Environment(\.layoutDirection) private var direction
    #if DEBUG
    @Environment(\.openSettings) private var openSettings
    #endif

    /// Where the timeline column sits, measured from the rows so the scale above lines up with them.
    @State private var stripFrame = CGRect.zero
    /// The Copy Times button shows a check mark for a moment after copying.
    @State private var copied = false

    static let windowID = "main"
    private static let space = "table"

    var body: some View {
        let now = clock.now
        let shown = model.target ?? now
        VStack(spacing: 0) {
            if let route = flight.shownRoute(in: store.cities, now: now) {
                Button { model.showingFlight = true } label: { MacFlightRow(route: route) }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .help(Text("Flight"))
            }
            if !store.cities.isEmpty {
                scale(now: now)
            }
            list(now: now, shown: shown)
        }
        .coordinateSpace(.named(Self.space))
        // Two-finger horizontal swipes move the preview by steps; vertical ones still scroll.
        .background {
            HorizontalScroll { steps in model.shift(by: steps * TimelineScale.step) }
        }
        .navigationTitle(AppName.title)
        .navigationSubtitle(model.notice ?? (model.isPreviewing ? previewSummary(now: now, shown: shown) : ""))
        .toolbar { toolbar(now: now) }
        // Esc cancels the preview.
        .onExitCommand { withAnimation(.snappy) { model.reset() } }
        .frame(minWidth: 640, minHeight: 260)
        .tint(settings.accent.color)
        .onAppear {
            AppModel.shared.openMainWindow = { [openWindow] in openWindow(id: Self.windowID) }
            #if DEBUG
            // Screenshot hook: -demoOpenSettings YES
            if UserDefaults.standard.bool(forKey: "demoOpenSettings") { openSettings() }
            #endif
        }
    }

    // MARK: Scale

    /// The scale over the timeline column, with the key to the working-hours shade beside it.
    /// Controls sit at the top of the window: its bottom edge is often off screen on a Mac.
    private func scale(now: Date) -> some View {
        GeometryReader { proxy in
            // Frames are measured from the left edge; `position` counts from the leading edge.
            let fromLeft = stripFrame.midX - proxy.frame(in: .named(Self.space)).minX
            let x = direction == .rightToLeft ? proxy.size.width - fromLeft : fromLeft
            ZStack(alignment: .leading) {
                WorkHoursKey()
                    .padding(.leading, 20)
                    .accessibilityHidden(true)
                TimelineScaleHeader(now: now)
                    .frame(width: max(stripFrame.width, 1))
                    .position(x: x, y: proxy.size.height / 2)
            }
            .opacity(stripFrame.width > 0 ? 1 : 0)
        }
        .frame(height: TimelineScaleHeader.height)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    // MARK: List

    private func list(now: Date, shown: Date) -> some View {
        List(selection: $model.selection) {
            ForEach(store.cities) { city in
                CityRow(city: city, date: shown, now: now, target: model.target, shift: model.shift(at: now))
                    .onGeometryChange(for: CGRect.self) { proxy in
                        // The strip fills the row after the two fixed columns.
                        let row = proxy.frame(in: .named(Self.space))
                        let lead = CityRow.leadingWidth
                        return direction == .rightToLeft
                            ? CGRect(x: row.minX, y: 0, width: max(0, row.width - lead), height: 0)
                            : CGRect(x: row.minX + lead, y: 0, width: max(0, row.width - lead), height: 0)
                    } action: { frame in
                        if frame != stripFrame { stripFrame = frame }
                    }
            }
            .onMove { source, destination in
                store.change(undo: undoManager) { $0.move(from: source, to: destination) }
            }
        }
        .listStyle(.inset)
        .contextMenu(forSelectionType: City.ID.self) { ids in
            if !ids.isEmpty {
                if ids.count == 1, let id = ids.first, let city = store.cities.first(where: { $0.id == id }) {
                    // The anchor is the clock the preview is read on, under the window title.
                    Toggle("Set Anchor City", isOn: Binding(
                        get: { store.anchorID == id },
                        set: { _ in store.toggleAnchor(city) }
                    ))
                    Divider()
                }
                Button("Copy Times") { model.copyTimes(of: cities(ids)) }
                Divider()
                Button("Delete", role: .destructive) { remove(ids) }
            }
        }
        .onDeleteCommand { remove(model.selection) }
        // Edit > Copy copies the selected rows' times.
        .onCopyCommand {
            let selected = cities(model.selection)
            guard !selected.isEmpty else { return [] }
            return [NSItemProvider(object: WindowModel.timesText(selected, at: model.target ?? clock.now) as NSString)]
        }
        // Left and right arrows move the preview by one step, the way they move a slider.
        .background {
            ArrowKeys { right in
                let later = right != (direction == .rightToLeft)
                model.shift(by: later ? TimelineScale.step : -TimelineScale.step)
            }
        }
        .overlay {
            if store.cities.isEmpty {
                ContentUnavailableView {
                    Label("No cities yet", systemImage: "globe")
                } description: {
                    Text("Add the cities you want to compare.")
                } actions: {
                    Button("Add City") { model.showingPicker = true }
                }
            }
        }
    }

    /// The cities with these ids, in list order.
    private func cities(_ ids: Set<City.ID>) -> [City] {
        store.cities.filter { ids.contains($0.id) }
    }

    private func remove(_ ids: Set<City.ID>) {
        guard !ids.isEmpty else { return }
        store.change(undo: undoManager) { $0.remove(ids: ids) }
        model.selection.subtract(ids)
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private func toolbar(now: Date) -> some ToolbarContent {
        let offset = model.offsetMinutes(at: now)
        ToolbarItem {
            // Earlier, Now and Later, the way Calendar pairs Today with its arrows.
            ControlGroup {
                Button { withAnimation(.snappy) { model.shift(by: -60) } } label: {
                    Label("Earlier", systemImage: "chevron.backward")
                }
                .help(Text("Earlier"))
                .disabled(offset <= -WindowModel.reachMinutes)
                // Always present, like Today in Calendar; available only while previewing.
                Button("Now") { withAnimation(.snappy) { model.reset() } }
                    .disabled(!model.isPreviewing)
                    .help(Text("Back to Now"))
                Button { withAnimation(.snappy) { model.shift(by: 60) } } label: {
                    Label("Later", systemImage: "chevron.forward")
                }
                .help(Text("Later"))
                .disabled(offset >= WindowModel.reachMinutes)
            }
        }
        ToolbarSpacer(.fixed)
        ToolbarItemGroup {
            Button {
                withAnimation(.snappy) { model.previewBestMeetingTime(for: store.cities) }
            } label: {
                Label("Best Meeting Time", systemImage: "calendar.badge.clock")
            }
            .help(Text("Best Meeting Time"))
            .disabled(store.cities.count < 2)
            Button {
                model.showingFlight = true
            } label: {
                Label("Flight", systemImage: "airplane")
            }
            .help(Text("Flight"))
            .popover(isPresented: $model.showingFlight, arrowEdge: .bottom) {
                FlightPanel()
                    .environmentObject(store)
                    .environmentObject(flight)
                    .environmentObject(model)
                    .environmentObject(settings)
            }
            Button {
                model.copyTimes(of: store.cities)
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            } label: {
                Label("Copy Times", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .help(Text("Copy Times"))
            .disabled(store.cities.isEmpty)
        }
        ToolbarSpacer(.fixed)
        ToolbarItem(placement: .primaryAction) {
            Button {
                model.showingPicker = true
            } label: {
                Label("Add City", systemImage: "plus")
            }
            .help(Text("Add City"))
            // Not a sheet: on a Mac the list stays visible and usable while cities are added.
            .popover(isPresented: $model.showingPicker, arrowEdge: .bottom) {
                CityPicker(now: now, undoManager: undoManager)
                    .environmentObject(store)
            }
        }
    }

    /// "Local Time 01:20 · Tomorrow", or the same on the anchor city's clock, shown next to the
    /// window title while previewing. The day is counted from today here, as in the list.
    private func previewSummary(now: Date, shown: Date) -> String {
        let city = store.anchor ?? CityCatalog.local
        let days = TimeMath.dayOffset(shown, city.timeZone, today: now)
        return "\(city.name) \(TimeMath.shortTime(shown, city.timeZone)) · \(TimeMath.dayLabel(days))"
    }
}

/// One city: the same facts as a row on iPhone (day and offset, name, time), sized for a Mac and
/// followed by the city's timeline.
struct CityRow: View {
    let city: City
    let date: Date
    let now: Date
    let target: Date?
    let shift: Int

    /// Set on a selected row in the key window, where the row background is the accent color.
    @Environment(\.backgroundProminence) private var prominence
    /// Observed so that a change in Settings redraws the row at once, not at the next minute.
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var flight: FlightStore

    static let nameWidth: CGFloat = 190
    static let timeWidth: CGFloat = 108
    static let spacing: CGFloat = 14
    /// Everything before the timeline; the scale above the list starts after it.
    static let leadingWidth = nameWidth + timeWidth + 2 * spacing

    var body: some View {
        let tz = city.timeZone
        let onAccent = prominence == .increased
        HStack(spacing: Self.spacing) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    if settings.showsDayNight { daySymbol(tz, onAccent: onAccent) }
                    subtitle(tz)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                HStack(spacing: 5) {
                    Text(city.name)
                        .font(.title3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    marks(onAccent: onAccent)
                }
            }
            .frame(width: Self.nameWidth, alignment: .leading)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(TimeMath.clock(date, tz))
                    .font(.system(size: 26, weight: .regular))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                let meridiem = TimeMath.meridiem(date, tz)
                if !meridiem.isEmpty {
                    Text(meridiem).font(.callout)
                }
            }
            // The accent marks a preview, as on iPhone; on a selected row the text must stay legible.
            .foregroundStyle(target != nil && !onAccent ? AnyShapeStyle(settings.accent.color) : AnyShapeStyle(.primary))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: Self.timeWidth, alignment: .trailing)

            TimelineStrip(now: now, timeZone: tz, target: target, shift: shift)
                // The strip has its own background: its labels keep their colors on a selected row.
                .environment(\.backgroundProminence, .standard)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    /// The anchor dot and the flight's departure or arrival, after the name as on iPhone.
    @ViewBuilder private func marks(onAccent: Bool) -> some View {
        if store.anchorID == city.id {
            Circle()
                .fill(onAccent ? AnyShapeStyle(.primary) : AnyShapeStyle(settings.accent.color))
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

    /// Sun or moon; the shape carries the meaning and color only reinforces it.
    private func daySymbol(_ tz: TimeZone, onAccent: Bool) -> some View {
        let day = TimeMath.isDaytime(date, tz)
        return Image(systemName: day ? "sun.max.fill" : "moon.fill")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(onAccent ? AnyShapeStyle(.primary) : AnyShapeStyle(day ? Color.orange : Color.indigo))
            .accessibilityLabel(Text(day ? "Daytime" : "Night"))
    }

    /// "Today, +8h"; Local Time names its zone, in the short form where the full name does not fit.
    @ViewBuilder private func subtitle(_ tz: TimeZone) -> some View {
        if city.isLocal {
            ViewThatFits(in: .horizontal) {
                Text(city.contextLine(at: date, now: now))
                Text(city.contextLine(at: date, now: now, shortZone: true))
            }
        } else {
            Text(city.contextLine(at: date, now: now))
        }
    }
}

/// Reports unmodified left and right arrow presses in its window. The list is an outline view
/// underneath and takes those keys for collapsing rows, so `onKeyPress` never sees them.
private struct ArrowKeys: NSViewRepresentable {
    let action: (_ right: Bool) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }

    func updateNSView(_ view: Catcher, context: Context) { view.action = action }

    final class Catcher: NSView {
        var action: ((Bool) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      event.keyCode == 123 || event.keyCode == 124,
                      event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
                      // Arrows move the insertion point while a text field is being edited.
                      !(window.firstResponder is NSText) else { return event }
                self.action?(event.keyCode == 124)
                return nil
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
