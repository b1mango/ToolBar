import Foundation

public enum HostingMode: String, CaseIterable, Sendable {
    case night = "夜间托管"
    case away = "离开托管"
    case mac = "单机托管"
    case finish = "收尾托管"

    public var symbol: String {
        switch self {
        case .night: "moon.stars"
        case .away: "figure.walk"
        case .mac: "laptopcomputer"
        case .finish: "flag.checkered"
        }
    }

    public func prompt(until: String, style: String, windows: Bool) -> String {
        let scope: String
        switch self {
        case .night: scope = "按优先级错峰推进未完成任务，验收后给我晨报"
        case .away: scope = "我暂时离开，先做能独立完成的任务，回来时汇报进度和待决策项"
        case .mac: scope = "跳过依赖远端的工作，到时汇报本机成果"
        case .finish: scope = "只修复和验收已有任务，不扩展需求，到时列出遗留项"
        }
        let device = windows && self != .mac ? "可用 Mac 和 Windows" : "仅用 Mac"
        return "开启\(rawValue)，\(scope)。\(until) 截止，\(style)，\(device)。不新增付费，保留手动暂停。$overnight-autopilot"
    }
}

public struct AutopilotPanel: Decodable, Sendable {
    public struct Batch: Decodable, Sendable {
        public struct Job: Decodable, Sendable {
            public let title: String
            public let phase: String
            public let note: String
            public var label: String {
                switch phase {
                case "queued": "排队中"
                case "claimed": "待确认派发"
                case "active": "执行中"
                case "review": "待验收"
                case "decision": "等你决定"
                case "accepted": "已通过"
                case "rejected": "未通过"
                case "blocked": "受阻"
                case "paused": "已暂停"
                case "expired": "已截止"
                default: "待核实"
                }
            }
        }
        public let id: String
        public let mode: String
        public let end: TimeInterval
        public let closed: String?
        public let report: Bool
        public let jobs: [Job]
        public var name: String {
            ["night": "夜间托管", "away": "离开托管", "mac": "单机托管", "finish": "收尾托管"][mode] ?? "托管"
        }
        public var reportURL: URL? {
            guard report, AutopilotPanel.validID(id) else { return nil }
            let folder = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".local/share/overnight-autopilot/runs")
            let file = folder.appendingPathComponent(id).appendingPathComponent("report.md")
            guard
                file.resolvingSymlinksInPath().path
                    == folder.resolvingSymlinksInPath().appendingPathComponent(id).appendingPathComponent(
                        "report.md"
                    ).path
            else { return nil }
            return file
        }
    }
    public let watching: Bool
    public let gateway: Bool
    public let routing: String
    public let waiting: Int
    public let batch: Batch?
    public var routeLabel: String {
        guard gateway else { return "转发器离线" }
        switch routing {
        case "configured": return "已配置单并发 · 排队 \(waiting)"
        case "pending": return "空闲后接入单并发"
        case "direct": return "直连"
        default: return "路由待核实"
        }
    }

    private static var executable: String {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/overnight-autopilot")
            .path
    }
    static func validID(_ id: String) -> Bool {
        id.utf8.count == 32 && id.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
    public static func read() async throws -> Self {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            throw ToolError("尚未安装 Overnight Autopilot。仍可复制指令。")
        }
        let result = try await run(executable, ["panel"], timeout: 5)
        guard result.status == 0, let panel = try? JSONDecoder().decode(Self.self, from: result.data) else {
            throw ToolError("无法读取本机托管状态，稍后会重试。")
        }
        return panel
    }
    public static func stop(_ id: String) async throws {
        guard validID(id) else { throw ToolError("无效的托管批次") }
        let result = try await run(executable, ["stop", id], timeout: 6)
        guard result.status == 0 else { throw ToolError("未能停止派发，请检查当前批次。") }
    }
}
