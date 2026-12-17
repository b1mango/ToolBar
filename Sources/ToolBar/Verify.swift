import AppKit
import SwiftUI
import ToolBarCore

extension AppDelegate {
    func verifyUI() async {
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
            "artifacts/v13-views")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        func snapshot(_ view: NSView, _ name: String) {
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            let rect = view.bounds
            guard let img = view.bitmapImageRepForCachingDisplay(in: rect) else { fatalError("no image") }
            view.cacheDisplay(in: rect, to: img)
            try! img.representation(using: .png, properties: [:])!.write(
                to: base.appendingPathComponent(name + ".png"))
            print("captured", name, rect.size)
            fflush(stdout)
        }
        let w = makeWindow()
        self.window = w
        store.visible = true
        w.setFrameOrigin(NSPoint(x: -8000, y: -8000))
        w.orderBack(nil)
        precondition(w.isOpaque, "The main window must shield desktop contents")
        let regular = NSSize(width: 904, height: 694)
        let small = NSSize(width: 780, height: 625)
        func capture(_ name: String, _ theme: String, size: NSSize) async {
            store.theme = theme
            w.setContentSize(size)
            try? await Task.sleep(for: .milliseconds(285))
            snapshot(w.contentView!, name)
            if ["remote-light", "remote-dark", "remote-off", "remote-large"].contains(name) {
                let frame = w.contentView!.superview!
                let row = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].map { type in
                    let control = w.standardWindowButton(type)!
                    let box = control.convert(control.bounds, to: w.contentView!)
                    let top = w.contentView!.isFlipped ? box.minY : w.contentView!.bounds.height - box.maxY
                    precondition(top >= 0 && top + box.height < WindowLayout.titleInset)
                    precondition(box.minX >= 0 && box.maxX < WindowLayout.sidebarWidth && control.isEnabled)
                    return box
                }
                precondition(row[0].maxX < row[1].minX && row[1].maxX < row[2].minX)
                print("Native controls", row)
                snapshot(frame, name + "-window")
            }
        }
        if AppVariant.testing {
            precondition(!store.needsInstall && store.previewingLimit && !store.service.ready)
            let original = store.mode
            store.mode = .fixed
            precondition(store.cap == store.limit && !store.limited && store.state == "限速预览")
            store.mode = .off
            precondition(store.cap == 0 && store.generation == 0 && !store.login)
            store.mode = original
            precondition(!FileManager.default.fileExists(atPath: Bundle.main.bundlePath + "/Contents/Helpers"))
            print("Test app isolation passed")
        }
        if AppVariant.autopilotPreview { precondition(store.selected == .autopilot) }
        // Exercise the preference domain used by --verify-ui, never the user's global domain.
        let globalSpacing =
            UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[
                "NSStatusItemSpacing"] as? Int
        store.search = "间距"
        precondition(Root(store: store).options == [.menuBar])
        store.search = ""
        store.selected = .menuBar
        precondition(store.spacing.loaded && store.spacing.current == nil && !store.spacing.canApply)
        store.spacing.draft = 10
        precondition(store.spacing.canApply && store.spacing.apply() && store.spacing.current == 10)
        await capture("spacing-light", "浅色", size: regular)
        await capture("spacing-dark", "深色", size: small)
        store.spacing.draft = MenuBarSpacing.range.upperBound
        await capture("spacing-preview", "浅色", size: small)
        store.spacing.discard()
        precondition(!store.spacing.canApply && store.spacing.draft == 10)
        store.spacing.draft = 20
        var other = MenuBarSpacing(isolated: true)
        other.refresh()
        precondition(other.current == 10 && store.spacing.canApply)
        other.draft = MenuBarSpacing.range.lowerBound
        precondition(other.apply() && !store.spacing.apply() && !store.spacing.error.isEmpty)
        precondition(store.spacing.current == other.current)
        await capture("spacing-conflict", "深色", size: small)
        store.spacing.draft = 25
        precondition(!store.spacing.apply() && store.spacing.apply(reset: true))
        other.refresh()
        precondition(other.current == nil && other.draft == MenuBarSpacing.standard)
        await capture("spacing-default", "浅色", size: regular)
        precondition(
            UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["NSStatusItemSpacing"]
                as? Int == globalSpacing)
        print("Menu spacing checks passed", globalSpacing as Any, "status item", item.button!.frame.size)
        let board = NSPasteboard.withUniqueName()
        for mode in HostingMode.allCases {
            let text = mode.prompt(until: "明天 08:00", style: "均衡", windows: true)
            store.copy(text, to: board)
            precondition(board.string(forType: .string) == text)
        }
        board.releaseGlobally()
        store.toast = ""
        print("Autopilot clipboard checks passed")
        store.selected = .autopilot
        await capture("autopilot-light", "浅色", size: regular)
        try? await Task.sleep(for: .milliseconds(400))
        await capture("autopilot-dark", "深色", size: small)
        store.monitor?.cancel()
        store.allowsWindows = true
        store.hostingStyle = "质量优先"
        let sample =
            #"{"watching":true,"routing":"codex-direct","busy":1,"batch":{"id":"00000000000000000000000000000000","mode":"night","end":1800000000,"report":false,"jobs":[{"title":"测试项目 · 制作","phase":"active","note":""},{"title":"测试项目 · 校验","phase":"blocked","note":"余额不足"}]}}"#
        store.autopilot = try! JSONDecoder().decode(AutopilotPanel.self, from: Data(sample.utf8))
        await capture("autopilot-example", "深色", size: .init(width: 1120, height: 820))
        store.autopilot = nil
        store.autopilotError = "无法读取本机托管状态，稍后会重试。"
        await capture("autopilot-offline", "浅色", size: small)
        store.autopilotError = ""
        let tools: [Tool] = [.remote, .diagnosis, .proxy, .speed, .ports, .awake, .resources, .settings]
        for (n, t) in tools.enumerated() {
            store.theme = n % 2 == 0 ? "浅色" : "深色"
            store.selected = t
            w.setContentSize(n % 2 == 0 ? regular : small)
            if t == .proxy { store.routeQuery = "" }
            if t == .ports { store.portQuery = "7897" }
            try? await Task.sleep(for: .milliseconds(t == .resources || t == .remote ? 1950 : 440))
            if t == .ports {
                store.expanded = store.ports.first(where: { $0.port == 7897 })?.id
                try? await Task.sleep(for: .milliseconds(160))
            }
            if t == .remote {
                print(
                    "UU running", store.uu.running, "readable", store.uu.readable, "active", store.policy.active,
                    "service", store.service.ready)
            }
            snapshot(w.contentView!, "page-\(n)")
            if t != .proxy {
                await capture("alternate-\(n)", n % 2 == 0 ? "深色" : "浅色", size: n % 2 == 0 ? small : regular)
            }
            if t == .awake {
                store.setAwake(true)
                precondition(store.lease.active && store.awakeUntil != nil)
                await capture("awake-timer", "深色", size: small)
                store.setAwake(false)
                precondition(!store.lease.active)
            }
            if t == .diagnosis {
                var demo = Diagnosis()
                demo.dnsHost = "example.org"
                demo.dns = "192.0.2.4 · 12 ms"
                demo.directIP = "192.0.2.1"
                demo.proxyIP = "198.51.100.3"
                demo.probes = [
                    Probe(title: "本地网关", target: "192.0.2.1", sent: 6, replies: [1, 1.2, 2, 1.6, 1.2, 1.7]),
                    Probe(title: "公网 Ping A", target: "192.0.2.2", sent: 6, replies: [12, 45, 17]),
                    Probe(title: "公网 UDP A", target: "198.51.100.2", sent: 6, replies: []),
                ]
                store.reports = [demo]
                await capture("diagnosis-example", "深色", size: small)
                store.reports = []
            }
            if t == .speed {
                var demo = SpeedResult()
                demo.target = "example.org"
                demo.down = 1234.5
                demo.up = 48.2
                demo.route = "直连"
                store.results = [demo]
                await capture("speed-example", "浅色", size: small)
                store.results = []
            }
            if t == .proxy {
                store.autoRefresh = false
                store.expandedRoute = store.routing.groups(for: "", filter: .all, byHost: false).first?.id
                try? await Task.sleep(for: .milliseconds(220))
                snapshot(w.contentView!, "proxy-expanded")
                // Keep a shareable view with synthetic data separate from the private live snapshots.
                let original = store.routing
                let error = store.routeError
                let timestamp = store.routeTime
                store.routeError = ""
                store.routeTime = Date()
                store.routing.routes = [
                    RouteInfo(
                        id: "1", host: "developer.apple.com", process: "Safari", proto: "TCP",
                        rule: "DomainSuffix · apple.com", chain: ["DIRECT"], bytes: 3_200_000,
                        processPath: "/Applications/Safari.app/Contents/MacOS/Safari"),
                    RouteInfo(
                        id: "2", host: "cdn.example.org", process: "Google Chrome Helper", proto: "UDP",
                        rule: "DomainSuffix · example.org", chain: ["香港 01", "自动选择"], bytes: 5_760_000,
                        processPath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"),
                    RouteInfo(
                        id: "3", host: "static.example.org", process: "Google Chrome Helper", proto: "TCP",
                        rule: "DomainSuffix · example.org", chain: ["香港 01", "自动选择"], bytes: 1_280_000,
                        processPath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"),
                    RouteInfo(
                        id: "4", host: "example.com", process: "Mail", proto: "TCP", rule: "Match",
                        chain: ["新加坡 02", "自动选择"], bytes: 136000,
                        processPath: "/System/Applications/Mail.app/Contents/MacOS/Mail"),
                    RouteInfo(
                        id: "5", host: "music.apple.com", process: "Music", proto: "TCP",
                        rule: "DomainSuffix · apple.com", chain: ["DIRECT"], bytes: 14_000_000,
                        processPath: "/System/Applications/Music.app/Contents/MacOS/Music"),
                ]
                store.expandedRoute = "app/Google Chrome"
                try? await Task.sleep(for: .milliseconds(200))
                snapshot(w.contentView!, "proxy-example")
                await capture("proxy-example-dark", "深色", size: small)
                store.expandedRoute = nil
                await capture("proxy-list-example", "浅色", size: regular)
                store.routing = original
                store.routeTime = timestamp
                store.routeError = error
                store.theme = "深色"
                w.setContentSize(NSSize(width: 780, height: 625))
                store.routeByHost = true
                try? await Task.sleep(for: .milliseconds(220))
                snapshot(w.contentView!, "proxy-hosts")
                store.routeQuery = "UURemote"
                try? await Task.sleep(for: .milliseconds(220))
                snapshot(w.contentView!, "proxy-query")
            }
        }
        store.theme = "深色"
        store.selected = .remote
        store.mode = .smart
        await capture("remote-dark", "深色", size: regular)
        await capture("remote-light", "浅色", size: regular)
        await capture("remote-large", "深色", size: .init(width: 1380, height: 870))
        w.setContentSize(small)
        store.showHelp = true
        try? await Task.sleep(for: .milliseconds(350))
        snapshot(w.contentView!, "remote-min")
        store.showHelp = false
        store.mode = .off
        await capture("remote-off", "浅色", size: small)
        store.mode = .smart
        store.theme = "深色"
        let v = NSHostingView(rootView: QuickPanel(store: store))
        let tmp = NSWindow(
            contentRect: .init(origin: .zero, size: v.fittingSize), styleMask: [.borderless], backing: .buffered,
            defer: false)
        tmp.contentView = v
        tmp.setFrameOrigin(.init(x: -9000, y: -9000))
        tmp.orderBack(nil)
        try? await Task.sleep(for: .milliseconds(200))
        snapshot(v, "menu")
        store.theme = "浅色"
        try? await Task.sleep(for: .milliseconds(225))
        snapshot(v, "menu-light")
        precondition(v.bounds.width == 328 && v.bounds.height < 400)
        store.setAwake(true)
        store.mode = .fixed
        try? await Task.sleep(for: .milliseconds(260))
        snapshot(v, "menu-awake")
        store.setAwake(false)
        store.mode = .smart
        tmp.orderOut(nil)
        // Exercise the actual NSStatusItem and NSPopover, including their window chrome, on request.
        if CommandLine.arguments.contains("--verify-popover"), let status = item.button {
            let previousApp = NSWorkspace.shared.frontmostApplication
            NSApp.activate(ignoringOtherApps: true)
            store.theme = "浅色"
            snapshot(status, "menu-icon")
            for (theme, name) in [("浅色", "light"), ("深色", "dark")] {
                store.theme = theme
                w.setContentSize(regular)
                w.center()
                w.makeKeyAndOrderFront(nil)
                w.makeFirstResponder(nil)
                try? await Task.sleep(for: .milliseconds(400))
                snapshot(w.contentView!.superview!, "native-" + name)
                status.performClick(nil)
                try? await Task.sleep(for: .milliseconds(300))
                precondition(pop.isShown && store.popOpen)
                let host = pop.contentViewController!.view
                let container = host.window!.contentView!
                let appearance = host.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
                print("Popover theme", theme, appearance?.rawValue ?? "unknown")
                precondition(host.bounds.width >= 328 && host.bounds.height >= v.bounds.height - 1)
                snapshot(container.superview ?? container, "popover-" + name)
                snapshot(host, "popover-content-" + name)
                precondition(appearance == (theme == "深色" ? .darkAqua : .aqua))
                status.performClick(nil)
                try? await Task.sleep(for: .milliseconds(120))
                precondition(!pop.isShown && !store.popOpen)
            }
            w.orderOut(nil)
            previousApp?.activate(options: [])
            print("Native status item and popover passed")
        }
        // Exercise an active session without a live policy loop, authorization or a network probe.
        let fixture = Store(store.prefs)
        fixture.initialized = true
        fixture.service = ShaperStatus("ok 8000 2")
        fixture.policy.observe(.external, now: 10)
        fixture.uu.running = true
        fixture.uu.rate = 5_400_000
        fixture.uu.interfaceRate = 6_310_000
        fixture.backgroundRates = [1_900_000, 1_880_000, 1_720_000, 990_000, 910_000]
        fixture.recentHealth = [
            Probe(title: "公网 UDP A", target: "192.0.2.1", sent: 4, replies: [23, 30]),
            Probe(title: "公网 UDP B", target: "192.0.2.2", sent: 4, replies: [18, 19, 23]),
        ]
        fixture.policy.update(congested: true, pressure: true)
        fixture.policy.update(congested: true, pressure: true)
        precondition(!fixture.running && fixture.cap == fixture.liveLimit && fixture.state == "自动降速")
        store.theme = "深色"
        tmp.contentView = NSHostingView(rootView: Root(store: fixture))
        tmp.setContentSize(small)
        tmp.makeFirstResponder(nil)
        tmp.orderBack(nil)
        try? await Task.sleep(for: .milliseconds(240))
        snapshot(tmp.contentView!, "remote-active-example")
        tmp.orderOut(nil)
        store.setAwake(true)
        precondition(store.lease.active)
        store.setAwake(false)
        precondition(!store.lease.active)
        w.close()
        precondition(!store.visible && window == nil)
        let reopened = makeWindow()
        window = reopened
        store.visible = true
        reopened.setFrameOrigin(NSPoint(x: -8000, y: -8000))
        reopened.orderBack(nil)
        let start = ContinuousClock.now
        store.selected = .resources
        reopened.contentView?.layoutSubtreeIfNeeded()
        print("Resource reopen with cached data, layout duration", start.duration(to: .now))
        precondition(store.sampling != nil && store.samples.count > 1 && !store.frame.processes.isEmpty)
        print("Warm resource frame available synchronously", store.samples.count, store.frame.processes.count)
        reopened.close()
        precondition(store.monitor == nil && !store.visible)
        store.setAwake(true)
        precondition(store.lease.active)
        store.shutdown()
        precondition(!store.lease.active)
        print("UI lifecycle passed")
        store.prefs.removePersistentDomain(forName: "cc.b1mango.toolbar.tests.\(getpid())")
        NSApp.terminate(nil)
    }
}
