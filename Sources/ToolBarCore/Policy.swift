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
        if kind == .external || kind == .likely || kind == .local {
            lastSeen = now
            session = kind
        } else if now - (lastSeen ?? -.infinity) >= 15 {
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
        if mode == .off { return "所有应用按原速下载" }
        if mode == .fixed { return "持续限制其他应用下行，退出远控后仍生效" }
        if !active { return "UU 开始远控时自动限速，结束后恢复原速" }
        if session == .waiting { return "暂未检测到画面流，持续 15 秒后恢复原速" }
        if suspectLine { return "其他下载占用较低，请检查 UU 中转或对端上传" }
        if level > 0 { return "检测到拥塞，网络稳定后逐档恢复" }
        return "其他应用共享下行额度，UU 连接单独放行"
    }
}
