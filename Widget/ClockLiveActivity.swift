import ActivityKit
import SwiftUI
import WidgetKit

/// PROBE, to be replaced by the real layout: answers one question on a locked device, namely
/// which kinds of time text keep advancing in a Live Activity while the app sends no update.
@available(iOS 18.0, *)
struct ClockLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClockActivityAttributes.self) { context in
            ProbeBanner(state: context.state)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ProbeBanner(state: context.state)
                }
            } compactLeading: {
                Text(.currentDate, format: ProbeFormat.seconds(.current))
                    .monospacedDigit()
            } compactTrailing: {
                Text(Date(), format: ProbeFormat.seconds(.current))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } minimal: {
                Image(systemName: "clock")
            }
        }
    }
}

@available(iOS 18.0, *)
private enum ProbeFormat {
    static func seconds(_ tz: TimeZone) -> Date.FormatStyle {
        var style = Date.FormatStyle().hour().minute().second()
        style.timeZone = tz
        return style
    }

    static func minutes(_ tz: TimeZone) -> Date.FormatStyle {
        var style = Date.FormatStyle().hour().minute()
        style.timeZone = tz
        return style
    }
}

@available(iOS 18.0, *)
private struct ProbeBanner: View {
    let state: ClockActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            row("auto, seconds") { Text(.currentDate, format: ProbeFormat.seconds(.current)) }
            row("auto, minutes") { Text(.currentDate, format: ProbeFormat.minutes(.current)) }
            row("fixed at render") { Text(Date(), format: ProbeFormat.seconds(.current)) }
            row("since render") { Text(Date(), style: .timer) }
            ForEach(state.cities) { city in
                // The style's own time zone, then the environment's: which one the system honours.
                row(city.name + ", style") { Text(.currentDate, format: ProbeFormat.minutes(city.timeZone)) }
                row(city.name + ", env") { Text(.currentDate, format: ProbeFormat.minutes(.current)) }
                    .environment(\.timeZone, city.timeZone)
            }
        }
        .font(.system(size: 12, weight: .medium))
    }

    private func row(_ label: String, @ViewBuilder value: () -> Text) -> some View {
        HStack {
            Text(verbatim: label).foregroundStyle(.secondary)
            Spacer()
            value().monospacedDigit()
        }
    }
}
