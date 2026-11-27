import AppKit
import SwiftUI

/// What the menu bar item shows. Like the widgets on iPhone it follows the order of the list, so
/// reordering the list is how a city is chosen.
enum MenuBarSettings {
    static let showsItemKey = "showsMenuBarItem"
    static let cityCountKey = "menuBarCityCount"
    /// Same cap as the inline Lock Screen widget: two times are about 200 points of menu bar.
    static let maxCities = 2

    /// The first cities of the list. Local Time is skipped: the system clock sits next to the item.
    static func cities(from list: [City], count: Int) -> [City] {
        Array(list.filter { !$0.isLocal }.prefix(max(0, min(count, maxCities))))
    }
}

/// The item itself: "☾ TYO 21:41", the format of the inline Lock Screen widget. Always live time:
/// a glance at the menu bar must not read a preview as the time it is.
// Driven by values from the app's minute clock. A TimelineView here spins the app at full CPU and
// the item never appears (macOS 27.2), and a Label shows only its icon.
struct MenuBarLabel: View {
    let cities: [City]
    let now: Date
    let count: Int
    let showsDayNight: Bool

    var body: some View {
        let shown = MenuBarSettings.cities(from: cities, count: count)
        if shown.isEmpty {
            Image(systemName: "globe")
                .accessibilityLabel(Text("World Time"))
        } else {
            // One city has room for its sun or moon; two need every point for text.
            if shown.count == 1, showsDayNight, let city = shown.first {
                Image(systemName: TimeMath.isDaytime(now, city.timeZone) ? "sun.max.fill" : "moon.fill")
            }
            Text(shown.map { "\($0.shortName) \(TimeMath.shortTime(now, $0.timeZone))" }.joined(separator: " · "))
        }
    }
}

/// The panel under the item: every city at the previewed moment, a timeline to preview another
/// one without opening the window, and the way into the window. The preview is the window's own.
struct MenuBarPanel: View {
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var clock: MinuteClock
    @EnvironmentObject private var model: WindowModel
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.openWindow) private var openWindow
    @State private var hovered: City.ID?
    @State private var copied = false

    static let width: CGFloat = 360

    var body: some View {
        let now = clock.now
        let shown = model.target ?? now
        VStack(spacing: 0) {
            if store.cities.isEmpty {
                Text("Add the cities you want to compare.")
                    .foregroundStyle(.secondary)
                    .padding(16)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(store.cities) { city in
                            row(city, shown: shown, now: now)
                        }
                    }
                    .padding(5)
                }
                // As tall as the list, up to about eight cities.
                .frame(maxHeight: 400)
                .fixedSize(horizontal: false, vertical: true)
                Divider()
                scrubber(now: now)
            }
            Divider()
            footer
        }
        .frame(width: Self.width)
        .background {
            HorizontalScroll { steps in model.shift(by: steps * TimelineScale.step) }
        }
        .tint(settings.accent.color)
    }

    private func row(_ city: City, shown: Date, now: Date) -> some View {
        let tz = city.timeZone
        return Button { show(city) } label: {
            HStack(spacing: 8) {
                if settings.showsDayNight {
                    let day = TimeMath.isDaytime(shown, tz)
                    Image(systemName: day ? "sun.max.fill" : "moon.fill")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(day ? Color.orange : Color.indigo)
                        .frame(width: 18)
                        .accessibilityLabel(Text(day ? "Daytime" : "Night"))
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(city.name)
                            .fontWeight(.medium)
                        if store.anchorID == city.id {
                            Circle()
                                .fill(settings.accent.color)
                                .frame(width: 6, height: 6)
                                .accessibilityHidden(true)
                        }
                    }
                    Text(city.contextLine(at: shown, now: now, shortZone: true))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                Text(TimeMath.shortTime(shown, tz))
                    .font(.title3)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(model.isPreviewing ? settings.accent.color : .primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(hovered == city.id ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = city.id } else if hovered == city.id { hovered = nil }
        }
        .accessibilityElement(children: .combine)
    }

    /// One timeline, on the anchor city's clock (Local Time without one), under the shared scale.
    private func scrubber(now: Date) -> some View {
        let reference = store.anchor ?? CityCatalog.local
        let offset = model.offsetMinutes(at: now)
        return VStack(spacing: 2) {
            TimelineScaleHeader(now: now)
            TimelineStrip(now: now, timeZone: reference.timeZone, target: model.target, shift: model.shift(at: now))
            HStack {
                Text(reference.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                ControlGroup {
                    Button { withAnimation(.snappy) { model.shift(by: -60) } } label: {
                        Label("Earlier", systemImage: "chevron.backward")
                    }
                    .help(Text("Earlier"))
                    .disabled(offset <= -WindowModel.reachMinutes)
                    Button("Now") { withAnimation(.snappy) { model.reset() } }
                        .disabled(!model.isPreviewing)
                        .help(Text("Back to Now"))
                    Button { withAnimation(.snappy) { model.shift(by: 60) } } label: {
                        Label("Later", systemImage: "chevron.forward")
                    }
                    .help(Text("Later"))
                    .disabled(offset >= WindowModel.reachMinutes)
                }
                .controlSize(.small)
                .fixedSize()
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var footer: some View {
        HStack(spacing: 2) {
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
            .disabled(store.cities.isEmpty)
            Spacer()
            Button { show(nil) } label: {
                Label("Open World Time", systemImage: "macwindow").labelStyle(.iconOnly)
            }
            .help(Text("Open World Time"))
            SettingsLink {
                Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly)
            }
            .help(Text("Settings"))
            Button { NSApp.terminate(nil) } label: {
                Label("Quit WorldTime", systemImage: "power").labelStyle(.iconOnly)
            }
            .help(Text("Quit WorldTime"))
        }
        .buttonStyle(.accessoryBar)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func show(_ city: City?) {
        AppModel.shared.openMainWindow = { [openWindow] in openWindow(id: MainWindow.windowID) }
        AppModel.shared.showMainWindow(selecting: city)
    }
}

/// The Dock menu lists the same times: the system hides menu bar items when space runs out, and
/// the Dock icon is always there.
@MainActor
final class DockMenu: NSObject {
    static let shared = DockMenu()

    func make() -> NSMenu {
        let menu = NSMenu()
        let now = Date()
        for city in AppModel.shared.store.cities {
            // The Dock draws only an item's title (no subtitle, no badge), so the time goes in it.
            let title = "\(city.name)  \(TimeMath.shortTime(now, city.timeZone))"
            let item = NSMenuItem(title: title, action: #selector(show(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = city.id
            menu.addItem(item)
        }
        return menu
    }

    @objc private func show(_ sender: NSMenuItem) {
        let city = (sender.representedObject as? String).flatMap(CityCatalog.city(id:))
        AppModel.shared.showMainWindow(selecting: city)
    }
}
