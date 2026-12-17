import AppKit
import CryptoKit
import Foundation
import ToolBarCore

/// Serialize lease renewals with release so a late callback cannot reapply a limit after quit.
final class SystemLimiter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "cc.b1mango.toolbar.shaping", qos: .utility)
    private let inspection = AppVariant.testing || CommandLine.arguments.contains("--verify-ui")
    func apply(_ rate: Int, completion: @escaping @MainActor @Sendable (ShaperStatus) -> Void) {
        guard !AppVariant.testing else { return }
        queue.async {
            let result = ShaperStatus.send(self.inspection ? -1 : rate)
            Task { @MainActor in completion(result) }
        }
    }
    func stop() { if !inspection { queue.sync { _ = ShaperStatus.send(0) } } }
    func install(_ install: Bool, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        guard !inspection else { return }
        queue.async {
            let bundle = Bundle.main.bundleURL
            let helper = bundle.appendingPathComponent("Contents/Helpers/ToolBarShaper")
            let script = bundle.appendingPathComponent("Contents/Resources/service.sh")
            let ok: Bool
            do {
                let installer = try String(contentsOf: script, encoding: .utf8)
                let hash = SHA256.hash(data: try Data(contentsOf: helper)).map { String(format: "%02x", $0) }
                    .joined()
                let op = install ? "install" : "uninstall"
                let source = """
                    on run argv
                        set installer to quoted form of item 1 of argv
                        set bundlePath to quoted form of item 2 of argv
                        do shell script ("/bin/sh -c " & installer & " toolbar-installer \(op) " & bundlePath & " \(getuid()) \(hash)") with administrator privileges
                    end run
                    """
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                proc.arguments = ["-e", source, installer, bundle.path]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                try proc.run()
                proc.waitUntilExit()
                ok = proc.terminationStatus == 0
                if ok && install {
                    for _ in 0..<30 {
                        if ShaperStatus.send(-1).ready { break }
                        Thread.sleep(forTimeInterval: 0.1)
                    }
                }
            } catch { ok = false }
            Task { @MainActor in completion(ok) }
        }
    }
}
