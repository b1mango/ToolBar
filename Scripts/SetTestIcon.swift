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
let workspace = NSWorkspace.shared
guard workspace.setIcon(icon, forFile: app.path, options: []) else {
    fail("Cannot apply the Finder icon to \(app.path)")
}
workspace.noteFileSystemChanged(app.path)
