import Foundation

public enum LimitMode: String, CaseIterable, Codable, Sendable {
    case smart = "智能"
    case fixed = "固定"
    case off = "关闭"
}
public enum SessionKind: String, Sendable {
    case inactive = "未检测到远控"
    case local = "局域网直连"
    case external = "外网会话"
    case likely = "疑似远控"
    case waiting = "等待采样"
}
public struct RemotePolicy: Sendable {
    public init() {}
    public private(set) var session: SessionKind = .waiting
    public private(set) var level = 0
    public private(set) var lastSeen: TimeInterval?
    public private(set) var hasPressure = false
    public private(set) var suspectLine = false
    private var badCount = 0, goodCount = 0
    public mutating func observe(_ kind: SessionKind, now: TimeInterval) {
        if kind == .external || kind == .likely {
            lastSeen = now
            session = kind
        } else if kind == .local || now - (lastSeen ?? -.infinity) >= 15 {
            self = RemotePolicy()
            session = kind
        } else {
            session = .waiting
        }
    }
    public var active: Bool { lastSeen != nil }
    public mutating func update(congested: Bool, pressure: Bool) {
        guard active else { return }
        hasPressure = pressure
        suspectLine = congested && !pressure
        if congested && pressure {
            goodCount = 0
            badCount += 1
            if badCount >= 2 {
                level = min(level + 1, 2)
                badCount = 0
            }
        } else {
            badCount = 0
            goodCount = congested ? 0 : goodCount + 1
            if goodCount >= 4 {
                level = max(0, level - 1)
                goodCount = 0
            }
        }
    }
    public func cap(_ mode: LimitMode, _ limit: Double) -> Double {
        if mode == .off || (mode == .smart && !active) { return 0 }
        return mode == .fixed || level == 0 ? limit : min(limit, level == 1 ? 1 : 0.5)
    }
    public func reason(_ mode: LimitMode) -> String {
        if mode == .off { return "已解除上限，接入的下载按原速传输。" }
        if mode == .fixed { return "所有接入的下载共享固定上限，结束远控后仍生效。" }
        if !active { return session == .local ? "检测到局域网内的对端流量，自动放行。" : "根据 UU 流量识别会话，连续 15 秒无活动后恢复。" }
        if session == .waiting { return "等待 UU 会话恢复，连续 15 秒未检测到活动将解除限速。" }
        if suspectLine { return "探测异常，但受管下载压力低。请检查其他下载、UU 中转或对端上行。" }
        if level > 0 { return "多轮探测异常且下载繁忙，已降速。网络持续稳定后逐档恢复。" }
        return "已检测到 UU 流量。仅限制接入本地入口的下载，UU 保持原线路。"
    }
}
