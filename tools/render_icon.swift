// Renders the app icon variants (default, dark, tinted) as 1024x1024 PNGs.
// Usage: swift tools/render_icon.swift <output-dir>
import AppKit
import SwiftUI

enum Variant: String, CaseIterable { case light, dark, tinted }

struct IconView: View {
    let variant: Variant

    var body: some View {
        ZStack {
            background
            // Globe: outer ring, equator, and two meridians, drawn as plain strokes.
            Circle()
                .strokeBorder(stroke.opacity(0.95), lineWidth: 34)
                .frame(width: 640, height: 640)
            Ellipse()
                .stroke(stroke.opacity(0.45), lineWidth: 18)
                .frame(width: 300, height: 606)
            Rectangle()
                .fill(stroke.opacity(0.45))
                .frame(width: 606, height: 18)
            // Clock hands meeting at the center.
            Capsule()
                .fill(hand)
                .frame(width: 44, height: 220)
                .offset(y: -110 + 22)
            Capsule()
                .fill(hand)
                .frame(width: 44, height: 170)
                .offset(y: -85 + 22)
                .rotationEffect(.degrees(120), anchor: .center)
            Circle().fill(hand).frame(width: 74, height: 74)
            Circle().fill(dot).frame(width: 30, height: 30)
        }
        .frame(width: 1024, height: 1024)
    }

    @ViewBuilder private var background: some View {
        switch variant {
        case .light:
            LinearGradient(colors: [Color(red: 1.00, green: 0.62, blue: 0.20), Color(red: 0.96, green: 0.36, blue: 0.13)],
                           startPoint: .top, endPoint: .bottom)
        case .dark:
            LinearGradient(colors: [Color(red: 0.16, green: 0.16, blue: 0.18), Color(red: 0.07, green: 0.07, blue: 0.08)],
                           startPoint: .top, endPoint: .bottom)
        case .tinted:
            Color.black
        }
    }

    private var stroke: Color {
        switch variant {
        case .light: return .white
        case .dark: return Color(red: 1.00, green: 0.58, blue: 0.20)
        case .tinted: return .white
        }
    }

    private var hand: Color { variant == .light ? .white : stroke }
    private var dot: Color {
        switch variant {
        case .light: return Color(red: 0.96, green: 0.40, blue: 0.14)
        case .dark: return Color(red: 0.10, green: 0.10, blue: 0.11)
        case .tinted: return .black
        }
    }
}

@MainActor
func render(_ variant: Variant, to dir: URL) throws {
    let renderer = ImageRenderer(content: IconView(variant: variant))
    renderer.scale = 1
    renderer.isOpaque = true  // App Store rejects icons with an alpha channel
    guard let cg = renderer.cgImage else { throw NSError(domain: "icon", code: 1) }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let png = rep.representation(using: .png, properties: [:]) else { throw NSError(domain: "icon", code: 2) }
    try png.write(to: dir.appendingPathComponent("icon-\(variant.rawValue).png"))
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try MainActor.assumeIsolated {
    for v in Variant.allCases { try render(v, to: out) }
}
print("wrote icons to \(out.path)")
