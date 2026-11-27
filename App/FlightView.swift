import SwiftUI

/// Plans one flight: from, to, departure and duration give the landing time on the clock of
/// the place it lands in.
struct FlightView: View {
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var flight: FlightStore
    @EnvironmentObject private var scrub: ScrubModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if store.cities.count < 2 {
                    Section {
                        Text("Add at least two cities to plan a flight.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        Toggle("Show Flight in List", isOn: $flight.plan.isShown)
                    }
                    routeSection
                    if let route = flight.route(in: store.cities) {
                        arrivalSection(route)
                    }
                }
            }
            .navigationTitle("Flight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { flight.fill(from: store.cities) }
    }

    private var routeSection: some View {
        let from = store.cities.first { $0.id == flight.plan.fromID }
        return Section {
            Picker("From", selection: $flight.plan.fromID) {
                ForEach(store.cities) { Text($0.name).tag($0.id) }
            }
            Picker("To", selection: $flight.plan.toID) {
                ForEach(store.cities.filter { $0.id != flight.plan.fromID }) { Text($0.name).tag($0.id) }
            }
            DatePicker(selection: $flight.plan.departure, displayedComponents: [.date, .hourAndMinute]) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Departure")
                    // The picker runs on the departure city's clock, and says so.
                    if let from {
                        Text(from.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .environment(\.timeZone, from?.timeZone ?? .current)
            .environment(\.locale, TimeMath.settingLocale)
            // The value sits under the label, not beside it: next to a stepper a long word for
            // "Duration" would be broken in the middle.
            Stepper(value: hours, in: 0...23) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Duration")
                    Text(durationText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Stepper(value: minutes, in: (flight.plan.durationMinutes < 60 ? 5 : 0)...55, step: 5) {
                Text(Duration.seconds((flight.plan.durationMinutes % 60) * 60).formatted(.units(allowed: [.minutes], width: .wide)))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .onChange(of: flight.plan.fromID) { _, _ in flight.fill(from: store.cities) }
    }

    private func arrivalSection(_ route: FlightRoute) -> some View {
        let now = Date()
        let reach = TimeInterval(ScrubModel.rangeMinutes) * 60
        let inReach = abs(route.arrival.timeIntervalSince(now)) <= reach
        return Section {
            LabeledContent(route.from.name) {
                Text(TimeMath.shortTime(route.departure, route.from.timeZone)).monospacedDigit()
            }
            LabeledContent {
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(TimeMath.shortTime(route.arrival, route.to.timeZone))
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        if route.dayDifference != 0 {
                            Text(TimeMath.signed(route.dayDifference))
                                .font(.footnote.weight(.semibold))
                        }
                    }
                    Text(TimeMath.shortDate(route.arrival, route.to.timeZone))
                        .font(.footnote)
                }
            } label: {
                Text(route.to.name)
            }
            Button("Preview Arrival") {
                scrub.setTarget(route.arrival, now: now)
                dismiss()
            }
            .disabled(!inReach)
        } header: {
            Text("Arrival")
        } footer: {
            if !inReach { Text("The preview reaches one day from now.") }
        }
    }

    private var hours: Binding<Int> {
        Binding(
            get: { flight.plan.durationMinutes / 60 },
            // Never down to nothing: a flight takes at least five minutes.
            set: { flight.plan.durationMinutes = max(5, $0 * 60 + flight.plan.durationMinutes % 60) }
        )
    }

    private var minutes: Binding<Int> {
        Binding(
            get: { flight.plan.durationMinutes % 60 },
            set: { flight.plan.durationMinutes = max(5, (flight.plan.durationMinutes / 60) * 60 + $0) }
        )
    }

    private var durationText: String {
        Duration.seconds(flight.plan.durationMinutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }
}

/// The flight above the city list: route on one line, times and duration on the next.
struct FlightRow: View {
    let route: FlightRoute
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: "airplane")
                    .foregroundStyle(settings.accent.color)
                Text(route.from.name)
                Image(systemName: "arrow.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(route.to.name)
            }
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            HStack(spacing: 5) {
                Text(TimeMath.shortTime(route.departure, route.from.timeZone))
                Image(systemName: "arrow.forward").font(.caption2.weight(.semibold))
                Text(TimeMath.shortTime(route.arrival, route.to.timeZone))
                if route.dayDifference != 0 { Text(TimeMath.signed(route.dayDifference)) }
                Text(verbatim: "·")
                Text(route.durationText)
            }
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
