import Foundation
import NativeMetrics
import SystemConfiguration

func readName<T>(_ tuple: T) -> String {
    withUnsafeBytes(of: tuple) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
}
public struct Listener: Identifiable, Hashable, Sendable {
    public let pid: Int32, name: String, path: String, address: String, port: Int, proto: String
    public var id: String { "\(pid)/\(address)/\(port)/\(proto)" }
    public var app: String {
        guard let r = path.range(of: ".app/") else { return name }
        return String(path[..<r.lowerBound].split(separator: "/").last ?? "")
    }
    public func matches(_ q: String) -> Bool {
        let key = q.trimmingCharacters(in: .whitespacesAndNewlines)
        if let n = Int(key) { return n == port || n == Int(pid) }
        return key.isEmpty
            || [name, app, path, address, proto].joined(separator: " ").localizedCaseInsensitiveContains(key)
    }
}
public struct HostSample: Sendable {
    public var cpu = 0.0, mem = 0.0, total = Double(ProcessInfo.processInfo.physicalMemory), read = 0.0,
        write = 0.0, rx = 0.0, tx = 0.0, diskAvailable = false
    public init() {}
}
public struct Usage: Identifiable, Sendable {
    public let id: Int32, name: String
    public var cpu = 0.0, mem = 0.0, disk = 0.0, net = 0.0
    public func value(_ index: Int) -> Double {
        switch index {
        case 0: cpu
        case 1: mem
        case 2: disk
        default: net
        }
    }
}
public struct ResourceFrame: Sendable {
    public var host = HostSample(), processes: [Usage] = []
    public init() {}
}
public enum LocalPorts {
    public static func scan() async -> [Listener] {
        var found = Set<Listener>()
        let output = try? await run("/usr/bin/nettop", ["-n", "-x", "-L", "1", "-J", "state"], timeout: 4)
        var pid: Int32 = 0
        var name = ""
        var path = ""
        for line in (output?.text ?? "").split(separator: "\n") {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count > 1 else { continue }
            let first = cols[0]
            if !first.contains("<->") {
                pid = 0
                if let dot = first.lastIndex(of: "."), let id = Int32(first[first.index(after: dot)...]) {
                    pid = id
                    name = String(first[..<dot])
                    path = ""
                }
                continue
            }
            let tcp = first.hasPrefix("tcp")
            let v6 = first.hasPrefix("tcp6") || first.hasPrefix("udp6")
            guard pid > 0,
                tcp
                    ? cols[1] == "Listen"
                    : first.hasPrefix("udp") && (first.hasSuffix("<->*:*") || first.hasSuffix("<->*.*")),
                let firstSpace = first.firstIndex(of: " "), let arrow = first.range(of: "<->")
            else { continue }
            let endpoint = first[first.index(after: firstSpace)..<arrow.lowerBound]
            guard let split = endpoint.lastIndex(of: v6 ? "." : ":"),
                let port = Int(endpoint[endpoint.index(after: split)...]), port > 0
            else { continue }
            if path.isEmpty { path = pathForPID(pid) }
            let addr = String(endpoint[..<split])
            found.insert(
                Listener(
                    pid: pid, name: name, path: path, address: addr == "*" ? (v6 ? "::" : "0.0.0.0") : addr,
                    port: port, proto: tcp ? "TCP" : "UDP"))
        }
        return found.sorted { ($0.port, $0.proto, $0.pid, $0.address) < ($1.port, $1.proto, $1.pid, $1.address) }
    }
}
private func rate(_ current: UInt64, _ last: UInt64, _ dt: Double) -> Double {
    current >= last ? Double(current - last) / dt : 0
}
public actor ResourceSampler {
    private var last = TBHost(), when = 0.0
    private var buffer = [TBTask](repeating: TBTask(), count: 1024)
    private var processTime = 0.0, networkTime = 0.0
    private var prior = [Int32: TBTask](), net = [Int32: UInt64]()
    public init() {}
    public func reset() {
        when = 0
        processTime = 0
        networkTime = 0
        prior = [:]
        net = [:]
    }
    public func sample(includeNetwork: Bool, processes: Bool = true) async -> ResourceFrame {
        // A network process snapshot may suspend. Collect it before updating
        // the baselines so cancelled work cannot overwrite a newer reading.
        var counters = [Int32: UInt64]()
        if processes && includeNetwork,
            let out = try? await run(
                "/usr/bin/nettop", ["-n", "-x", "-L", "1", "-P", "-t", "external", "-J", "bytes_in,bytes_out"],
                timeout: 3)
        {
            for line in out.text.split(separator: "\n") {
                let cols = line.split(separator: ",", omittingEmptySubsequences: false)
                guard cols.count >= 3, let pid = Int32(cols[0].split(separator: ".").last ?? ""),
                    let a = UInt64(cols[1]), let b = UInt64(cols[2])
                else { continue }
                counters[pid] = a + b
            }
        }
        guard !Task.isCancelled else { return ResourceFrame() }
        var h = TBHost()
        _ = tb_host(&h)
        let now = ProcessInfo.processInfo.systemUptime
        let dt = max(0.1, now - when)
        var result = ResourceFrame()
        result.host.mem = Double(h.mem_used)
        result.host.diskAvailable = h.has_disk != 0
        if when > 0 {
            let work = rate(h.user + h.sys + h.nice, last.user + last.sys + last.nice, dt)
            let idle = rate(h.idle, last.idle, dt)
            result.host.cpu = 100 * work / max(1, work + idle)
            result.host.read = rate(h.read, last.read, dt)
            result.host.write = rate(h.written, last.written, dt)
            result.host.rx = rate(h.rx, last.rx, dt)
            result.host.tx = rate(h.tx, last.tx, dt)
        }
        last = h
        when = now
        guard processes else { return result }
        let processInterval = max(0.1, now - processTime)
        let networkInterval = max(0.1, now - networkTime)
        let capacity = Int32(buffer.count)
        let count = Int(tb_tasks(&buffer, capacity))
        var next = [Int32: TBTask]()
        next.reserveCapacity(count)
        result.processes.reserveCapacity(count)
        for t in buffer.prefix(count) {
            var row = Usage(id: t.pid, name: readName(t.name))
            row.mem = Double(t.memory)
            if let old = prior[t.pid] {
                row.cpu = rate(t.cpu_ns, old.cpu_ns, processInterval) / 1e7
                row.disk = rate(t.read + t.written, old.read + old.written, processInterval)
            }
            if let a = counters[t.pid], let b = net[t.pid] { row.net = rate(a, b, networkInterval) }
            if !row.name.isEmpty { result.processes.append(row) }
            next[t.pid] = t
        }
        if count == buffer.count && count < 16384 {
            buffer = [TBTask](repeating: TBTask(), count: count * 2)
        }
        processTime = now
        prior = next
        if includeNetwork {
            networkTime = now
            net = counters
        }
        return result
    }
}
public struct UUSample: Sendable {
    public var kind: SessionKind = .inactive
    public var running = false, readable = true
    public var rate = 0.0, interfaceRate = 0.0
    public var udp = false, sharedPath = false
    public init() {}
}
public actor UUDetector {
    private var prior = [String: UInt64](), stamp = 0.0, rx: UInt64 = 0
    private var helpers = [Int32](), lastDiscovery = 0.0
    private var preceding = false
    public init() {}
    public static func classify(active: Bool, udp: Bool, onlyLocal: Bool, previous: Bool) -> SessionKind {
        if !active { return .inactive }
        if onlyLocal && udp { return .local }
        if udp { return .external }
        return previous ? .likely : .inactive
    }
    private func sample(pids: [Int32]) -> UUSample {
        var r = UUSample()
        r.running = !pids.isEmpty
        let now = ProcessInfo.processInfo.systemUptime
        var storage = [TBEndpoint](repeating: TBEndpoint(), count: 1024)
        var endpoints = [TBEndpoint]()
        for pid in pids {
            let count = tb_endpoints(pid, 1, &storage, 1024)
            if count < 0 {
                r.readable = false
                continue
            }
            endpoints += storage.prefix(Int(count)).filter { $0.remote_port > 0 || $0.udp != 0 }
        }
        let elapsed = now - stamp
        var h = TBHost()
        if tb_network(&h) != 0 {
            if rx > 0 && elapsed > 0 { r.interfaceRate = ToolBarCore.rate(h.rx, rx, elapsed) }
            rx = h.rx
        } else {
            rx = 0
        }
        stamp = now
        guard !endpoints.isEmpty || !r.readable else {
            prior = [:]
            preceding = false
            return r
        }
        r.udp = endpoints.contains { $0.udp != 0 }
        return r
    }
    public func detectViewer(pids: [Int32], port: UInt16) async -> UUSample {
        let now = ProcessInfo.processInfo.systemUptime
        if pids.isEmpty {
            helpers = []
            lastDiscovery = 0
        } else if lastDiscovery == 0 || now - lastDiscovery >= 5 {
            var ids = [Int32](repeating: 0, count: 32)
            let count = Int(tb_uu_helpers(&ids, 32))
            helpers = Array(ids.prefix(count))
            lastDiscovery = now
        }
        let roots = pids.compactMap { pid -> String? in
            let exe = pathForPID(pid)
            guard let match = exe.range(of: "/Contents/MacOS/UURemote", options: .anchored.union(.backwards))
            else { return nil }
            return String(exe[..<match.lowerBound])
        }
        let verified = helpers.filter { pid in
            let path = pathForPID(pid)
            return roots.contains {
                path == $0 + "/Contents/Helpers/UURemoteServer" || path == $0 + "/Contents/MacOS/UURemoteService"
            }
        }
        return await detect(pids: pids + verified, port: port)
    }
    public func detect(pids: [Int32], port: UInt16) async -> UUSample {
        let last = stamp
        var r = sample(pids: pids)
        guard !pids.isEmpty else { return r }
        let dt = stamp - last
        // Idle UURemote holds a TCP signalling link. Only sample detailed bytes for plausible sessions.
        if r.readable && !r.udp && r.interfaceRate < 4800 && !preceding {
            prior = [:]
            return r
        }
        let args = ["-n", "-x", "-L", "1", "-J", "interface,bytes_in"] + pids.flatMap { ["-p", String($0)] }
        guard let out = try? await run("/usr/bin/nettop", args, timeout: 3), out.status == 0 else {
            r.readable = false
            prior = [:]
            preceding = false
            return r
        }
        var next = [String: UInt64]()
        var seen = false
        var allLAN = true
        var activeUDP = false
        var unknownPeer = false
        let local = localIPv4Networks()
        for line in out.text.split(separator: "\n") {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count >= 3, cols[0].contains("<->"), let count = UInt64(cols[2]) else { continue }
            let key = String(cols[0])
            next[key] = count
            guard let before = prior[key] else { continue }
            let delta = rate(count, before, max(1, dt))
            if delta < 1000 || dt > 20 { continue }
            let udp = key.hasPrefix("udp")
            if !udp && delta < 5500 { continue }
            seen = true
            activeUDP = activeUDP || udp
            r.rate += delta
            let remote =
                key.components(separatedBy: "<->").last?.split(separator: ":").first.map(String.init) ?? ""
            if cols[1].hasPrefix("utun") || cols[1].hasPrefix("ppp")
                || ((remote.hasPrefix("127.") || key.contains("<->::1."))
                    && (key.hasSuffix(":\(port)") || key.hasSuffix(".\(port)")))
            {
                r.sharedPath = true
            }
            if remote.hasPrefix("*") || remote.isEmpty { unknownPeer = true }
            if !isLocalIPv4(remote, local) { allLAN = false }
        }
        prior = next
        r.kind = Self.classify(active: seen, udp: activeUDP, onlyLocal: allLAN, previous: preceding)
        if r.kind == .external && unknownPeer { r.kind = .likely }
        preceding = seen
        return r
    }
}
private func localIPv4Networks() -> [(UInt32, UInt32)] {
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0, let head else { return [] }
    defer { freeifaddrs(head) }
    var subnets: [(UInt32, UInt32)] = []
    for cursor in sequence(first: head, next: { $0.pointee.ifa_next }) {
        let a = cursor.pointee
        guard String(cString: a.ifa_name).hasPrefix("en"), let raw = a.ifa_addr, raw.pointee.sa_family == AF_INET,
            let mask = a.ifa_netmask
        else { continue }
        let addr = UnsafeRawPointer(raw).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr.s_addr
        let bits = UnsafeRawPointer(mask).assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr.s_addr
        if bits != 0 { subnets.append((addr, bits)) }
    }
    return subnets
}
private func isLocalIPv4(_ remote: String, _ networks: [(UInt32, UInt32)]) -> Bool {
    if remote.hasPrefix("127.") { return true }
    var ip = in_addr()
    guard inet_pton(AF_INET, remote, &ip) == 1 else { return false }
    return networks.contains { ($0.0 & $0.1) == (ip.s_addr & $0.1) }
}
