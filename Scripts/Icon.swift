import AppKit

let dest = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
for n in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = n * scale
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
        func color(_ c: Int) -> NSColor {
            NSColor(
                srgbRed: CGFloat(c >> 16) / 255, green: CGFloat((c >> 8) & 255) / 255,
                blue: CGFloat(c & 255) / 255, alpha: 1)
        }
        func shape(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat) -> NSBezierPath {
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius)
        }
        func shade(_ p: NSBezierPath, _ colors: [Int], _ angle: CGFloat = 90) {
            NSGradient(colors: colors.map(color))!.draw(in: p, angle: angle)
        }
        func edge(_ p: NSBezierPath, _ c: NSColor, _ width: CGFloat) {
            p.lineWidth = width
            c.setStroke()
            p.stroke()
        }
        func shadow(_ p: NSBezierPath, _ amount: CGFloat, _ y: CGFloat, _ opacity: CGFloat) {
            NSGraphicsContext.saveGraphicsState()
            let sh = NSShadow()
            let ratio = CGFloat(size) / 1024
            sh.shadowBlurRadius = amount * ratio
            sh.shadowOffset = .init(width: 0, height: y * ratio)
            sh.shadowColor = color(0x041936).withAlphaComponent(opacity)
            sh.set()
            color(0x0a375b).setFill()
            p.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        let back = shape(95, 95, 834, 834, 194)
        shadow(back, 29, -13, 0.38)
        shade(back, [0x092947, 0x064478, 0x1385b1, 0x57d7da], 64)
        let rim = shape(102, 102, 820, 820, 188)
        edge(rim, NSColor.white.withAlphaComponent(0.18), 6)
        let handle = shape(380, 540, 264, 201, 62)
        let inside = shape(437, 563, 150, 122, 21)
        handle.append(inside)
        handle.windingRule = .evenOdd
        shadow(handle, 24, -8, 0.48)
        shade(handle, [0x6093bd, 0xc1e3f4, 0xffffff])
        edge(handle, NSColor.white.withAlphaComponent(0.55), 3)
        let body = shape(215, 277, 594, 380, 79)
        shadow(body, 48, -26, 0.66)
        shade(body, [0x699cc2, 0xb3d0e7, 0xeff9fb, 0xc5e1ee], 80)
        let base = shape(222, 294, 580, 365, 74)
        shade(base, [0xbbd4ea, 0xe3f2f9, 0xffffff], 74)
        let split = shape(214, 455, 596, 74, 22)
        shade(split, [0x346485, 0x0d2f4b, 0x0b2742])
        let lid = shape(205, 476, 614, 187, 75)
        shadow(lid, 12, -6, 0.28)
        shade(lid, [0x78a5c4, 0xc9e0f2, 0xf5fcff])
        let lip = shape(206, 490, 612, 171, 72)
        shade(lip, [0xd3e4f0, 0xf4fafe, 0xffffff], 72)
        edge(lip, NSColor.white.withAlphaComponent(0.8), 4)
        let mount = shape(442, 391, 140, 176, 41)
        shadow(mount, 14, -7, 0.26)
        shade(mount, [0x254869, 0x092b45, 0x193c57])
        let lock = shape(461, 409, 102, 141, 26)
        shade(lock, [0x009e99, 0x2ed5bb, 0xaffff0])
        edge(lock, color(0x92fbe7).withAlphaComponent(0.7), 3)
        if size > 32 {
            let key = shape(484, 447, 56, 11, 5)
            shade(key, [0x197877, 0x066b6c])
        }
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(n)x\(n)" + (scale == 1 ? "" : "@2x") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: dest.appendingPathComponent(file))
    }
}
