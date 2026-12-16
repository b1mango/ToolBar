import Foundation

public enum SpeedKind: String, CaseIterable, Codable, Sendable {
    case direct = "直连"
    case proxy = "代理"
    case lan = "局域网"
}
public struct SpeedResult: Codable, Identifiable, Sendable {
    public var id = UUID(), date = Date(), kind: SpeedKind = .direct, target = "", down: Double?, up: Double?,
        route = "", warning = ""
    public init() {}
}
public enum SpeedTest {
    public static func measure(
        _ kind: SpeedKind, port: UInt16, peer: String, lanPort: UInt16,
        progress: @Sendable @escaping (String) -> Void
    ) async throws -> SpeedResult {
        var result = SpeedResult()
        result.kind = kind
        result.target = kind == .lan ? "\(peer):\(lanPort)" : "speed.cloudflare.com"
        if kind == .lan && (!validHost(peer) || lanPort == 0) { throw ToolError("请填写运行 iPerf3 服务的局域网主机和有效端口。") }
        var warnings = [String]()
        for download in [true, false] {
            try Task.checkCancellation()
            let label = download ? "下载" : "上传"
            progress("正在测量" + label)
            do {
                let speed: Double
                if kind == .lan {
                    speed = try await lan(peer, lanPort, download)
                    result.route = "iPerf3 · 3 秒 / 方向"
                } else {
                    let proxyPort = kind == .proxy ? port : nil
                    let task = Task { try await http(proxyPort, download) }
                    let routes = await withTaskCancellationHandler(
                        operation: { () async -> [UInt16: String] in
                            var paths = [UInt16: String]()
                            guard kind == .proxy else { return paths }
                            for _ in 0..<3 {
                                if Task.isCancelled { break }
                                try? await Task.sleep(nanoseconds: 110_000_000)
                                if let matches = try? await Clash.connections() {
                                    for row in matches
                                    where row.host == "speed.cloudflare.com" && !row.chain.isEmpty {
                                        if let source = row.sourcePort { paths[source] = row.route }
                                    }
                                }
                            }
                            return paths
                        }, onCancel: { task.cancel() })
                    let transfer = try await withTaskCancellationHandler(
                        operation: { try await task.value }, onCancel: { task.cancel() })
                    speed = transfer.speed
                    if kind == .direct {
                        result.route = "绕过系统代理 · 保留系统路由"
                    } else {
                        let path = routes[transfer.source] ?? "已请求本地代理，实际节点未观测到"
                        result.route += (result.route.isEmpty ? "" : "  ·  ") + label + "  " + path
                    }
                }
                if download { result.down = speed } else { result.up = speed }
            } catch {
                try Task.checkCancellation()
                warnings.append(label + " · " + error.localizedDescription)
            }
        }
        try Task.checkCancellation()
        result.warning = warnings.joined(separator: "  ")
        if result.route.isEmpty && kind == .proxy { result.route = "已请求本地代理，实际节点未观测到" }
        if result.down == nil && result.up == nil { throw ToolError(result.warning) }
        return result
    }
    static func http(_ proxy: UInt16?, _ download: Bool) async throws -> (speed: Double, source: UInt16) {
        let size = download ? 10_000_000 : 4_000_000
        let proxyArgs = proxy.map { ["--noproxy", "", "-x", "http://127.0.0.1:\($0)"] } ?? ["--noproxy", "*"]
        let count = download ? "%{size_download}" : "%{size_upload}"
        let op =
            download
            ? ["https://speed.cloudflare.com/__down?bytes=\(size)"]
            : [
                "-H", "Content-Type: application/octet-stream", "--data-binary", "@-",
                "https://speed.cloudflare.com/__up",
            ]
        let args =
            [
                "-q", "-fsS", "--max-time", "20", "--connect-timeout", "5", "-o", "/dev/null", "-w",
                "%{http_code} \(count) %{time_total} %{local_port}",
            ] + proxyArgs + op
        let result = try await run(
            "/usr/bin/curl", args, timeout: 23, body: download ? nil : Data(repeating: 0x41, count: size))
        let parts = result.text.split(separator: " ")
        guard result.status == 0, parts.count == 4, let source = UInt16(parts[3]), parts[0].hasPrefix("2"),
            Int(parts[1]) == size, let t = Double(parts[2]), t > 0
        else {
            throw ToolError(result.status == 28 ? "测试超时" : "测试点未完成传输 (\(parts.first ?? "—") / \(result.status))")
        }
        return (Double(size) * 8 / 1_000_000 / t, source)
    }
    static func lan(_ peer: String, _ port: UInt16, _ down: Bool) async throws -> Double {
        let candidates = ["/usr/bin/iperf3-darwin", "/opt/homebrew/bin/iperf3", "/usr/local/bin/iperf3"]
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw ToolError("本机缺少 iPerf3")
        }
        let out = try await run(
            path,
            ["-c", peer, "-p", String(port), "--connect-timeout", "3000", "-J", "-t", "3"] + (down ? ["-R"] : []),
            timeout: 10)
        guard let json = try? JSONSerialization.jsonObject(with: out.data) as? [String: Any],
            let end = json["end"] as? [String: Any], let summary = end["sum_received"] as? [String: Any],
            let speed = summary["bits_per_second"] as? Double, speed > 0
        else { throw ToolError("对端未响应，请确认 iPerf3 服务和端口") }
        return speed / 1e6
    }
}
