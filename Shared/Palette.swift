import SwiftUI

/// Colors shared by the iOS app, its widgets and the Mac app.
enum Palette {
    /// The accent chosen in Settings (orange by default); read on every use, see `AppSettings`.
    static var accent: Color { AppSettings.accent.color }
}
