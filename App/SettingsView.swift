import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var liveClock: LiveClock
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Appearance", selection: $settings.appearance) {
                        Text("System").tag(AppSettings.Appearance.system)
                        Text("Light").tag(AppSettings.Appearance.light)
                        Text("Dark").tag(AppSettings.Appearance.dark)
                    }
                    LabeledContent("Accent Color") { accentSwatches }
                }
                Section {
                    Picker("Time Format", selection: $settings.hourCycle) {
                        Text("System").tag(AppSettings.HourCycle.system)
                        Text("12-Hour").tag(AppSettings.HourCycle.twelve)
                        Text("24-Hour").tag(AppSettings.HourCycle.twentyFour)
                    }
                    Toggle("Day and Night Symbols", isOn: $settings.showsDayNight)
                }
                Section {
                    Toggle("Local Time in Lock Screen Widgets", isOn: $settings.showsLocalOnLockScreen)
                } footer: {
                    Text("The Lock Screen already shows your local time, so widgets that follow this list leave it out.")
                }
                if liveClock.isAvailable {
                    Section {
                        Toggle("Live Activities", isOn: Binding(get: { liveClock.isRunning }, set: { liveClock.setRunning($0) }))
                    } footer: {
                        // Here rather than in a menu: the eight-hour limit needs saying.
                        Text("Shows your first cities on the Lock Screen and in the Dynamic Island. iOS ends a Live Activity after 8 hours; opening WorldTime starts the 8 hours again.")
                    }
                }
                Section {
                    // The app's language is a system setting; this row leads there.
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        LabeledContent("Language") {
                            HStack(spacing: 6) {
                                Text(verbatim: languageName)
                                Image(systemName: "arrow.up.forward")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .tint(.primary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var accentSwatches: some View {
        HStack(spacing: 14) {
            ForEach(AppSettings.Accent.allCases) { accent in
                let selected = settings.accent == accent
                Button {
                    settings.accent = accent
                } label: {
                    Circle()
                        .fill(accent.color)
                        .frame(width: 28, height: 28)
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(name(of: accent)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func name(of accent: AppSettings.Accent) -> LocalizedStringKey {
        switch accent {
        case .orange: return "Orange"
        case .blue: return "Blue"
        case .green: return "Green"
        case .indigo: return "Indigo"
        }
    }

    /// The language the app is running in, named in that language.
    private var languageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let name = Locale.current.localizedString(forIdentifier: code) ?? code
        return name.prefix(1).uppercased(with: .current) + name.dropFirst()
    }
}
