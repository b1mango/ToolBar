import AppKit
import SwiftUI
import ToolBarCore

extension AppDelegate {
    func verifyUI() async {
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
            "artifacts/views")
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
        let tools: [Tool] = [.remote, .diagnosis, .proxy, .speed, .ports, .awake, .resources, .settings]
        for (n, t) in tools.enumerated() {
            store.theme = n % 2 == 0 ? "浅色" : "深色"
            store.selected = t
            w.setContentSize(n % 2 == 0 ? NSSize(width: 904, height: 694) : NSSize(width: 780, height: 625))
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
            if t == .proxy {
                store.autoRefresh = false
                store.expandedRoute = store.routing.groups(for: "", filter: .all, byHost: false).first?.id
                try? await Task.sleep(for: .milliseconds(220))
                snapshot(w.contentView!, "proxy-expanded")
                // Keep a shareable view with synthetic data separate from the private live snapshots.
                let original = store.routing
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
                store.routing = original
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
        store.showHelp = true
        try? await Task.sleep(for: .milliseconds(350))
        snapshot(w.contentView!, "remote-min")
        store.mode = .smart
        let v = NSHostingView(rootView: QuickPanel(store: store))
        let tmp = NSWindow(
            contentRect: .init(origin: .zero, size: v.fittingSize), styleMask: [.borderless], backing: .buffered,
            defer: false)
        tmp.contentView = v
        tmp.setFrameOrigin(.init(x: -9000, y: -9000))
        tmp.orderBack(nil)
        try? await Task.sleep(for: .milliseconds(200))
        snapshot(v, "menu")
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
        store.selected = .resources
        precondition(store.monitor != nil)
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
