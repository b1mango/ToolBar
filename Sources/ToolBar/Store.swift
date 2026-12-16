import Observation
import ServiceManagement
import SwiftUI
import ToolBarCore

enum Tool: String, CaseIterable, Identifiable {
    case remote = "远控优先"
    case diagnosis = "网络诊断"
    case proxy = "代理查询"
    case speed = "网络测速"
    case ports = "端口管理"
    case awake = "防休眠"
    case resources = "资源监控"
    case settings = "设置"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .remote: return "rectangle.connected.to.line.below"
        case .diagnosis: return "waveform.path.ecg"
        case .proxy: return "point.3.connected.trianglepath.dotted"
        case .speed: return "gauge.with.dots.needle.67percent"
        case .ports: return "terminal"
        case .awake: return "cup.and.saucer"
        case .resources: return "cpu"
        case .settings: return "gearshape"
        }
    }
    var keywords: String {
        switch self {
        case .remote: return "UU 限速 下载 remote"
        case .diagnosis: return "DNS IP 丢包 延迟 抖动 ping"
        case .proxy: return "clash 线路 规则 节点 mihomo"
        case .speed: return "speed 网速 局域网 iperf3"
        case .ports: return "port pid 监听"
        case .awake: return "唤醒 屏幕 睡眠"
        case .resources: return "CPU 内存 磁盘 进程 网络 占用"
        case .settings: return "登录 自启 偏好 主题"
        }
    }
}
@MainActor @Observable final class Store {
    static let url = "http://127.0.0.1:\(RelayService.port)"
    @ObservationIgnored let prefs: UserDefaults
    @ObservationIgnored let relay = RelayService()
    @ObservationIgnored let detector = UUDetector()
    @ObservationIgnored let sampler = ResourceSampler()
    @ObservationIgnored let lease = AwakeLease()
    @ObservationIgnored var watch: Task<Void, Never>?
    @ObservationIgnored var healthJob: Task<Void, Never>?
    @ObservationIgnored var diagJob: Task<Void, Never>?
    @ObservationIgnored var speedJob: Task<Void, Never>?
    @ObservationIgnored var awakeJob: Task<Void, Never>?
    @ObservationIgnored var monitor: Task<Void, Never>?
    @ObservationIgnored var copyJob: Task<Void, Never>?
    @ObservationIgnored var health = Health()
    @ObservationIgnored var show: ((Tool?) -> Void)?
    @ObservationIgnored var updateIcon: (() -> Void)?
    @ObservationIgnored var applyAppearance: (() -> Void)?
    @ObservationIgnored var running = false
    var selected: Tool = .remote {
        didSet {
            prefs.set(selected.rawValue, forKey: "selected")
            if selected != oldValue { refreshPage() }
        }
    }
    var visible = false { didSet { if visible != oldValue { refreshPage() } } }
    var popOpen = false
    var search = ""
    var toast = ""
    var theme = "跟随系统" {
        didSet {
            prefs.set(theme, forKey: "theme")
            applyAppearance?()
        }
    }
    var mode: LimitMode = .smart {
        didSet {
            prefs.set(mode.rawValue, forKey: "mode")
            if mode != .smart {
                healthJob?.cancel()
                healthJob = nil
                recentHealth = []
            }
            updateLimit()
        }
    }
    var limit = 2.0 {
        didSet {
            prefs.set(limit, forKey: "limit")
            updateLimit()
        }
    }
    var policy = RemotePolicy()
    var uu = UUSample()
    var stats = RelaySnapshot()
    var recentHealth: [Probe] = []
    var initialized = false
    var showHelp = false
    var historyEnabled = true { didSet { prefs.set(historyEnabled, forKey: "saveHistory") } }
    var cap: Double { policy.cap(mode, limit) }
    var operational: Bool { initialized && stats.ready && uu.upstream }
    var state: String {
        if !initialized { return "正在检查" }
        if !operational { return "入口不可用" }
        if mode == .off { return "已关闭" }
        if cap == 0 { return policy.session == .local ? "已放行" : "待命中" }
        if stats.flows.isEmpty { return "等待下载" }
        if mode == .fixed { return "固定限速中" }
        return cap < limit ? "已自动降速" : "智能限速中"
    }
    var explanation: String {
        if !initialized { return "正在检查本地入口和代理端口。" }
        if !stats.ready { return stats.error.isEmpty ? "正在连接本地入口。" : stats.error }
        if !uu.upstream { return "Clash 的本机 7897 端口未响应，请启动 Clash Verge 后重试。" }
        if mode == .smart && !uu.readable { return "无法读取完整 UU 流量，可手动选择固定限速。" }
        return policy.reason(mode)
    }
    var peer = ""
    var dns = "www.apple.com"
    var diagBusy = false
    var diagError = ""
    var reports: [Diagnosis] = []
    var reportID: UUID?
    var report: Diagnosis? { reports.first { $0.id == reportID } ?? reports.first }
    var routeQuery = ""
    var routing = Routing()
    var routeError = ""
    var routeBusy = false
    var routeTime: Date?
    var autoRefresh = true
    var portQuery = ""
    var ports: [Listener] = []
    var portBusy = false
    var expanded: String?
    var portDate: Date?
    var speedKind = SpeedKind.direct
    var speedPeer = ""
    var speedPort = "5201"
    var speedStatus = ""
    var speedError = ""
    var results: [SpeedResult] = []
    var speedConfirm = false
    var speedBusy: Bool { !speedStatus.isEmpty }
    var shownResult: SpeedResult? { results.first { $0.kind == speedKind } }
    var confirmClear = false
    var probeIndex = 0
    var minutes = 60
    var screen = false
    var awakeUntil: Date?
    var awake = false
    var powerError = ""
    var frame = ResourceFrame()
    var samples: [HostSample] = []
    var metric = 0
    var login = false
    var loginError = ""
    var diagnosisHint: String {
        guard let report else { return "" }
        if let first = report.probes.first(where: { $0.title == "本地网关" }), first.sent > 0, first.loss > 0 {
            return "网关探测有未回复，建议先检查 Wi-Fi 或网线。部分路由器会限制 Ping。"
        }
        if Set(report.probes.filter({ $0.title.hasPrefix("公网") && $0.loss > 0 }).map(\.target)).count >= 2 {
            return "多个公网目标出现未回复。请暂停大流量任务并复测，比较网关与公网结果。"
        }
        return "探测结果只反映所选目标。UU 的画面丢包和中转状态请以会话面板为准。"
    }
    init(_ prefs: UserDefaults = .standard) {
        self.prefs = prefs
        selected = Tool(rawValue: prefs.string(forKey: "selected") ?? "") ?? .remote
        mode = LimitMode(rawValue: prefs.string(forKey: "mode") ?? "") ?? .smart
        let saved = prefs.double(forKey: "limit")
        limit = [0.5, 1, 1.5, 2, 3, 4, 6, 8].contains(saved) ? saved : 2
        theme = prefs.string(forKey: "theme") ?? "跟随系统"
        historyEnabled = prefs.object(forKey: "saveHistory") as? Bool ?? true
        if let data = prefs.data(forKey: "diagnosis") {
            reports = (try? JSONDecoder().decode([Diagnosis].self, from: data)) ?? []
        }
        if let data = prefs.data(forKey: "speed") {
            results = (try? JSONDecoder().decode([SpeedResult].self, from: data)) ?? []
        }
    }
    var downloadURL = ""
    var downloadNote = ""
    var downloading = false
    var downloadFailed = false
    @ObservationIgnored var downloadJob: Task<Void, Never>?
    func chooseDownload() {
        guard !downloading, operational else { return }
        guard let url = URL(string: downloadURL.trimmingCharacters(in: .whitespacesAndNewlines)),
            url.scheme?.lowercased() == "https", url.host != nil, url.user == nil, url.password == nil
        else {
            downloadFailed = true
            downloadNote = "请填写有效的 HTTPS 文件链接。"
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = url.lastPathComponent.isEmpty ? "下载文件" : url.lastPathComponent
        panel.canCreateDirectories = true
        panel.title = "保存受管下载"
        panel.prompt = "下载"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        downloading = true
        downloadURL = ""
        downloadNote = "正在下载 \(file.lastPathComponent)"
        downloadFailed = false
        downloadJob = Task {
            defer { downloading = false }
            do {
                try await ManagedDownload.save(url, to: file)
                downloadNote = "已保存到 \(file.path)"
            } catch {
                downloadFailed = !Task.isCancelled
                downloadNote = Task.isCancelled ? "已取消下载" : error.localizedDescription
            }
        }
    }
    func begin() {
        guard !running else { return }
        running = true
        relay.start()
        updateLimit()
        checkLogin()
        watch = Task { [weak self] in
            while !Task.isCancelled, let self {
                let pids = NSRunningApplication.runningApplications(withBundleIdentifier: "com.netease.uuremote")
                    .map(\.processIdentifier)
                let value = await detector.detectViewer(pids: pids, port: 7897)
                if Task.isCancelled { return }
                self.uu = value
                self.stats = relay.snapshot()
                initialized = true
                if !stats.ready && !stats.error.isEmpty { relay.start() }
                policy.observe(value.kind, now: ProcessInfo.processInfo.systemUptime)
                updateLimit()
                if policy.active && mode == .smart && healthJob == nil { startHealth() }
                if !policy.active || mode != .smart {
                    healthJob?.cancel()
                    healthJob = nil
                    recentHealth = []
                }
                let quick =
                    policy.active || value.udp || !stats.flows.isEmpty || popOpen
                    || (visible && selected == .remote)
                let seconds = quick ? 1.5 : 4.0
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }
    func retry() {
        relay.start()
        Task {
            let up = await detector.refreshUpstream(port: 7897)
            uu.upstream = up
            stats = relay.snapshot()
        }
    }
    func startHealth() {
        healthJob = Task {
            while !Task.isCancelled && policy.active && mode == .smart {
                let probes = await Health.sample()
                guard !Task.isCancelled, policy.active, mode == .smart else { return }
                recentHealth = probes
                let busy = stats.speed > max(100_000, cap * 550_000)
                if let bad = health.evaluate(probes, busy: busy) {
                    policy.update(congested: bad, pressure: busy)
                    updateLimit()
                }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }
    func updateLimit() {
        guard running else { return }
        relay.setLimit(mbps: cap)
        updateIcon?()
    }
    func refreshPage() {
        monitor?.cancel()
        monitor = nil
        guard visible else { return }
        if selected == .resources {
            samples = []
            frame = ResourceFrame()
            monitor = Task {
                await sampler.reset()
                while !Task.isCancelled {
                    let value = await sampler.sample(includeNetwork: metric == 3)
                    if Task.isCancelled { return }
                    frame = value
                    samples = Array((samples + [value.host]).suffix(60))
                    try? await Task.sleep(for: .seconds(1.5))
                }
            }
        } else if selected == .proxy {
            monitor = Task {
                while !Task.isCancelled {
                    if autoRefresh || routeTime == nil { await loadRoutes() }
                    try? await Task.sleep(for: .seconds(3))
                }
            }
        } else if selected == .ports {
            loadPorts()
        } else if selected == .settings {
            checkLogin()
        }
    }
    func loadRoutes() async {
        guard !routeBusy else { return }
        routeBusy = true
        defer { routeBusy = false }
        do {
            let snapshot = try await Clash.snapshot()
            try Task.checkCancellation()
            routing = snapshot
            routeError = ""
            routeTime = Date()
        } catch {
            if !Task.isCancelled {
                routeError = error.localizedDescription
                routing = Routing()
                routeTime = nil
            }
        }
    }
    func loadPorts() {
        guard !portBusy else { return }
        portBusy = true
        Task {
            ports = await LocalPorts.scan()
            portBusy = false
            portDate = Date()
        }
    }
    func diagnose() {
        guard !diagBusy else { return }
        diagBusy = true
        diagError = ""
        let target = peer.trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = dns.trimmingCharacters(in: .whitespacesAndNewlines)
        diagJob = Task {
            defer { diagBusy = false }
            do {
                let d = try await Diagnostics.diagnose(peer: target, dnsHost: domain, port: 7897)
                reports = Array(([d] + reports).prefix(30))
                reportID = d.id
                probeIndex = 0
                save()
            } catch { if !Task.isCancelled { diagError = error.localizedDescription } }
        }
    }
    func startSpeed() {
        guard !speedBusy else { return }
        guard speedKind != .lan || (UInt16(speedPort) ?? 0) > 0 else {
            speedError = "端口范围为 1–65535"
            return
        }
        speedStatus = "准备中"
        speedError = ""
        let kind = speedKind
        let target = speedPeer.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = UInt16(speedPort) ?? 5201
        speedJob = Task {
            defer { speedStatus = "" }
            do {
                let s = try await SpeedTest.measure(kind, port: 7897, peer: target, lanPort: port) { phase in
                    Task { @MainActor in if self.speedBusy { self.speedStatus = phase } }
                }
                try Task.checkCancellation()
                results = Array(([s] + results).prefix(30))
                save()
            } catch { if !Task.isCancelled { speedError = error.localizedDescription } }
        }
    }
    func save() {
        guard historyEnabled else { return }
        prefs.set(try? JSONEncoder().encode(results), forKey: "speed")
        prefs.set(try? JSONEncoder().encode(reports), forKey: "diagnosis")
    }
    func clear() {
        reports = []
        results = []
        reportID = nil
        prefs.removeObject(forKey: "speed")
        prefs.removeObject(forKey: "diagnosis")
    }
    func setAwake(_ enabled: Bool) {
        powerError = ""
        if enabled {
            do { try lease.start(screen: screen, seconds: Double(minutes * 60)) } catch {
                powerError = error.localizedDescription
                return
            }
            awake = true
            awakeUntil = minutes == 0 ? nil : Date().addingTimeInterval(Double(minutes * 60))
            awakeJob?.cancel()
            if let until = awakeUntil {
                awakeJob = Task {
                    while !Task.isCancelled && until.timeIntervalSinceNow > 0 {
                        try? await Task.sleep(for: .seconds(min(5, until.timeIntervalSinceNow)))
                    }
                    if !Task.isCancelled { setAwake(false) }
                }
            }
        } else {
            awakeJob?.cancel()
            lease.stop()
            awake = false
            awakeUntil = nil
        }
        updateIcon?()
    }
    func checkLogin() {
        let status = SMAppService.mainApp.status
        login = status == .enabled || status == .requiresApproval
        loginError = status == .requiresApproval ? "请在系统设置的登录项中批准 ToolBar。" : ""
    }
    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            checkLogin()
        } catch {
            checkLogin()
            loginError = "无法修改登录项 · " + error.localizedDescription
        }
    }
    func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        flash("已复制")
    }
    func flash(_ msg: String) {
        toast = msg
        copyJob?.cancel()
        copyJob = Task {
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { toast = "" }
        }
    }
    func shutdown() {
        running = false
        for job in [watch, healthJob, monitor, awakeJob, diagJob, speedJob, copyJob, downloadJob] { job?.cancel() }
        lease.stop()
        relay.stop()
    }
}
