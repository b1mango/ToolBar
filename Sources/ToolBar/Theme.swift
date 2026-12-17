import SwiftUI

extension Color {
    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let n = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat(n >> 16 & 255) / 255, green: CGFloat(n >> 8 & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: 1)
            })
    }
    static let ocean = Color.adaptive(0x006B66, 0x68DDD5)
    static let selectedControl = Color.adaptive(0x006B66, 0x116966)
    static let paper = Color.adaptive(0xF7F8F9, 0x191B1E)
    static let rail = Color.adaptive(0xE9EEF0, 0x22272A)
    static let panel = Color.adaptive(0xFFFFFF, 0x232629)
    static let raised = Color.adaptive(0xFFFFFF, 0x42484D)
    static let ink = Color.adaptive(0x1B2227, 0xF0F3F4)
    static let quiet = Color.adaptive(0x59636A, 0xB2BBC1)
    static let warningInk = Color.adaptive(0x95500A, 0xFFC383)
    static let subtle = Color.ink.opacity(0.052)
    static let hairline = Color.ink.opacity(0.11)
    static let selection = Color.adaptive(0xD1E4E3, 0x2C4546)
    static let controlFill = Color.adaptive(0x164C4C, 0xE1E6E6)
    static let controlText = Color.adaptive(0xFFFFFF, 0x172224)
}

// Keep the window opaque. Limit the material to navigation and the transient menu surface.
struct Mist: View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    var tint: Color
    var body: some View {
        ZStack {
            if !solid { Rectangle().fill(.regularMaterial) }
            tint.opacity(solid ? 1 : 0.82)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct Instrument<Content: View>: View {
    var inset: CGFloat = 20
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().frame(maxWidth: .infinity, alignment: .leading).padding(inset).frost()
    }
}

extension View {
    func frost(_ radius: CGFloat = 14, floating: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(Color.panel).overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.75))
                .shadow(color: floating ? .black.opacity(0.12) : .clear, radius: 8, y: 3)
        }
    }
    func well(_ radius: CGFloat = 8, focused: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(Color.subtle))
            .overlay(
                shape.strokeBorder(focused ? Color.ocean : Color.ink.opacity(0.06), lineWidth: focused ? 1.5 : 0.5)
            )
    }
}
