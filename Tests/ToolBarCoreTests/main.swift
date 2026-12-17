import Foundation
import ToolBarCore

PolicyTests().testAdaptiveLimit()
testPlans()
testGroups()
try testAutopilot()
if CommandLine.arguments.contains("shaper") {
    testControl()
    exit(0)
}
if CommandLine.arguments.count == 4, CommandLine.arguments[1] == "relay",
    let port = UInt16(CommandLine.arguments[2]), let upstream = UInt16(CommandLine.arguments[3])
{
    let service = RelayService(localPort: port, upstream: upstream)
    service.start()
    while let line = readLine() {
        if let n = Double(line) { service.setLimit(mbps: n) }
        let s = service.snapshot()
        print(s.ready, s.bytes, s.flows.map(\.host), s.error)
        fflush(stdout)
    }
    service.stop()
} else if CommandLine.arguments.contains("download") {
    do { try await testDownload() } catch {
        print(error)
        exit(1)
    }
} else {
    try await testServices()
}
print("ToolBar tests passed")
