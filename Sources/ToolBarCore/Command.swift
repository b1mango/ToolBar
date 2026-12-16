import Darwin
import Foundation
import NativeMetrics

public struct ToolError: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
struct Output: Sendable {
    let status: Int32, data: Data
    var text: String { String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
}
private final class Child: @unchecked Sendable {
    let process = Process()
    let lock = NSLock()
    var cancelled = false
    func stop() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
        if process.isRunning { process.terminate() }
    }
    func start() throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { throw CancellationError() }
        try process.run()
    }
}
/// Commands never go through a shell or inherit proxy environment overrides.
func run(_ path: String, _ args: [String], timeout: Double = 8, body: Data? = nil) async throws -> Output {
    let job = Child()
    return try await withTaskCancellationHandler(
        operation: {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    let p = job.process
                    let pipe = Pipe()
                    let input = Pipe()
                    p.executableURL = URL(fileURLWithPath: path)
                    p.arguments = args
                    p.environment = [
                        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C", "HOME": NSHomeDirectory(),
                    ]
                    p.standardOutput = pipe
                    p.standardError = FileHandle.nullDevice
                    p.standardInput = body == nil ? FileHandle.nullDevice : input.fileHandleForReading
                    let cancel = DispatchWorkItem { job.stop() }
                    do {
                        if body != nil {
                            guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
                                throw ToolError("无法准备上传管道")
                            }
                        }
                        try job.start()
                        try? input.fileHandleForReading.close()
                        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: cancel)
                        if let body {
                            DispatchQueue.global(qos: .utility).async {
                                try? input.fileHandleForWriting.write(contentsOf: body)
                                try? input.fileHandleForWriting.close()
                            }
                        }
                        var d = Data()
                        while true {
                            let piece = pipe.fileHandleForReading.availableData
                            if piece.isEmpty { break }
                            d.append(piece)
                        }
                        p.waitUntilExit()
                        cancel.cancel()
                        if p.terminationReason == .uncaughtSignal { throw ToolError("操作超时或已取消") }
                        continuation.resume(returning: Output(status: p.terminationStatus, data: d))
                    } catch {
                        cancel.cancel()
                        continuation.resume(throwing: error)
                    }
                }
            }
        }, onCancel: { job.stop() })
}
public func validHost(_ host: String) -> Bool {
    guard !host.isEmpty, host.utf8.count < 254 else { return false }
    var v6 = in6_addr()
    if host.contains(":") { return inet_pton(AF_INET6, host, &v6) == 1 }
    return host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
        !label.isEmpty && label.count <= 63 && label.first != "-" && label.last != "-"
            && label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }
}
public func pathForPID(_ pid: Int32) -> String {
    var buf = [CChar](repeating: 0, count: 4096)
    return tb_path(pid, &buf, 4096) > 0 ? String(cString: buf) : ""
}
