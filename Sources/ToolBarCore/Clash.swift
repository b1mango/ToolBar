import Foundation

public struct RouteInfo: Identifiable, Sendable {
    public let id: String, host: String, process: String, proto: String, rule: String, chain: [String],
        bytes: Int64, sourcePort: UInt16?
    public let processPath: String
    public init(
        id: String, host: String, process: String, proto: String, rule: String, chain: [String], bytes: Int64,
        sourcePort: UInt16? = nil, processPath: String = ""
    ) {
        self.id = id
        self.host = host
        self.process = process
        self.proto = proto
        self.rule = rule
        self.chain = chain
        self.bytes = bytes
        self.sourcePort = sourcePort
        self.processPath = processPath
    }
    public var route: String { chain.isEmpty ? "出口未知" : chain.reversed().joined(separator: "  ›  ") }
    public func matches(_ query: String) -> Bool {
        query.isEmpty || [process, host, route, rule].contains { $0.localizedCaseInsensitiveContains(query) }
    }
}
public struct RouteRule: Sendable {
    public let type: String, value: String, policy: String
    public func matches(_ raw: String) -> Bool {
        let q = raw.lowercased()
        let v = value.lowercased()
        guard !q.isEmpty, !v.isEmpty else { return false }
        switch type.lowercased() {
        case "domain", "processname": return q == v
        case "domainsuffix": return q == v || q.hasSuffix("." + v)
        case "domainkeyword": return q.contains(v)
        case "processnameregex": return q.range(of: value, options: .regularExpression) != nil
        default: return false
        }
    }
}
public struct Routing: Sendable {
    public var routes = [RouteInfo](), rules = [RouteRule](), mode = "", port = 0, tun: Bool?
    public init() {}
    public static func lookupKey(_ q: String) -> String {
        let raw = q.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.contains("://"), let host = URL(string: raw)?.host { return host }
        return raw
    }
    public func prediction(_ q: String) -> RouteRule? {
        guard mode == "rule" else { return nil }
        let k = Self.lookupKey(q)
        return rules.first { $0.matches(k) }
    }
}
public enum Clash {
    public static var socketPath: String {
        let user = "/var/run/clash-verge-service/users/\(getuid())/verge-mihomo.sock"
        return [user, "/tmp/verge/verge-mihomo.sock"].first { FileManager.default.fileExists(atPath: $0) } ?? user
    }
    private static func get(_ path: String) async throws -> [String: Any] {
        let out = try await run(
            "/usr/bin/curl",
            [
                "-q", "--max-time", "2", "--noproxy", "*", "--unix-socket", socketPath, "-fsS",
                "http://localhost/" + path,
            ], timeout: 3)
        guard out.status == 0, let object = try? JSONSerialization.jsonObject(with: out.data) as? [String: Any]
        else { throw ToolError("无法读取 Clash Verge 本机接口，请确认内核正在运行。") }
        return object
    }
    public static func connections() async throws -> [RouteInfo] {
        let data = try await get("connections")
        return parseConnections(data)
    }
    static func parseConnections(_ data: [String: Any]) -> [RouteInfo] {
        let list = data["connections"] as? [[String: Any]] ?? []
        return list.compactMap { obj -> RouteInfo? in
            guard let m = obj["metadata"] as? [String: Any], let id = obj["id"] as? String else { return nil }
            let host =
                ["host", "sniffHost", "destinationIP"].compactMap { m[$0] as? String }.first { !$0.isEmpty }
                ?? "未知目标"
            let process = m["process"] as? String ?? ""
            let rule = ["rule", "rulePayload"].compactMap { obj[$0] as? String }.filter { !$0.isEmpty }.joined(
                separator: " · ")
            return RouteInfo(
                id: id, host: host, process: process.isEmpty ? "进程未知" : process,
                proto: (m["network"] as? String ?? "").uppercased(), rule: rule,
                chain: obj["chains"] as? [String] ?? [], bytes: (obj["download"] as? NSNumber)?.int64Value ?? 0,
                sourcePort: UInt16(m["sourcePort"] as? String ?? "")
                    ?? (m["sourcePort"] as? NSNumber)?.uint16Value, processPath: m["processPath"] as? String ?? ""
            )
        }.sorted { $0.bytes > $1.bytes }
    }
    public static func snapshot(includeRules: Bool = true) async throws -> Routing {
        var r = Routing()
        r.routes = try await connections()
        if let conf = try? await get("configs") {
            r.mode = conf["mode"] as? String ?? ""
            r.port = conf["mixed-port"] as? Int ?? 0
            r.tun = (conf["tun"] as? [String: Any])?["enable"] as? Bool
        }
        if includeRules, let raw = try? await get("rules"), let entries = raw["rules"] as? [[String: Any]] {
            r.rules = entries.compactMap { item in
                guard let t = item["type"] as? String, let v = item["payload"] as? String,
                    let p = item["proxy"] as? String
                else { return nil }
                return RouteRule(type: t, value: v, policy: p)
            }
        }
        return r
    }
}

