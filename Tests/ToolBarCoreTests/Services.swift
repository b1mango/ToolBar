import Foundation
import ToolBarCore

func testServices() async throws {
    check(validHost("--help"), false)
    check(validHost("x y.com"), false)
    check(validHost("example.com"), true)
    check(validHost("::1"), true)
    check(UUDetector.classify(active: true, udp: true, onlyLocal: true, previous: false), .local)
    check(UUDetector.classify(active: true, udp: true, onlyLocal: false, previous: false), .external)
    check(UUDetector.classify(active: true, udp: false, onlyLocal: false, previous: true), .likely)
    try await testViewerTraffic(connected: true)
    try await testViewerTraffic(connected: false)
    let lease = AwakeLease()
    try lease.start(screen: false, seconds: 2)
    check(lease.active, true)
    lease.stop()
    check(lease.active, false)
    let m = ResourceSampler()
    _ = await m.sample(includeNetwork: true)
    try await Task.sleep(nanoseconds: 600_000_000)
    let f = await m.sample(includeNetwork: true)
    print(
        "processes", f.processes.count, "CPU", f.host.cpu, "mem", f.host.mem, "disk", f.host.diskAvailable, "rx",
        f.host.rx)
    precondition(f.processes.count > 5 && f.host.mem > 0 && f.host.cpu >= 0 && f.host.cpu <= 100)
    let hostOnly = await m.sample(includeNetwork: false, processes: false)
    precondition(hostOnly.processes.isEmpty && hostOnly.host.mem > 0)
    let next = await m.sample(includeNetwork: false)
    precondition(next.processes.count > 5 && next.processes.allSatisfy { $0.cpu >= 0 && $0.net == 0 })
    let ports = await LocalPorts.scan()
    print("listeners", ports.count, "Clash", ports.filter { $0.port == 7897 }.map(\.name))
    let local = try await Diagnostics.ping("127.0.0.1", title: "loopback", count: 3)
    check(local.loss, 0)
    check(local.replies.count, 3)
    if CommandLine.arguments.contains("network") {
        let clash = try await Clash.snapshot()
        print("Mihomo", clash.mode, clash.port, "observed", clash.routes.count, "rules", clash.rules.count)
        precondition(!clash.mode.isEmpty && !clash.rules.isEmpty)
        print(
            "routes", clash.prediction("UURemote")?.policy ?? "?",
            clash.prediction("https://us.aws.cdn.hf.co/test")?.policy ?? "?")
        let d = try await Diagnostics.diagnose(peer: "127.0.0.1", dnsHost: "www.apple.com", port: 7897)
        print(
            "probes", d.probes.map { $0.replies.count }, "dns ok", d.dns.contains("msec"), "egress",
            d.directIP != "未获取", d.proxyIP != "未获取")
        precondition(
            d.probes.first(where: { $0.title == "指定对端" })?.replies.count == 6
                && d.probes.suffix(2).allSatisfy { $0.sent == 6 && !$0.replies.isEmpty } && d.dns.contains("msec")
                && d.directIP != "未获取" && d.proxyIP != "未获取")
        for k in [SpeedKind.direct, .proxy] {
            let s = try await SpeedTest.measure(k, port: 7897, peer: "", lanPort: 5201, progress: { _ in })
            precondition((s.down ?? 0) > 0 && (s.up ?? 0) > 0)
            print(k, "down", s.down ?? 0, "up", s.up ?? 0, "observed", !s.route.contains("未观测"), s.warning)
        }
    }
    if CommandLine.arguments.contains("lan") {
        let s = try await SpeedTest.measure(
            .lan, port: 7897, peer: "127.0.0.1", lanPort: 25261, progress: { _ in })
        print("iPerf loopback", s.down ?? 0, s.up ?? 0, s.warning)
        precondition(s.down != nil && s.up != nil)
    }
}
func testDownload() async throws {
    let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: target) }
    let source = URL(string: "https://speed.cloudflare.com/__down?bytes=5000000")!
    let start = Date()
    try await ManagedDownload.save(source, to: target)
    let count = try Data(contentsOf: target).count
    print("downloaded bytes", count, "seconds", Date().timeIntervalSince(start))
    fflush(stdout)
    guard count == 5_000_000 else { throw ToolError("unexpected download size") }
    do {
        try await ManagedDownload.save(source, to: target)
        preconditionFailure("overwrote existing file")
    } catch {}
}
