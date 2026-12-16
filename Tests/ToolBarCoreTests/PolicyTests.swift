import ToolBarCore

final class PolicyTests {
    func testAdaptiveLimit() {
        var health = Health()
        func pings(_ target: String, _ times: [Double]) -> Probe {
            Probe(title: target, target: target, sent: 4, replies: times)
        }
        let a = pings("a", [8, 9, 9, 10])
        let b = pings("b", [15, 15, 15, 15])
        let loss = pings("a", [12, 12])
        let slow = pings("b", [83, 86, 87, 90])
        check(health.evaluate([a, b], busy: false), false)
        check(health.evaluate([loss], busy: true), nil)
        check(health.evaluate([loss, b], busy: true), false)
        check(health.evaluate([loss, slow], busy: true), true)
        check(health.evaluate([a, b], busy: true), false)
        check(health.baseline["a"], 9)
        check(loss.loss, 50)
        check(slow.jitter, 7.0 / 3.0)
        var p = RemotePolicy()
        check(p.cap(.smart, 2), 0)
        p.observe(.likely, now: 0)
        for _ in 0..<6 { p.update(congested: true, pressure: false) }
        check(p.cap(.smart, 2), 2)
        for _ in 0..<2 { p.update(congested: true, pressure: true) }
        check(p.cap(.smart, 2), 1)
        for _ in 0..<2 { p.update(congested: true, pressure: true) }
        check(p.cap(.smart, 2), 0.5)
        check(p.cap(.fixed, 2), 2)
        check(p.cap(.off, 2), 0)
        for _ in 0..<8 { p.update(congested: false, pressure: true) }
        check(p.cap(.smart, 2), 2)
        p.observe(.inactive, now: 14.9)
        check(p.cap(.smart, 2), 2)
        p.observe(.inactive, now: 15)
        check(p.cap(.smart, 2), 0)
        p.observe(.external, now: 20)
        p.observe(.local, now: 21)
        check(p.cap(.smart, 2), 0)
    }
}
