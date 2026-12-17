import Darwin
import Foundation
import NativeMetrics
import ToolBarCore

// The privileged process accepts only a signed client's numeric rate. It discovers the
// physical interfaces and exempt ports itself, never accepting commands or paths over IPC.
private let pf = "/sbin/pfctl"
private let dn = "/usr/sbin/dnctl"
private let pipeID = String(TrafficPlan.pipe)
private let queueID = String(TrafficPlan.queue)
private let anchor = "com.apple/cc.b1mango.toolbar"
private let journal = URL(fileURLWithPath: "/var/run/cc.b1mango.toolbar.state")
private let scoped = ["-a", anchor]
private var shuttingDown = false
private let clock = ProcessInfo.processInfo
private let timeout: Double = 7

@discardableResult private func issue(_ executable: String, _ args: [String], _ text: String? = nil) throws
    -> String
{
    let task = Process()
    let out = Pipe()
    let input = Pipe()
    task.executableURL = URL(fileURLWithPath: executable)
    task.arguments = args
    task.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
    task.standardInput = text == nil ? FileHandle.nullDevice : input.fileHandleForReading
    task.standardOutput = out
    task.standardError = out
    try task.run()
    try? input.fileHandleForReading.close()
    let deadline = DispatchWorkItem { if task.isRunning { task.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + 2, execute: deadline)
    defer { deadline.cancel() }
    if let text {
        try input.fileHandleForWriting.write(contentsOf: Data(text.utf8))
        try input.fileHandleForWriting.close()
    }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw ToolError("system") }
    return String(decoding: data, as: UTF8.self)
}
private struct Lease: Codable {
    var token: String?
    var pipe = false, rules = false, queue = false
    mutating func save() throws {
        if token == nil && !pipe && !queue && !rules {
            if unlink(journal.path) != 0 && errno != ENOENT { throw ToolError("restore") }
            return
        }
        try JSONEncoder().encode(self).write(to: journal, options: .atomic)
    }
    mutating func release() throws {
        if rules {
            try issue(pf, scoped + ["-F", "dummynet"])
            rules = false
            try save()
        }
        if queue {
            if try hasQueue() { try issue(dn, ["queue", "delete", queueID]) }
            queue = false
            try save()
        }
        if pipe {
            if try hasPipe() { try issue(dn, ["pipe", "delete", pipeID]) }
            pipe = false
            try save()
        }
        if let id = token {
            guard UInt64(id) != nil else { throw ToolError("restore") }
            do { try issue(pf, ["-X", id]) } catch {
                if try !issue(pf, ["-s", "info"]).contains("Status: Disabled") { throw error }
            }
            token = nil
            try save()
        }
    }
}
private func hasPipe() throws -> Bool {
    let output = try issue(dn, ["pipe", "list"])
    return output.split(separator: "\n").contains { line in
        Int(line.prefix(while: { $0.isNumber })) == TrafficPlan.pipe && line.contains(":")
    }
}
private func hasQueue() throws -> Bool {
    let output = try issue(dn, ["queue", "list"])
    return output.split(separator: "\n").contains { line in
        line.hasPrefix("q") && Int(line.dropFirst().prefix(while: { $0.isNumber })) == TrafficPlan.queue
    }
}
private final class Shaper {
    var lease = Lease(), rate = 0, plan = TrafficPlan(), verified = 0.0
    var deadline = 0.0, problem = ""
    init() throws {
        if FileManager.default.fileExists(atPath: journal.path) {
            lease = try JSONDecoder().decode(Lease.self, from: Data(contentsOf: journal))
            try lease.release()
        }
    }
    func stop() {
        rate = 0
        plan = TrafficPlan()
        deadline = 0
        do {
            try lease.release()
            problem = ""
        } catch { problem = "restore" }
    }
    func apply(_ bw: Int) throws {
        if bw == 0 {
            stop()
            return
        }
        guard TrafficPlan.rates.contains(bw) else { throw ToolError("system") }
        if problem == "restore" {
            stop()
            guard problem.isEmpty else { throw ToolError("restore") }
        }
        let current = try TrafficPlan.live()
        if current.rules.isEmpty { throw ToolError("interface") }
        if rate == 0 {
            // The system-provided wildcard must already be hooked. Never reload the main ruleset.
            guard try issue(pf, ["-s", "dummynet"]).contains("dummynet-anchor \"com.apple/*\""),
                try !hasPipe(), try !hasQueue()
            else { throw ToolError("conflict") }
            let entries = try issue(pf, ["-a", "com.apple", "-s", "Anchors"])
            if entries.contains("cc.b1mango.toolbar") {
                guard try !issue(pf, scoped + ["-s", "dummynet"]).contains("dummynet ") else {
                    throw ToolError("conflict")
                }
            }
            try issue(pf, scoped + ["-n", "-f", "-"], current.rules)
            let output = try issue(pf, ["-E"])
            guard let line = output.split(separator: "\n").first(where: { $0.contains("Token :") }),
                let key = line.split(separator: " ").last, UInt64(key) != nil
            else { throw ToolError("system") }
            lease.token = String(key)
            lease.pipe = true
            try lease.save()
        }
        if rate != bw { try issue(dn, ["pipe", pipeID, "config", "bw", "\(bw)Kbit/s", "queue", "64"]) }
        if rate == 0 {
            lease.queue = true
            try lease.save()
            // A packet-count cap was too small for bursts from multiplexed QUIC tunnels.
            // Flow queues share one rate but do not let a busy tunnel block another port.
            try issue(
                dn,
                [
                    "queue", queueID, "config", "pipe", pipeID, "weight", "1", "mask", "dst-port", "0xffff",
                    "proto", "0xff", "queue", "1000Kbytes",
                ])
        }
        let changed = plan != current || rate == 0
        if changed {
            lease.rules = true
            try lease.save()
            try issue(pf, scoped + ["-f", "-"], current.rules)
        }
        if changed || rate != bw || clock.systemUptime - verified > 10 {
            let active = try issue(pf, scoped + ["-s", "dummynet"])
            guard active.contains("queue " + queueID), try hasPipe(), try hasQueue(),
                try issue(pf, ["-s", "info"]).contains("Status: Enabled")
            else { throw ToolError("system") }
            verified = clock.systemUptime
        }
        plan = current
        rate = bw
        problem = ""
    }
    func update(_ requested: Int) {
        do { try apply(requested) } catch {
            stop()
            if problem.isEmpty { problem = (error as? ToolError)?.message ?? "system" }
        }
    }
    var reply: String { problem.isEmpty ? "ok \(rate) \(plan.tcp.count+plan.udp.count)" : problem }
}

