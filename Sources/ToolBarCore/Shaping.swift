import Darwin
import Foundation
import NativeMetrics

public struct ShaperStatus: Sendable, Equatable {
    public var ready = false, applied = 0, exemptions = 0, error = ""
    public init() {}
    public init(_ reply: String) {
        let parts = reply.split(separator: " ")
        if parts.count == 3, parts[0] == "ok", let bw = Int(parts[1]), let n = Int(parts[2]) {
            ready = true
            applied = bw
            exemptions = n
            return
        }
        switch reply {
        case "update": error = "应用已更新，请重新授权限速服务"
        case "ports": error = "暂时无法确认 UU 端口，已暂停限速"
        case "interface": error = "未检测到可用的物理网卡"
        case "conflict": error = "已有其他网络调节器在运行，已暂停限速"
        case "path": error = "UU 正在使用共享代理或隧道，无法单独豁免，已暂停限速"
        case "restore": error = "限速规则尚未释放，正在重试"
        case "": error = "首次使用需授权 macOS 限速服务"
        default: error = "系统限速未生效，请检查网络服务"
        }
    }
    public static func send(_ rate: Int) -> ShaperStatus {
        var buf = [CChar](repeating: 0, count: 128)
        let found = tb_exchange(Int32(rate), &buf, 128) > 0
        return Self(found ? String(cString: buf) : "")
    }
}
public struct TrafficPlan: Equatable, Sendable {
    public var tcp = Set<Int>(), udp = Set<Int>(), interfaces = Set<String>()
    public init() {}
    public static let pipe = 1832, queue = 1833
    public static let rates: Set<Int> = [4000, 8000, 12000, 16000, 24000, 32000, 48000, 64000]
    public static func portRanges(excluding ports: Set<Int>) -> [String] {
        var ranges = [String]()
        var start = 1
        for port in ports.filter({ (1...65535).contains($0) }).sorted() + [65536] {
            if start < port { ranges.append(start == port - 1 ? String(start) : "\(start):\(port-1)") }
            start = port + 1
        }
        return ranges
    }
    public var rules: String {
        // Only positive, disjoint matches. Unrelated PF pass/block policies remain unchanged.
        var text = ""
        for nic in interfaces.sorted()
        where nic.range(of: "^(en|pdp_ip|bridge)[0-9]+$", options: .regularExpression) != nil {
            for (proto, excluded) in [("tcp", tcp), ("udp", udp.union([67, 68, 546, 547, 5353]))] {
                let ranges = Self.portRanges(excluding: excluded)
                if !ranges.isEmpty {
                    text +=
                        "dummynet in quick on \(nic) proto \(proto) from any to (\(nic)) port { \(ranges.joined(separator:", ")) } pipe \(Self.pipe) queue \(Self.queue)\n"
                }
            }
        }
        return text
    }
    public static func live() throws -> TrafficPlan {
        var plan = TrafficPlan()
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { throw ToolError("interface") }
        defer { freeifaddrs(head) }
        for cur in sequence(first: head, next: { $0.pointee.ifa_next }) {
            let a = cur.pointee
            guard let ip = a.ifa_addr, [AF_INET, AF_INET6].contains(Int32(ip.pointee.sa_family)),
                a.ifa_flags & UInt32(IFF_UP) != 0
            else { continue }
            let name = String(cString: a.ifa_name)
            if name.range(of: "^(en|pdp_ip|bridge)[0-9]+$", options: .regularExpression) != nil {
                plan.interfaces.insert(name)
            }
        }
        guard !plan.interfaces.isEmpty else { throw ToolError("interface") }
        var ids = [Int32](repeating: 0, count: 64)
        var rows = [TBEndpoint](repeating: TBEndpoint(), count: 2048)
        let n = tb_uu_pids(&ids, 64)
        guard n >= 0 else { throw ToolError("ports") }
        for pid in ids.prefix(Int(n)) {
            var count = tb_endpoints(pid, 1, &rows, 2048)
            if count < 0 { count = tb_endpoints(pid, 1, &rows, 2048) }
            guard count >= 0, count < 2048 else { throw ToolError("ports") }
            for row in rows.prefix(Int(count)) where row.port > 0 {
                if row.udp != 0 { plan.udp.insert(Int(row.port)) } else { plan.tcp.insert(Int(row.port)) }
            }
        }
        return plan
    }
}
