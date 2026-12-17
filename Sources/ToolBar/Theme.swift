import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(
            .sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255,
            blue: Double(rgb & 255) / 255)
    }
    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let n = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat(n >> 16 & 255) / 255, green: CGFloat(n >> 8 & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: 1)
            })
    }
    static let ice = Color(rgb: 0x68DDD5)
    static let ocean = Color.adaptive(0x00675F, 0x68DDD5)
    static let paper = Color.adaptive(0xF8FBFC, 0x283137)
    static let raised = Color.adaptive(0xFFFFFF, 0x49545B)
    static let ink = Color.adaptive(0x15252E, 0xEFF5F7)
    static let quiet = Color.adaptive(0x50616D, 0xB4C2CA)
    static let warningInk = Color.adaptive(0x985010, 0xFFC383)
    static let subtle = Color.ink.opacity(0.05)
    static let hairline = Color.ink.opacity(0.115)
}

// All optical layers sit above an opaque base. Only content inside the window can be sampled.
struct WorkspaceBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    var compact = false
    var body: some View {
        let night = scheme == .dark
        ZStack {
            Color.paper
            if !solid {
                LinearGradient(
                    colors: night
                        ? [Color(rgb: 0x344A53), Color(rgb: 0x171F26), Color(rgb: 0x10161C)]
                        : [Color(rgb: 0xB2CAD0), Color(rgb: 0xE4EBEF), Color(rgb: 0xC6D4DE)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                Canvas { ctx, size in
                    ctx.addFilter(.blur(radius: compact ? 16 : 5))
                    ctx.drawLayer { ctx in
                        let w = size.width
                        let h = size.height
                        // Curved frosted edges, cropped to the extremities of the work surface.
                        func edge(_ offset: CGFloat) -> Path {
                            var p = Path()
                            p.move(to: .init(x: -0.2 * w, y: h * (0.27 + offset)))
                            p.addCurve(
                                to: .init(x: w * 1.25, y: h * (-0.63 + offset)),
                                control1: .init(x: w * 0.36, y: h * (1.65 + offset)),
                                control2: .init(x: w * 0.45, y: h * (-0.35 + offset)))
                            return p
                        }
                        let shade = night ? Color(rgb: 0x7396A6) : Color(rgb: 0x628898)
                        for (y, color, width) in [
                            (0.0, shade, 0.32), (0.13, Color.white, 0.12), (0.25, shade, 0.08),
                        ] {
                            ctx.stroke(
                                edge(y),
                                with: .linearGradient(
                                    Gradient(colors: [
                                        color.opacity(0.75), color.opacity(0.025), color.opacity(0.02),
                                        color.opacity(0.38),
                                    ]), startPoint: .zero, endPoint: .init(x: w, y: 0)), lineWidth: h * width)
                        }
                        for i in 0...6 {
                            ctx.stroke(
                                edge(0.17 + CGFloat(i) * 0.023),
                                with: .linearGradient(
                                    Gradient(colors: [.white.opacity(0.34), .clear, .clear, .white.opacity(0.26)]),
                                    startPoint: .zero, endPoint: .init(x: w, y: 0)), lineWidth: 2.4)
                        }
                    }
                }.opacity(compact ? 0.22 : 0.76)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct Frost: ViewModifier {
    var radius: CGFloat
    var floating: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    func body(content: Content) -> some View {
        let night = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            ZStack {
                if solid {
                    shape.fill(Color.paper)
                } else {
                    shape.fill(.regularMaterial)
                    shape.fill(
                        LinearGradient(
                            colors: night
                                ? [Color(rgb: 0x354650).opacity(0.70), Color(rgb: 0x1A242C).opacity(0.84)]
                                : [Color.white.opacity(0.67), Color(rgb: 0xD9E7EF).opacity(0.64)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(night ? 0.28 : 1), .white.opacity(night ? 0.05 : 0.36),
                            .white.opacity(night ? 0.13 : 0.82),
                        ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.85)
            }.shadow(
                color: Color(rgb: 0x030F18).opacity(night ? 0.18 : 0.085), radius: floating ? 16 : 7,
                y: floating ? 8 : 4)
        }
    }
}

// An opaque smoked lens keeps instrument contrast independent of the desktop and appearance.
struct Instrument<Content: View>: View {
    var inset: CGFloat = 22
    var radius: CGFloat = 21
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let lens = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content().frame(maxWidth: .infinity, alignment: .leading).padding(inset)
            .foregroundStyle(Color(rgb: 0xF0F7F9)).environment(\.colorScheme, .dark)
            .background {
                lens.fill(
                    LinearGradient(
                        colors: [Color(rgb: 0x2F414B), Color(rgb: 0x19242D), Color(rgb: 0x10181E)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay {
                    lens.fill(
                        RadialGradient(
                            colors: [.ice.opacity(0.095), .clear], center: .init(x: 0.07, y: -0.4), startRadius: 0,
                            endRadius: 315))
                }
                .overlay(
                    lens.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.42), .white.opacity(0.06), .white.opacity(0.17)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                )
                .shadow(color: Color(rgb: 0x04101D).opacity(scheme == .dark ? 0.3 : 0.18), radius: 7, y: 6)
            }
    }
}

extension View {
    func frost(_ radius: CGFloat = 19, floating: Bool = false) -> some View {
        modifier(Frost(radius: radius, floating: floating))
    }
    func well(_ radius: CGFloat = 10, focused: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(Color.ink.opacity(0.058)))
            .overlay(
                shape.strokeBorder(focused ? Color.ocean : Color.ink.opacity(0.08), lineWidth: focused ? 1.5 : 0.7)
            )
    }
    func raisedSurface(_ radius: CGFloat = 9) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(
            shape.fill(Color.raised).overlay(shape.strokeBorder(.white.opacity(0.17), lineWidth: 0.9))
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1))
    }
}
