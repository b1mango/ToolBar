import AppKit
import SwiftUI
import ToolBarCore

enum AppVariant {
    static let autopilotPreview = Bundle.main.bundleIdentifier == "cc.b1mango.toolbar.testing.autopilot"
    static let testing =
        Bundle.main.bundleIdentifier == "cc.b1mango.toolbar.testing"
        || Bundle.main.bundleIdentifier?.hasPrefix("cc.b1mango.toolbar.testing.") == true
    static let name = testing ? "ToolBar 测试版" : "ToolBar"
    static let show = Notification.Name((Bundle.main.bundleIdentifier ?? "cc.b1mango.toolbar") + ".show")
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    let store: Store
    var item: NSStatusItem!
    let pop = NSPopover()
    var window: NSWindow?
    let background = CommandLine.arguments.contains("--background")
    let verify = CommandLine.arguments.contains("--verify-ui")
    override init() {
        let prefs =
            CommandLine.arguments.contains("--verify-ui")
            ? UserDefaults(suiteName: "cc.b1mango.toolbar.tests.\(getpid())")! : .standard
        store = Store(prefs, spacing: MenuBarSpacing(isolated: verify))
        super.init()
    }
    // LaunchServices may omit launchDate for direct execution of the bundle binary.
    private func instanceOrder(_ app: NSRunningApplication) -> (UInt64, pid_t) {
        let pid = app.processIdentifier
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size {
            return (info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec, pid)
        }
        return (.max, pid)
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if !verify, let identifier = Bundle.main.bundleIdentifier,
            let other = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter({
                !$0.isTerminated
            }).min(by: { instanceOrder($0) < instanceOrder($1) }), other.processIdentifier != getpid()
        {
            if !background {
                other.activate(options: [])
                DistributedNotificationCenter.default().postNotificationName(
                    AppVariant.show, object: nil, userInfo: nil, deliverImmediately: true)
            }
            NSApp.terminate(nil)
            return
        }
        buildMenu()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        store.show = { [weak self] tool in self?.open(tool) }
        store.updateIcon = { [weak self] in self?.refreshIcon() }
        store.applyAppearance = { [weak self] in self?.theme() }
        theme()
        refreshIcon()
        pop.behavior = .transient
        pop.delegate = self
        pop.animates = false

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(showFromAnother), name: AppVariant.show, object: nil)
        store.begin()
        if verify {
            Task { await verifyUI() }
            return
        }
        let launchedByLogin =
            NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?
            .enumCodeValue == keyAELaunchedAsLogInItem
        if !background && !launchedByLogin { open(nil) }
    }
    func theme() {
        NSApp.appearance =
            store.theme == "浅色"
            ? NSAppearance(named: .aqua) : store.theme == "深色" ? NSAppearance(named: .darkAqua) : nil
        // A status item is hosted by the system menu bar, which can have its own appearance.
        pop.appearance = NSApp.appearance
        pop.contentViewController?.view.appearance = NSApp.appearance
    }
    // A simplified silhouette of the glass rail, metal stem and inset switch at menu-bar scale.
    static let tenon = NSImage(size: .init(width: 20, height: 18), flipped: true) { _ in
        NSColor.black.setFill()
        let mark = NSBezierPath(
            roundedRect: NSRect(x: 1, y: 1.5, width: 18, height: 5.5), xRadius: 1.8, yRadius: 1.8)
        var tilt = AffineTransform.identity
        tilt.translate(x: 10, y: 4.25)
        tilt.rotate(byDegrees: 7)
        tilt.translate(x: -10, y: -4.25)
        mark.transform(using: tilt)
        mark.fill()
        let stem = NSBezierPath(
            roundedRect: NSRect(x: 6.5, y: 5, width: 7, height: 12), xRadius: 1.6, yRadius: 1.6)
        stem.appendRoundedRect(NSRect(x: 8.25, y: 8.75, width: 3.5, height: 1.75), xRadius: 0.4, yRadius: 0.4)
        stem.windingRule = .evenOdd
        stem.fill()
        return true
    }
    func refreshIcon() {
        guard let b = item?.button else { return }
        let active = store.limited
        let symbol =
            active
            ? "display" : store.awake ? "cup.and.saucer.fill" : "tenon"
        if b.identifier?.rawValue != symbol {
            b.identifier = NSUserInterfaceItemIdentifier(symbol)
            b.image =
                symbol == "tenon"
                ? Self.tenon : NSImage(systemSymbolName: symbol, accessibilityDescription: "工具合集")
            b.image?.accessibilityDescription = AppVariant.name
            b.image?.isTemplate = true
        }
        b.toolTip =
            AppVariant.name + " · " + store.state + (active ? " · " + decimal(store.liveLimit) + " MB/s" : "")
    }
    @objc func toggle() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            open(nil)
            return
        }
        if pop.isShown {
            pop.performClose(nil)
        } else if let b = item.button {
            store.popOpen = true
            if pop.contentViewController == nil {
                let host = NSHostingController(rootView: QuickPanel(store: store))
                host.view.appearance = NSApp.appearance
                pop.contentViewController = host
            }
            pop.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
            pop.contentViewController?.view.window?.makeKey()
        }
    }
    func popoverDidClose(_ notification: Notification) { store.popOpen = false }
    func makeWindow() -> NSWindow {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 904, height: 694),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered,
            defer: false)
        w.title = "工具合集 · " + AppVariant.name
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.titlebarSeparatorStyle = .none
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.contentView = NSHostingView(rootView: Root(store: store))
        w.contentMinSize = NSSize(width: 780, height: 625)
        w.setContentSize(NSSize(width: 904, height: 694))
        w.center()
        if !verify { w.setFrameAutosaveName("ToolBarMainWindow") }
        return w
    }
    func open(_ tool: Tool?) {
        pop.performClose(nil)
        store.search = ""
        if let tool { store.selected = tool }
        if window == nil { window = makeWindow() }
        store.visible = true
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(nil)
    }
    @objc func showFromAnother() { open(nil) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        open(nil)
        return true
    }
    func windowWillClose(_ notification: Notification) {
        store.visible = false
        window = nil
    }
    func windowDidMiniaturize(_ notification: Notification) { store.visible = false }
    func windowDidDeminiaturize(_ notification: Notification) { store.visible = true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !verify && store.downloading {
            let alert = NSAlert()
            alert.messageText = "仍有下载使用 ToolBar"
            alert.informativeText = "退出会中断当前下载。关闭窗口可保留下载任务。"
            alert.addButton(withTitle: "继续运行")
            alert.addButton(withTitle: "退出")
            if alert.runModal() != .alertSecondButtonReturn { return .terminateCancel }
        }
        return .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) {
        store.shutdown()
        if let item { NSStatusBar.system.removeStatusItem(item) }
    }
    @objc func preferences() { open(.settings) }
    @objc func search() { NotificationCenter.default.post(name: .init("FocusToolSearch"), object: nil) }
    func buildMenu() {
        let menu = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let m = NSMenu(title: title)
            let i = NSMenuItem()
            i.submenu = m
            menu.addItem(i)
            return m
        }
        let appMenu = submenu(AppVariant.name)
        appMenu.addItem(withTitle: "设置…", action: #selector(preferences), keyEquivalent: ",").target = self
        appMenu.addItem(
            withTitle: "退出 " + AppVariant.name, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = submenu("编辑")
        for (title, action, key) in [
            ("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("复制", "copy:", "c"), ("粘贴", "paste:", "v"),
            ("全选", "selectAll:", "a"),
        ] { edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key) }
        edit.addItem(withTitle: "查找工具", action: #selector(search), keyEquivalent: "k").target = self
        let win = submenu("窗口")
        win.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        NSApp.mainMenu = menu
    }
}
if CommandLine.arguments.contains("--service-status") {
    if AppVariant.testing {
        print("测试版不接管系统限速服务")
        exit(1)
    }
    let status = ShaperStatus.send(-1)
    print(status.ready ? "ready \(status.applied) \(status.exemptions)" : status.error)
    exit(status.ready ? 0 : 1)
}
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
