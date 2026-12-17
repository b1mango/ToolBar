import ToolBarCore

func testGroups() {
    var routing = Routing()
    let path = "/Applications/Browser.app/Contents/Frameworks/Renderer.app/Contents/MacOS/Renderer"
    routing.routes = [
        RouteInfo(
            id: "a", host: "cdn.example.com", process: "Renderer", proto: "TCP", rule: "domain",
            chain: ["node", "group"], bytes: 100, processPath: path),
        RouteInfo(
            id: "b", host: "cdn.example.com", process: "Renderer", proto: "UDP", rule: "domain",
            chain: ["node", "group"], bytes: 120, processPath: path),
        RouteInfo(
            id: "c", host: "example.org", process: "Browser", proto: "TCP", rule: "domain", chain: ["DIRECT"],
            bytes: 15),
        RouteInfo(id: "d", host: "example.org", process: "other", proto: "TCP", rule: "", chain: [], bytes: 18),
    ]
    let groups = routing.groups(for: "Browser", filter: .all, byHost: false)
    check(groups.count, 1)
    check(groups[0].items.count, 3)
    check(groups[0].exits.count, 2)
    check(groups[0].bytes, 235)
    check(groups[0].lines.count, 2)
    check(routing.groups(for: "https://cdn.example.com/path", filter: .proxy, byHost: true).first?.items.count, 2)
    check(routing.groups(for: "", filter: .direct, byHost: true).first?.items.count, 1)
    check(routing.groups(for: "", filter: .proxy, byHost: false).first?.lines.first?.protocols, "TCP / UDP")
}
