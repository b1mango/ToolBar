import AppKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else { fail("Usage: SetTestIcon.swift TEST_APP") }
let app = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
guard app.pathExtension == "app",
    (try? app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
    let bundle = Bundle(url: app),
    bundle.bundleIdentifier?.hasPrefix("cc.b1mango.toolbar.testing.") == true,
    bundle.executableURL?.lastPathComponent == "ToolBarTest",
    let url = bundle.url(forResource: "AppIcon", withExtension: "icns"),
    let icon = NSImage(contentsOf: url), icon.isValid
else { fail("Expected a ToolBar test bundle with AppIcon.icns at \(app.path)") }

// Finder adds a tile to the ordinary bundle icon on recent macOS releases.
// The signed bundle retains every size. Finder needs only one copy of
// each resolution for the local desktop override.
let desktopIcon = NSImage(size: NSSize(width: 512, height: 512))
var seen = Set<Int>()
for rep in icon.representations where rep.pixelsWide <= 512 && seen.insert(rep.pixelsWide).inserted {
    desktopIcon.addRepresentation(rep)
}
guard seen.contains(512) else { fail("Missing desktop icon representation") }
let workspace = NSWorkspace.shared
guard workspace.setIcon(desktopIcon, forFile: app.path, options: []) else {
    fail("Cannot apply the Finder icon to \(app.path)")
}
workspace.noteFileSystemChanged(app.path)
