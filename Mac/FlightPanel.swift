import SwiftUI

/// Plans one flight, as the Flight page does on iPhone: from, to, departure and duration give the
/// landing time on the clock of the place it lands in. Shown in a popover under the toolbar button.
struct FlightPanel: View {
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var flight: FlightStore
    @EnvironmentObject private var model: WindowModel

    var body: some View {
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
        .formStyle(.grouped)
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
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
        let reach = TimeInterval(WindowModel.reachMinutes) * 60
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
            HStack {
                Spacer()
                Button("Preview Arrival") {
                    withAnimation(.snappy) { model.preview(route.arrival) }
                    model.showingFlight = false
                }
                .disabled(!inReach)
            }
        } header: {
            Text("Arrival")
        } footer: {
            if !inReach {
                Text("The preview reaches one day from now.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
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

/// The flight above the table: route, then times and duration, on one line.
struct MacFlightRow: View {
    let route: FlightRoute
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "airplane")
                .foregroundStyle(settings.accent.color)
            Text(route.from.name)
            Image(systemName: "arrow.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(route.to.name)
            Spacer(minLength: 12)
            HStack(spacing: 5) {
                Text(TimeMath.shortTime(route.departure, route.from.timeZone))
                Image(systemName: "arrow.forward").font(.caption2.weight(.semibold))
                Text(TimeMath.shortTime(route.arrival, route.to.timeZone))
                if route.dayDifference != 0 { Text(TimeMath.signed(route.dayDifference)) }
                Text(verbatim: "·")
                Text(route.durationText)
            }
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .font(.headline)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(settings.accent.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