private func serve(_ uid: uid_t, _ hash: String) throws {
    signal(SIGPIPE, SIG_IGN)
    signal(SIGTERM) { _ in shuttingDown = true }
    signal(SIGINT) { _ in shuttingDown = true }
    umask(0077)
    let server = tb_control_listen(uid)
    guard server >= 0 else { throw ToolError("socket") }
    defer {
        close(server)
        unlink("/var/run/cc.b1mango.toolbar.sock")
    }
    let shaper = try Shaper()
    defer { shaper.stop() }
    var poller = pollfd(fd: server, events: Int16(POLLIN), revents: 0)
    while !shuttingDown {
        let ready = poll(&poller, 1, shaper.rate > 0 ? 500 : 2000)
        if shuttingDown { break }
        if shaper.problem == "restore" || (shaper.rate > 0 && clock.systemUptime >= shaper.deadline) {
            shaper.stop()
        }
        if ready > 0 {
            var fd: Int32 = -1
            let rate = Int(tb_control_read(server, uid, hash, &fd))
            guard fd >= 0 else { continue }
            if TrafficPlan.rates.contains(rate) || rate == 0 {
                shaper.update(rate)
                if shaper.rate > 0 { shaper.deadline = clock.systemUptime + timeout }
            }
            tb_control_reply(fd, shaper.reply)
        } else if shaper.rate > 0 {
            shaper.update(shaper.rate)
        }
    }
}
private func main() throws {
    if CommandLine.arguments == [CommandLine.arguments[0], "--inspect"] {
        let plan = try TrafficPlan.live()
        print("interfaces", plan.interfaces.sorted(), "exempt tcp", plan.tcp.count, "udp", plan.udp.count)
        print(plan.rules)
        return
    }
    guard getuid() == 0, CommandLine.arguments.count == 3, let uid = uid_t(CommandLine.arguments[1]), uid > 0
    else { exit(64) }
    let hash = CommandLine.arguments[2]
    guard hash.utf8.count == 40, hash.allSatisfy({ $0.isHexDigit }) else { exit(64) }
    try serve(uid, hash)
}
do { try main() } catch { exit(1) }
