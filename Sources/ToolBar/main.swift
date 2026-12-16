import AppKit
import SwiftUI
import ToolBarCore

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
        store = Store(prefs)
        super.init()
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if !verify, let identifier = Bundle.main.bundleIdentifier,
            let other = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter({
                !$0.isTerminated
            }).min(by: { a, b in
                let lhs = a.launchDate ?? .distantPast
                let rhs = b.launchDate ?? .distantPast
                return lhs == rhs ? a.processIdentifier < b.processIdentifier : lhs < rhs
            }), other.processIdentifier != getpid()
        {
            if !background {
                other.activate(options: [])
                DistributedNotificationCenter.default().postNotificationName(
                    .init("cc.b1mango.toolbar.show"), object: nil, userInfo: nil, deliverImmediately: true)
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
            self, selector: #selector(showFromAnother), name: .init("cc.b1mango.toolbar.show"), object: nil)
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
    }
    func refreshIcon() {
        guard let b = item?.button else { return }
        let active = store.operational && store.cap > 0
        let symbol =
            active
            ? "rectangle.connected.to.line.below" : store.awake ? "cup.and.saucer.fill" : "square.3.layers.3d"
        if b.identifier?.rawValue != symbol {
            b.identifier = NSUserInterfaceItemIdentifier(symbol)
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "工具合集")
            b.image?.isTemplate = true
        }
        b.toolTip = "ToolBar · " + store.state + (active ? " · " + decimal(store.cap) + " MB/s" : "")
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
                pop.contentViewController = NSHostingController(rootView: QuickPanel(store: store))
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
        w.title = "工具合集 · ToolBar"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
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
        if !verify && (store.downloading || store.relay.hasClients) {
            let alert = NSAlert()
            alert.messageText = "仍有下载使用 ToolBar"
            alert.informativeText = "退出会中断这些连接。你也可以只关闭主窗口，保留菜单栏服务。"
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
        let appMenu = submenu("ToolBar")
        appMenu.addItem(withTitle: "设置…", action: #selector(preferences), keyEquivalent: ",").target = self
        appMenu.addItem(
            withTitle: "退出 ToolBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
