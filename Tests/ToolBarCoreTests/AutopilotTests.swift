import Foundation
import ToolBarCore

func testAutopilot() throws {
    for mode in HostingMode.allCases {
        for style in ["均衡", "省额度", "赶进度", "质量优先"] {
            for windows in [true, false] {
                let prompt = mode.prompt(until: "今天 20:08", style: style, windows: windows)
                for part in [mode.rawValue, "$overnight-autopilot", "今天 20:08", style, "不新增付费", "保留手动暂停"] {
                    check(prompt.contains(part), true)
                }
                check(prompt.contains("可用 Mac 和 Windows"), windows && mode != .mac)
                check(prompt.contains("仅用 Mac"), !windows || mode == .mac)
            }
        }
    }
    let data =
        #"{"watching":true,"routing":"codex-direct","busy":0,"batch":{"id":"00000000000000000000000000000000","mode":"mac","end":1859000000,"closed":null,"jobs":[{"title":"A","phase":"review","note":"待验收"}],"report":true}}"#
    let panel = try JSONDecoder().decode(AutopilotPanel.self, from: Data(data.utf8))
    check(panel.routeLabel, "pro20x 直连 · 托管单并发")
    let occupied = try JSONDecoder().decode(
        AutopilotPanel.self, from: Data(#"{"watching":true,"routing":"codex-direct","busy":2}"#.utf8))
    check(occupied.routeLabel, "pro20x 直连 · 本机占用 2")
    let legacy = try JSONDecoder().decode(
        AutopilotPanel.self, from: Data(#"{"watching":true,"gateway":true,"routing":"configured","waiting":0}"#.utf8))
    check(legacy.routeConfigured, false)
    check(panel.batch?.jobs.first?.label, "待验收")
    check(panel.batch?.name, "单机托管")
    check(panel.batch?.reportURL?.lastPathComponent, "report.md")
    let invalid = data.replacingOccurrences(of: String(repeating: "0", count: 32), with: "../wrong")
    let unsafePanel = try JSONDecoder().decode(AutopilotPanel.self, from: Data(invalid.utf8))
    check(unsafePanel.batch?.reportURL, nil)
    print("Autopilot prompts and panel checks passed")
}