public enum RouteFilter: String, CaseIterable, Sendable {
    case all = "全部"
    case proxy = "代理"
    case direct = "直连"
}
extension RouteInfo {
    public var app: String {
        if let range = processPath.range(of: ".app/") {
            return String(processPath[..<range.lowerBound].split(separator: "/").last ?? "")
        }
        if let i = process.range(of: " Helper") { return String(process[..<i.lowerBound]) }
        return process == "进程未知" ? "未识别应用" : process
    }
    public var label: String {
        switch app {
        case "com.apple.WebKit.Networking": return "WebKit 网络服务"
        case "io.tailscale.ipn.macsys.network-extension", "io.tailscale.ipn.network-extension":
            return "Tailscale 网络扩展"
        default: return app
        }
    }
    public var node: String { chain.first ?? "未识别" }
    public var isDirect: Bool { node.uppercased() == "DIRECT" }
    public var viaProxy: Bool { !chain.isEmpty && !isDirect && !node.uppercased().hasPrefix("REJECT") }
    public var outlet: String { isDirect ? "直连" : node }
}
public struct RouteGroup: Identifiable, Sendable {
    public let id: String, title: String, items: [RouteInfo], byHost: Bool
    public var targets: [String] { Set(items.map { byHost ? $0.app : $0.host }).sorted() }
    public var exits: [String] { Set(items.map(\.outlet)).sorted() }
    public var bytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
    public var direct: Bool { items.allSatisfy(\.isDirect) }
    public var lines: [RouteLine] {
        Dictionary(
            grouping: items, by: { [$0.app, $0.host, $0.route, $0.rule, $0.process].joined(separator: "\u{1F}") }
        ).map { key, values in RouteLine(id: key, rows: values) }.sorted {
            $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes
        }
    }
}
public struct RouteLine: Identifiable, Sendable {
    public let id: String, rows: [RouteInfo]
    public var bytes: Int64 { rows.reduce(0) { $0 + $1.bytes } }
    public var protocols: String { Set(rows.map(\.proto)).sorted().joined(separator: " / ") }
}
extension Routing {
    public func groups(for raw: String, filter: RouteFilter, byHost: Bool) -> [RouteGroup] {
        let q = Self.lookupKey(raw)
        let matches = routes.filter {
            ($0.matches(q) || $0.app.localizedCaseInsensitiveContains(q)
                || $0.label.localizedCaseInsensitiveContains(q))
                && (filter == .all || (filter == .direct ? $0.isDirect : $0.viaProxy))
        }
        return Dictionary(grouping: matches, by: { byHost ? $0.host : $0.app }).map { title, items in
            RouteGroup(id: (byHost ? "host/" : "app/") + title, title: title, items: items, byHost: byHost)
        }.sorted { a, b in
            if a.title == "未识别应用" { return false }
            if b.title == "未识别应用" { return true }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }
}
