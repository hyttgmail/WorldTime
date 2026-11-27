import SwiftUI
import WidgetKit

/// Widget sizes in points, as the system lays them out.
enum WidgetSizes {
    /// On a 390-pt-wide iPhone (iPhone 17e).
    static let compact: [(WidgetFamily, CGSize, String)] = [
        (.systemSmall, CGSize(width: 158, height: 158), "small"),
        (.systemMedium, CGSize(width: 338, height: 158), "medium"),
        (.systemLarge, CGSize(width: 338, height: 354), "large"),
        (.accessoryRectangular, CGSize(width: 160, height: 72), "lock-rect"),
        (.accessoryCircular, CGSize(width: 72, height: 72), "lock-circle"),
        (.accessoryInline, CGSize(width: 234, height: 26), "lock-inline"),
    ]

    /// On a 440-pt-wide one (Pro Max).
    static let wide: [(WidgetFamily, CGSize, String)] = [
        (.systemSmall, CGSize(width: 170, height: 170), "small"),
        (.systemMedium, CGSize(width: 364, height: 170), "medium"),
        (.systemLarge, CGSize(width: 364, height: 382), "large"),
        (.accessoryRectangular, CGSize(width: 172, height: 76), "lock-rect"),
        (.accessoryCircular, CGSize(width: 76, height: 76), "lock-circle"),
        (.accessoryInline, CGSize(width: 257, height: 26), "lock-inline"),
    ]

    /// The extra-large widget, which only iPad offers, on an 11-inch one.
    static let pad: [(WidgetFamily, CGSize, String)] = [
        (.systemExtraLarge, CGSize(width: 716, height: 342), "xlarge"),
    ]

    static func compactSize(of family: WidgetFamily) -> CGSize {
        compact.first { $0.0 == family }?.1 ?? CGSize(width: 158, height: 158)
    }
}

/// Approximates how the system frames a widget: rounded tile for Home Screen, wallpaper for Lock Screen.
struct WidgetFrame<Content: View>: View {
    let family: WidgetFamily
    let size: CGSize
    let mode: WidgetRenderingMode
    @ViewBuilder let content: Content

    var body: some View {
        if family.isAccessory {
            content
                .frame(width: size.width, height: size.height)
                .foregroundStyle(.white)
                .padding(8)
                .background(LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom))
        } else {
            content
                .padding(WidgetMetrics.homePadding)
                .frame(width: size.width, height: size.height)
                .foregroundStyle(mode == .fullColor ? Color.primary : Color.white)
                .background(mode == .fullColor ? AnyShapeStyle(Color(uiColor: .systemBackground)) : AnyShapeStyle(Color.white.opacity(0.18)))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(8)
                .background(mode == .fullColor ? Color.gray.opacity(0.35) : Color(white: 0.12))
        }
    }
}

/// The widgets as they look right now with the app's list, settings and preview: the same views
/// the widget extension draws, at the sizes of a 390-pt iPhone.
struct WidgetPreviewView: View {
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var scrub: ScrubModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let now = context.date
                ScrollView {
                    VStack(spacing: 28) {
                        group("Lock Screen") {
                            HStack(spacing: 12) {
                                tile(.accessoryRectangular, now: now)
                                tile(.accessoryCircular, now: now)
                            }
                            tile(.accessoryInline, now: now)
                        }
                        group("Home Screen") {
                            tile(.systemSmall, now: now)
                            tile(.systemMedium, now: now)
                            tile(.systemLarge, now: now)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                }
            }
            .navigationTitle("Widget Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func group(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    /// One widget, drawn from what a widget that follows the app list would show.
    private func tile(_ family: WidgetFamily, now: Date) -> some View {
        let mode: WidgetRenderingMode = family.isAccessory ? .vibrant : .fullColor
        let snapshot = WidgetSnapshot(
            now: now,
            cities: WidgetLimits.cities(for: family, configured: nil),
            // Lock Screen widgets always show live time.
            scrubTarget: family.isAccessory ? nil : scrub.target(at: now),
            anchorID: store.anchorID
        )
        return WidgetFrame(family: family, size: WidgetSizes.compactSize(of: family), mode: mode) {
            WorldTimeWidgetView(snapshot: snapshot, family: family)
        }
        .environment(\.widgetRenderingMode, mode)
        .clipShape(RoundedRectangle(cornerRadius: family.isAccessory ? 14 : 28, style: .continuous))
        // The buttons in these views are the widgets' real ones: tapping them here would change
        // the shared preview and anchor. This page only shows.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
