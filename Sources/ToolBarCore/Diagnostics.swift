import Foundation
import NativeMetrics
import SystemConfiguration

public struct Probe: Codable, Identifiable, Sendable {
    public var id = UUID()
    public let title: String, target: String, sent: Int, replies: [Double]
    public init(title: String, target: String, sent: Int, replies: [Double]) {
        self.title = title
        self.target = target
        self.sent = sent
        self.replies = replies
    }
    public var loss: Double { sent == 0 ? 0 : Double(max(0, sent - replies.count)) / Double(sent) * 100 }
    public var latency: Double? { replies.isEmpty ? nil : replies.reduce(0, +) / Double(replies.count) }
    public var jitter: Double? {
        guard replies.count > 1 else { return nil }
        return zip(replies, replies.dropFirst()).map { abs($0 - $1) }.reduce(0, +) / Double(replies.count - 1)
    }
}
public struct Diagnosis: Codable, Identifiable, Sendable {
    public var id = UUID(), date = Date(), probes = [Probe](), directIP = "", proxyIP = "", dns = "", dnsHost = ""
    public init() {}
}
public enum Diagnostics {
    public static func gateway() -> String? {
        (SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv4" as CFString) as? [String: Any])?["Router"]
            as? String
    }
    public static func ping(_ host: String, title: String, count: Int = 6) async throws -> Probe {
        guard validHost(host), (1...20).contains(count) else { throw ToolError("请输入有效的主机名或 IP 地址") }
        let v6 = host.contains(":")
        let opts = ["-n", "-c", String(count), "-i", "0.3"] + (v6 ? [] : ["-W", "800"]) + [host]
        let output = try await run(v6 ? "/sbin/ping6" : "/sbin/ping", opts, timeout: Double(count) * 0.35 + 5)
        let lines = output.text.components(separatedBy: "\n")
        let times = lines.compactMap { line -> Double? in
            guard let part = line.range(of: "time=") else { return nil }
            return Double(line[part.upperBound...].prefix(while: { $0.isNumber || $0 == "." }))
        }
        guard
            !times.isEmpty || output.text.contains("packets transmitted")
                || output.text.contains("packets received")
        else { throw ToolError("无法探测 \(host)，请检查目标或 DNS") }
        return Probe(title: title, target: host, sent: count, replies: times)
    }
    static func udp(_ resolver: String, title: String, count: Int) async -> Probe {
        var times = [Double]()
        var sent = 0
        for i in 0..<count {
            if Task.isCancelled { break }
            let ms: Double = await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async { continuation.resume(returning: tb_dns_rtt(resolver)) }
            }
            if ms >= 0 { times.append(ms) }
            if ms >= (-1) { sent += 1 }
            if i + 1 < count && ms >= 0 { try? await Task.sleep(for: .milliseconds(250)) }
        }
        return Probe(title: title, target: resolver, sent: sent, replies: times)
    }
    static func dns(_ host: String) async -> String {
        guard validHost(host),
            let result = try? await run(
                "/usr/bin/dig", ["+time=2", "+tries=1", "+noall", "+answer", "+stats", host, "A"], timeout: 4)
        else { return "解析失败" }
        let lines = result.text.components(separatedBy: "\n")
        let ip = lines.first { $0.split(whereSeparator: { $0.isWhitespace }).dropLast().last == "A" }?.split(
            whereSeparator: { $0.isWhitespace }).last
        let time = lines.first { $0.contains("Query time:") }?.components(separatedBy: "time: ").last
        guard let ip, let time else { return "未返回 A 记录" }
        return "\(ip) · \(time)"
    }
    static func exitIP(port: UInt16?) async -> String {
        let args =
            ["-q", "-fsS", "-m", "5"]
            + (port.map { ["--noproxy", "", "-x", "http://127.0.0.1:\($0)"] } ?? ["--noproxy", "*"]) + [
                "https://www.cloudflare.com/cdn-cgi/trace"
            ]
        guard let result = try? await run("/usr/bin/curl", args, timeout: 6),
            let ip = result.text.split(separator: "\n").first(where: { $0.hasPrefix("ip=") })?.dropFirst(3),
            validHost(String(ip))
        else { return "未获取" }
        return String(ip)
    }
    public static func diagnose(peer: String, dnsHost: String, port: UInt16) async throws -> Diagnosis {
        guard (peer.isEmpty || validHost(peer)) && validHost(dnsHost) else {
            throw ToolError("请输入有效的主机名或 IP，域名无需带 https://")
        }
        var report = Diagnosis()
        report.dnsHost = dnsHost
        var hosts = [("公网 Ping A", "223.5.5.5"), ("公网 Ping B", "119.29.29.29")]
        if let router = gateway() { hosts.insert(("本地网关", router), at: 0) }
        if !peer.isEmpty { hosts.append(("指定对端", peer)) }
        async let direct = exitIP(port: nil)
        async let proxy = exitIP(port: port)
        async let resolve = dns(dnsHost)
        async let datagrams = Health.udpSamples(count: 6)
        report.probes = await withTaskGroup(of: (Int, Probe).self) { group in
            for (i, pair) in hosts.enumerated() {
                group.addTask {
                    (
                        i,
                        (try? await ping(pair.1, title: pair.0))
                            ?? Probe(title: pair.0, target: pair.1, sent: 0, replies: [])
                    )
                }
            }
            var rows = [(Int, Probe)]()
            for await x in group { rows.append(x) }
            return rows.sorted { $0.0 < $1.0 }.map(\.1)
        }
        report.probes += await datagrams
        report.directIP = await direct
        report.proxyIP = await proxy
        report.dns = await resolve
        try Task.checkCancellation()
        return report
    }
}
public struct Health: Sendable {
    public var baseline = [String: Double]()
    public init() {}
    public mutating func evaluate(_ results: [Probe], busy: Bool) -> Bool? {
        var adverse = 0
        var valid = 0
        for p in results where p.sent > 0 {
            valid += 1
            let ms = p.latency
            let base = baseline[p.target] ?? 30
            if p.loss >= 25 || (ms ?? 0) > max(base + 35, base * 2.2) || (p.jitter ?? 0) > 35 { adverse += 1 }
            if let ms, p.loss < 1 && !busy {
                baseline[p.target] = baseline[p.target].map { 0.75 * $0 + 0.25 * ms } ?? ms
            }
        }
        guard valid >= 2 else { return nil }
        return adverse >= 2
    }
    static func udpSamples(count: Int) async -> [Probe] {
        async let a = Diagnostics.udp("223.5.5.5", title: "公网 UDP A", count: count)
        async let b = Diagnostics.udp("119.29.29.29", title: "公网 UDP B", count: count)
        return await [a, b]
    }
    public static func sample() async -> [Probe] {
        let datagrams = await udpSamples(count: 4)
        guard !Task.isCancelled else { return [] }
        if datagrams.allSatisfy({ $0.sent == 4 }) && datagrams.contains(where: { !$0.replies.isEmpty }) {
            return datagrams
        }
        // Some networks block third-party DNS completely. Never equate that with video loss.

        async let a = try? Diagnostics.ping("223.5.5.5", title: "公网 Ping A", count: 4)
        async let b = try? Diagnostics.ping("119.29.29.29", title: "公网 Ping B", count: 4)
        return await [a, b].compactMap { $0 }
    }
}
