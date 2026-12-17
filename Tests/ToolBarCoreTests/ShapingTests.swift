import Foundation
import ToolBarCore

func testPlans() {
    check(TrafficPlan.portRanges(excluding: []), ["1:65535"])
    check(TrafficPlan.portRanges(excluding: [1, 3, 4, 5, 65535]), ["2", "6:65534"])
    var plan = TrafficPlan()
    plan.interfaces = ["en0", "en6", "lo0", "en0\nblock drop all"]
    plan.tcp = [52662]
    plan.udp = [12345, 12346]
    let rules = plan.rules
    precondition(!rules.contains("block") && !rules.contains("lo0"))
    precondition(rules.contains("1:52661, 52663:65535") && rules.contains("5354:12344, 12347:65535"))
    check(rules.split(separator: "\n").count, 4)
    for value in ["", "update", "conflict", "ports", "restore", "system"] {
        check(ShaperStatus(value).ready, false)
    }
    check(ShaperStatus("ok 16000 4").applied, 16000)
}
func testControl() {
    while let line = readLine(), let n = Int(line) {
        let response = ShaperStatus.send(n)
        print(response.ready, response.applied, response.exemptions, response.error)
        fflush(stdout)
    }
}
