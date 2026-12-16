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
        let back = NSBezierPath(
            roundedRect: NSRect(x: 95, y: 95, width: 834, height: 834), xRadius: 194, yRadius: 194)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = CGFloat(size) * 0.025
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        shadow.shadowOffset = NSSize(width: 0, height: -CGFloat(size) * 0.012)
        shadow.set()
        NSColor.black.setFill()
        back.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: [
            NSColor(srgbRed: 0.04, green: 0.28, blue: 0.33, alpha: 1),
            NSColor(srgbRed: 0.02, green: 0.51, blue: 0.54, alpha: 1),
            NSColor(srgbRed: 0.14, green: 0.73, blue: 0.73, alpha: 1),
        ])!.draw(in: back, angle: 72)
        back.lineWidth = 5
        NSColor.white.withAlphaComponent(0.27).setStroke()
        back.stroke()
        let width: CGFloat = size <= 32 ? 67 : 56
        for i in stride(from: 2, through: 0, by: -1) {
            let cy: CGFloat = 644 - CGFloat(i) * 133
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 228, y: cy))
            p.line(to: NSPoint(x: 512, y: cy - 146))
            p.line(to: NSPoint(x: 796, y: cy))
            if i == 0 {
                p.line(to: NSPoint(x: 512, y: cy + 146))
                p.close()
            }
            p.lineJoinStyle = .round
            p.lineCapStyle = .round
            p.lineWidth = width
            NSColor.white.withAlphaComponent(1 - CGFloat(i) * 0.14).setStroke()
            p.stroke()
        }
        let core = NSBezierPath()
        core.move(to: NSPoint(x: 418, y: 644))
        core.line(to: NSPoint(x: 512, y: 692))
        core.line(to: NSPoint(x: 606, y: 644))
        core.line(to: NSPoint(x: 512, y: 596))
        core.close()
        NSColor.white.setFill()
        core.fill()
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(n)x\(n)" + (scale == 1 ? "" : "@2x") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: dest.appendingPathComponent(file))
    }
}
