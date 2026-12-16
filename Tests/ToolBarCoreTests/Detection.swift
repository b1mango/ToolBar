import Darwin
import Foundation
import ToolBarCore

/// End-to-end samples from Darwin socket metadata and nettop, without opening a remote session.
func testViewerTraffic(connected: Bool) async throws {
    let receiver = socket(AF_INET, SOCK_DGRAM, 0)
    let sender = socket(AF_INET, SOCK_DGRAM, 0)
    precondition(receiver >= 0 && sender >= 0)
    defer {
        close(receiver)
        close(sender)
    }
    func address(_ fd: Int32) -> sockaddr_in {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                precondition(bind(fd, sa, len) == 0 && getsockname(fd, sa, &len) == 0)
            }
        }
        return addr
    }
    var src = address(sender)
    var dst = address(receiver)
    func connectTo(_ fd: Int32, _ addr: inout sockaddr_in) {
        withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                precondition(connect(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0)
            }
        }
    }
    if connected { connectTo(receiver, &src) }
    connectTo(sender, &dst)
    var packet = [UInt8](repeating: 1, count: 1200)
    func pulse() {
        for _ in 0..<24 {
            precondition(send(sender, packet, 1200, 0) == 1200)
            var descriptor = pollfd(fd: receiver, events: Int16(POLLIN), revents: 0)
            precondition(poll(&descriptor, 1, 500) == 1)
            precondition(recv(receiver, &packet, 1200, MSG_DONTWAIT) == 1200)
        }
    }
    let detector = UUDetector()
    pulse()
    let first = await detector.detect(pids: [getpid()], port: 7897)
    check(first.kind, .inactive)
    try await Task.sleep(for: .milliseconds(120))
    pulse()
    let active = await detector.detect(pids: [getpid()], port: 7897)
    print(
        "UDP", connected ? "connected" : "unconnected", active.udp, active.readable, active.rate,
        active.kind.rawValue)
    fflush(stdout)
    check(active.kind, connected ? .local : .likely)
    let idle = await detector.detect(pids: [getpid()], port: 7897)
    check(idle.kind, .inactive)
    var policy = RemotePolicy()
    policy.observe(active.kind, now: 5)
    check(policy.cap(.smart, 2), connected ? 0 : 2)
    policy.observe(idle.kind, now: 20)
    check(policy.cap(.smart, 2), 0)
}
