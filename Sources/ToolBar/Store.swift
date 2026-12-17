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
    case menuBar = "菜单栏管理"
    case autopilot = "夜间托管"
    case settings = "设置"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .remote: return "desktopcomputer"
        case .diagnosis: return "waveform.path.ecg"
        case .proxy: return "arrow.triangle.branch"
        case .speed: return "gauge.with.dots.needle.67percent"
        case .ports: return "terminal"
        case .awake: return "cup.and.saucer"
        case .resources: return "cpu"
        case .menuBar: return "menubar.rectangle"
        case .autopilot: return "moon.stars"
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
        case .menuBar: return "菜单栏 状态栏 图标间距 紧凑 松紧 menu bar menubar spacing"
        case .autopilot: return "Overnight Autopilot T3 夜间 离开 单机 收尾 托管 晨报 自动 调度"
        case .settings: return "登录 自启 偏好 主题"
        }
    }
}
@MainActor @Observable final class Store {
    @ObservationIgnored let prefs: UserDefaults
    @ObservationIgnored let limiter = SystemLimiter()
    @ObservationIgnored var generation = 0
    @ObservationIgnored var lastRequest = -1
    @ObservationIgnored var lastRefresh = 0.0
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
    var popOpen = false {
        didSet { if oldValue != popOpen { updateSampling() } }
    }
    @ObservationIgnored var sampling: Task<Void, Never>?
    private enum SamplingMode { case idle, panel, ranking, network }
    @ObservationIgnored private var samplingMode: SamplingMode?
    @ObservationIgnored private var lastSample = 0.0
    var search = ""
    var spacing: MenuBarSpacing
    var toast = ""
    var autopilot: AutopilotPanel?
    var autopilotError = ""
    var confirmBatch: String?
    var stoppingBatch = false
    var allowsWindows = false
    var hostingStyle = "均衡"
    var hostingTime = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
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
    static let limits = [0.5, 1, 1.5, 2, 3, 4, 6, 8]
    var limit = 2.0 {
        didSet {
            prefs.set(limit, forKey: "limit")
            updateLimit()
        }
    }
    var policy = RemotePolicy()
    var uu = UUSample()
    var service = ShaperStatus()
    var installing = false
    var confirmRemove = false
    var authorizationError = ""
    var backgroundRates = [Double]()
    var backgroundRate: Double { max(0, uu.interfaceRate - uu.rate) }
    var liveLimit: Double { Double(service.applied) / 8000 }
    var limited: Bool { service.ready && service.applied > 0 }
    var sharedPath = false
    var recentHealth: [Probe] = []
    var initialized = false
    var showHelp = false
    var historyEnabled = true { didSet { prefs.set(historyEnabled, forKey: "saveHistory") } }
    var cap: Double { policy.cap(mode, limit) }
    var operational: Bool { initialized && service.ready && !sharedPath }
    var previewingLimit: Bool { AppVariant.testing && !service.ready }
    var needsInstall: Bool {
        !AppVariant.testing && initialized && !service.ready
            && (service.error.contains("授权") || service.error.isEmpty)
    }
    var state: String {
        if !initialized || installing { return installing ? "正在授权" : "正在检查" }
        if previewingLimit { return "限速预览" }
        if needsInstall { return "待授权" }
        if !operational { return "已暂停" }
        if service.applied != Int(cap * 8000) { return "正在切换" }
        if mode == .off { return "已关闭" }
        if !limited { return "自动待命" }
        if mode == .fixed { return "固定限速" }
        return liveLimit < limit ? "自动降速" : "远控中"
    }
    var explanation: String {
        if previewingLimit { return "测试版仅预览设置，系统限速需要运行已授权的正式版" }
        if !initialized { return "正在检查系统限速服务" }
        if !authorizationError.isEmpty { return authorizationError }
        if sharedPath { return "UU 使用共享网络通道，已暂停限速以保护画面" }
        if !service.ready { return service.error }
        if mode == .smart && !uu.readable { return "无法读取完整 UU 流量，可切换固定限速" }
        return policy.reason(mode)
    }
    var peer = ""
    var dns = "www.apple.com"
    var diagBusy = false
    var diagError = ""
    var reports: [Diagnosis] = []
    var reportID: UUID?
    var report: Diagnosis? { reports.first { $0.id == reportID } ?? reports.first }
    var routeQuery = "" {
        didSet {
            if oldValue != routeQuery {
                expandedRoute = nil
                routeFilter = .all
            }
        }
    }
    var routeFilter = RouteFilter.all { didSet { expandedRoute = nil } }
    var routeByHost = false { didSet { expandedRoute = nil } }
    var expandedRoute: String?
    var routeDetails = false
    var routing = Routing()
    var routeError = ""
    var routeBusy = false
    var routeTime: Date?
    @ObservationIgnored var rulesUpdated = Date.distantPast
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
    var metric = 0 {
        didSet { if oldValue != metric { updateSampling() } }
    }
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
    init(_ prefs: UserDefaults = .standard, spacing: MenuBarSpacing = MenuBarSpacing()) {
        self.prefs = prefs
        self.spacing = spacing
        selected =
            Tool(rawValue: prefs.string(forKey: "selected") ?? "")
            ?? (AppVariant.autopilotPreview ? .autopilot : .remote)
        mode = LimitMode(rawValue: prefs.string(forKey: "mode") ?? "") ?? .smart
        let saved = prefs.double(forKey: "limit")
        limit = Self.limits.contains(saved) ? saved : 2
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
        guard !downloading else { return }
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
        panel.title = "保存下载"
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
        updateSampling()
        updateLimit()
        checkLogin()
        watch = Task { [weak self] in
            while !Task.isCancelled, let self {
                let pids = NSRunningApplication.runningApplications(withBundleIdentifier: "com.netease.uuremote")
                    .map(\.processIdentifier)
                let value = await detector.detectViewer(pids: pids, port: 7897)
                if Task.isCancelled { return }
                self.uu = value
                backgroundRates = Array((backgroundRates + [backgroundRate]).suffix(50))
                if value.sharedPath || value.kind != .inactive { sharedPath = value.sharedPath }
                policy.observe(value.kind, now: ProcessInfo.processInfo.systemUptime)
                if !policy.active && !value.sharedPath { sharedPath = false }
                updateLimit()
                if limited && policy.active && mode == .smart && healthJob == nil { startHealth() }
                if !limited || !policy.active || mode != .smart {
                    healthJob?.cancel()
                    healthJob = nil
                    recentHealth = []
                }
                let quick =
                    policy.active || value.udp || mode == .fixed
                    || (visible && selected == .remote)
                let seconds = quick ? 1.0 : (value.running ? 2.0 : 4.0)
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }
    func authorize(_ install: Bool = true) {
        guard !AppVariant.testing, !installing else { return }
        installing = true
        authorizationError = ""
        if !install { mode = .off }
        limiter.install(install) { [weak self] ok in
            guard let self else { return }
            self.installing = false
            if !ok {
                self.authorizationError = "未完成授权，请重试"
            } else if install && self.mode == .off {
                self.mode = .smart
            }
            self.lastRequest = -1
            self.updateLimit()
        }
    }
    func startHealth() {
        healthJob = Task {
            while !Task.isCancelled && policy.active && mode == .smart {
                let probes = await Health.sample()
                guard !Task.isCancelled, policy.active, mode == .smart else { return }
                recentHealth = probes
                let busy = backgroundRate > max(100_000, cap * 550_000)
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
        // Never renew or release the installed app's lease from a parallel test build.
        if AppVariant.testing {
            initialized = true
            updateIcon?()
            return
        }
        let target = sharedPath ? 0 : Int(cap * 8000)
        let now = ProcessInfo.processInfo.systemUptime
        guard !installing,
            target != lastRequest || now - lastRefresh > (target > 0 ? 0.8 : (visible || popOpen ? 3 : 12))
        else {
            updateIcon?()
            return
        }
        lastRequest = target
        lastRefresh = now
        generation += 1
        let ticket = generation
        limiter.apply(target) { [weak self] status in
            guard let self, self.running, self.generation == ticket else { return }
            self.initialized = true
            self.service = status
            self.updateIcon?()
        }
        updateIcon?()
    }
    // One history across the popover and the main window. Warm up a pair
    // of process readings once. Offscreen, collect host counters only.
    private func updateSampling() {
        guard running else { return }
        let detail = visible && selected == .resources
        let mode: SamplingMode = detail ? (metric == 3 ? .network : .ranking) : (popOpen ? .panel : .idle)
        guard mode != samplingMode else { return }
        samplingMode = mode
        sampling?.cancel()
        sampling = Task(priority: .utility) { [weak self] in
            var first = true
            while let self, !Task.isCancelled {
                let age = ProcessInfo.processInfo.systemUptime - lastSample
                if age < 0.16 {
                    try? await Task.sleep(for: .seconds(0.16 - age))
                    if Task.isCancelled { return }
                }
                let full = detail || samples.count < 2
                let value = await sampler.sample(includeNetwork: mode == .network, processes: full)
                if Task.isCancelled { return }
                lastSample = ProcessInfo.processInfo.systemUptime
                if full { frame = value } else { frame.host = value.host }
                if samples.count == 60 { samples.removeFirst() }
                samples.append(value.host)
                let interval: Double
                if samples.count < 2 || (first && detail) {
                    interval = 0.22
                } else {
                    switch mode {
                    case .idle: interval = 6
                    case .panel: interval = 1
                    case .ranking, .network: interval = 1.5
                    }
                }
                first = false
                try? await Task.sleep(for: .seconds(interval), tolerance: .milliseconds(interval == 6 ? 800 : 40))
            }
        }
    }

    func refreshPage() {
        updateSampling()
        monitor?.cancel()
        monitor = nil
        guard visible else { return }
        if selected == .menuBar {
            spacing.refresh()
        } else if selected == .proxy {
            monitor = Task {
                while !Task.isCancelled {
                    if autoRefresh || routeTime == nil { await loadRoutes() }
                    try? await Task.sleep(for: .seconds(3))
                }
            }
        } else if selected == .autopilot {
            monitor = Task {
                while !Task.isCancelled {
                    do {
                        let result = try await AutopilotPanel.read()
                        try Task.checkCancellation()
                        autopilot = result
                        autopilotError = ""
                    } catch {
                        guard !Task.isCancelled else { return }
                        autopilot = nil
                        autopilotError = error.localizedDescription
                    }
                    try? await Task.sleep(for: .seconds(10))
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
            let refreshRules = Date().timeIntervalSince(rulesUpdated) > 30 || routing.rules.isEmpty
            var snapshot = try await Clash.snapshot(includeRules: refreshRules)
            if refreshRules { rulesUpdated = Date() } else { snapshot.rules = routing.rules }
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
        guard !AppVariant.testing else { return }
        let status = SMAppService.mainApp.status
        login = status == .enabled || status == .requiresApproval
        loginError = status == .requiresApproval ? "请在系统设置的登录项中批准 ToolBar。" : ""
    }
    func setLogin(_ on: Bool) {
        guard !AppVariant.testing else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            checkLogin()
        } catch {
            checkLogin()
            loginError = "无法修改登录项 · " + error.localizedDescription
        }
    }
    func copy(_ value: String, to board: NSPasteboard = .general) {
        board.clearContents()
        flash(board.setString(value, forType: .string) ? "已复制" : "复制失败")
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
        samplingMode = nil
        for job in [watch, healthJob, monitor, sampling, awakeJob, diagJob, speedJob, copyJob, downloadJob] {
            job?.cancel()
        }
        lease.stop()
        if initialized || generation > 0 { limiter.stop() }
    }
}
