import Foundation
import Network

public struct Transfer: Identifiable, Sendable {
    public let id: UUID
    public let host: String
    public let bytes: Int64
    public let speed: Double
}
public struct RelaySnapshot: Sendable {
    public var ready = false
    public var error = ""
    public var speed = 0.0
    public var flows: [Transfer] = []
    public var bytes: Int64 = 0
    public init() {}
}

/// Only loopback HTTP proxy clients enter this relay. CONNECT payloads remain encrypted.
public final class RelayService: @unchecked Sendable {
    public static let port: UInt16 = 17897
    private let queue = DispatchQueue(label: "cc.b1mango.toolbar.relay", qos: .utility)
    private var listener: NWListener?
    private var clients: [UUID: Tunnel] = [:]
    private var pending: [Tunnel] = []
    private var wakeup: DispatchWorkItem?
    private var ready = false, error = ""
    private var limit = 0.0, tokens = 0.0
    private var stamp = ProcessInfo.processInfo.systemUptime
    private var total: Int64 = 0, prior: Int64 = 0
    private var sampleTime = ProcessInfo.processInfo.systemUptime
    private let upstream: UInt16, port: UInt16
    public init(localPort: UInt16 = RelayService.port, upstream: UInt16 = 7897) {
        self.upstream = upstream
        self.port = localPort
    }
    public func start() { queue.async { self.open() } }
    public func setLimit(mbps: Double) {
        queue.async {
            let newRate = mbps.isFinite && mbps > 0 ? max(0.05, min(mbps, 1000)) * 1_000_000 : 0
            guard self.limit != newRate else { return }
            self.limit = newRate
            self.tokens = 0
            self.stamp = ProcessInfo.processInfo.systemUptime
            self.wakeup?.cancel()
            self.wakeup = nil
            self.pump()
        }
    }
    public var hasClients: Bool { queue.sync { !clients.isEmpty } }
    public func snapshot() -> RelaySnapshot {
        queue.sync {
            let now = ProcessInfo.processInfo.systemUptime
            let dt = max(now - sampleTime, 0.001)
            var s = RelaySnapshot()
            s.ready = ready
            s.error = error
            s.bytes = total
            s.speed = Double(total - prior) / dt
            prior = total
            sampleTime = now
            s.flows = clients.values.map { c in
                let delta = c.bytes - c.prior
                c.prior = c.bytes
                return Transfer(id: c.id, host: c.host, bytes: c.bytes, speed: Double(delta) / dt)
            }.sorted { $0.speed > $1.speed }
            return s
        }
    }
    public func stop() {
        queue.sync {
            ready = false
            listener?.cancel()
            listener = nil
            wakeup?.cancel()
            wakeup = nil
            for c in Array(clients.values) { close(c) }
            pending.removeAll()
        }
    }
    private func open() {
        guard listener == nil else { return }
        guard port != upstream, port != 0, upstream != 0 else {
            error = "入口和上游必须使用不同的有效端口"
            return
        }
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        params.acceptLocalOnly = true
        do {
            let l = try NWListener(using: params)
            listener = l
            error = ""
            l.stateUpdateHandler = { [weak self, weak l] state in
                guard let self, let l, self.listener === l else { return }
                switch state {
                case .ready:
                    self.ready = true
                    self.error = ""
                case .failed(let e), .waiting(let e):
                    self.ready = false
                    self.error = "端口 \(self.port) 不可用 · \(e.localizedDescription)"
                    l.cancel()
                    self.listener = nil
                default: break
                }
            }
            l.newConnectionHandler = { [weak self, weak l] client in
                guard let self, let l, self.listener === l, self.clients.count < 160,
                    case .hostPort(.ipv4(let ip), _) = client.endpoint, ip == .loopback
                else {
                    client.cancel()
                    return
                }
                let server = NWConnection(
                    host: "127.0.0.1", port: NWEndpoint.Port(rawValue: self.upstream)!, using: .tcp)
                let c = Tunnel(client, server)
                self.clients[c.id] = c
                for conn in [client, server] {
                    conn.stateUpdateHandler = { [weak self, weak c] st in
                        guard let self, let c, !c.closed else { return }
                        switch st {
                        case .failed, .waiting, .cancelled: self.close(c)
                        default: break
                        }
                    }
                    conn.start(queue: self.queue)
                }
                self.readClient(c)
                self.readServer(c)
                self.queue.asyncAfter(deadline: .now() + 15) { [weak self, weak c] in
                    if let c, c.host.isEmpty { self?.close(c) }
                }
            }
            l.start(queue: queue)
        } catch { self.error = error.localizedDescription }
    }
    private func close(_ c: Tunnel) {
        guard !c.closed else { return }
        c.closed = true
        c.client.cancel()
        c.server.cancel()
        clients[c.id] = nil
    }
    private func readClient(_ c: Tunnel) {
        c.client.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, err in
            guard let self, !c.closed else { return }
            if err != nil {
                self.close(c)
                return
            }
            var bytes = data
            if c.host.isEmpty {
                c.head.append(data ?? Data())
                if let end = c.head.firstRange(of: Data([13, 10])) {
                    let parts = String(decoding: c.head[..<end.lowerBound], as: UTF8.self).split(separator: " ")
                    guard parts.count == 3, parts[2].hasPrefix("HTTP/1."),
                        let url = URL(string: parts[0] == "CONNECT" ? "https://" + parts[1] : String(parts[1])),
                        ["http", "https"].contains(url.scheme?.lowercased() ?? ""), let host = url.host,
                        !host.isEmpty,
                        url.port != Int(self.port)
                    else {
                        self.close(c)
                        return
                    }
                    c.host = String(host.prefix(253))
                    bytes = c.head
                    c.head = Data()
                } else if !done && c.head.count < 8192 {
                    self.readClient(c)
                    return
                } else {
                    self.close(c)
                    return
                }
            }
            c.server.send(
                content: bytes, contentContext: done ? .finalMessage : .defaultMessage, isComplete: true,
                completion: .contentProcessed { [weak self] err in
                    guard let self, !c.closed else { return }
                    if err != nil { self.close(c) } else if !done { self.readClient(c) }
                })
        }
    }
    private func readServer(_ c: Tunnel) {
        c.server.receive(minimumIncompleteLength: 1, maximumLength: self.limit > 0 ? 16384 : 65536) {
            [weak self] bytes, _, done, err in
            guard let self, !c.closed else { return }
            if err != nil {
                self.close(c)
                return
            }
            guard let bytes, !bytes.isEmpty else {
                self.close(c)
                return
            }
            c.packet = bytes
            c.final = done
            self.pending.append(c)
            self.pump()
        }
    }
    /// One queue for all clients. At most one read per flow is buffered while waiting for credit.
    private func pump() {
        guard wakeup == nil else { return }
        while let c = pending.first {
            if c.closed {
                pending.removeFirst()
                continue
            }
            let n = limit > 0 ? min(c.packet.count, 16384) : c.packet.count
            let now = ProcessInfo.processInfo.systemUptime
            if limit > 0 {
                tokens = min(max(16384, limit * 0.04), tokens + max(0, now - stamp) * limit)
                stamp = now
                if tokens < Double(n) {
                    let item = DispatchWorkItem { [weak self] in
                        self?.wakeup = nil
                        self?.pump()
                    }
                    wakeup = item
                    queue.asyncAfter(deadline: .now() + ((Double(n) - tokens) / limit), execute: item)
                    return
                }
                tokens -= Double(n)
            }
            pending.removeFirst()
            let data = c.packet.prefix(n)
            c.packet.removeFirst(n)
            c.client.send(
                content: data,
                completion: .contentProcessed { [weak self] err in
                    guard let self, !c.closed else { return }
                    if err != nil {
                        self.close(c)
                        return
                    }
                    self.total += Int64(n)
                    c.bytes += Int64(n)
                    if !c.packet.isEmpty {
                        self.pending.append(c)
                        self.pump()
                    } else if c.final {
                        self.close(c)
                    } else {
                        self.readServer(c)
                    }
                })
        }
    }
}
private final class Tunnel: @unchecked Sendable {
    let id = UUID(), client: NWConnection, server: NWConnection
    var closed = false, final = false, host = "", packet = Data(), head = Data()
    var bytes: Int64 = 0, prior: Int64 = 0
    init(_ client: NWConnection, _ server: NWConnection) {
        self.client = client
        self.server = server
    }
}
