import Foundation
import ImageIO
import UniformTypeIdentifiers

// One approved transparent master is shared by the application and the test builds.
let master = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Resources/AppIcon.png")
let dest = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
guard let source = CGImageSourceCreateWithURL(master as CFURL, nil),
    let original = CGImageSourceCreateImageAtIndex(source, 0, nil),
    original.width == original.height, original.width >= 1024
else { fatalError("Expected a square PNG of at least 1024 pixels at \(master.path)") }
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = points * scale
        let file = "icon_\(points)x\(points)" + (scale == 1 ? "" : "@2x") + ".png"
        let url = dest.appendingPathComponent(file)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            image.width == size, image.height == size,
            let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { fatalError("Failed to generate \(file)") }
        CGImageDestinationAddImage(output, image, nil)
        precondition(CGImageDestinationFinalize(output), "Failed to save \(file)")
    }
}
