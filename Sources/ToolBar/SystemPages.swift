import ServiceManagement
import SwiftUI
import ToolBarCore

struct AwakePage: View {
    @Bindable var store: Store
    var body: some View {
        Instrument(inset: 26) {
            HStack(spacing: 25) {
                ZStack {
                    Circle().stroke(Color.hairline, lineWidth: 1)
                    Circle().inset(by: 7).stroke(
                        Color.ink.opacity(0.26), style: StrokeStyle(lineWidth: 5, dash: [1.3, 4.1]))
                    if let end = store.awakeUntil {
                        // This timeline is only active while the timed lease is visible.
                        TimelineView(.periodic(from: .now, by: 1)) { clock in
                            let remaining = max(0, end.timeIntervalSince(clock.date))
                            Circle().inset(by: 7).trim(
                                from: 0, to: min(1, remaining / Double(max(1, store.minutes * 60)))
                            )
                            .stroke(Color.ocean, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        }
                    }
                    Image(systemName: store.awake ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 38, weight: .light)).foregroundStyle(Color.ocean)
                }.frame(width: 116, height: 116).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 9) {
                    if let end = store.awakeUntil {
                        Text(end, style: .timer).font(.system(size: 34, weight: .medium)).monospacedDigit()
                    } else {
                        Text(store.awake ? "手动结束" : "按系统设置休眠").font(.system(size: 22, weight: .medium))
                    }
                    Text(
                        store.awake
                            ? (store.screen ? "Mac 和显示器均保持唤醒" : "系统保持运行，屏幕可按时熄灭") : "开启后，Mac 在空闲时仍可继续下载或处理任务。"
                    )
                    .font(.system(size: 13)).foregroundStyle(Color.quiet).lineSpacing(3).fixedSize(
                        horizontal: false, vertical: true)
                }
            }
        }
        VStack(alignment: .leading, spacing: 15) {
            Text("保持唤醒时长").titleStyle()
            Modes([30, 60, 120, 0], $store.minutes, label: "保持唤醒时长") {
                [30: "30 分钟", 60: "1 小时", 120: "2 小时", 0: "手动"][$0] ?? ""
            }
            .disabled(store.awake)
            Toggle("同时保持屏幕常亮", isOn: $store.screen).toggleStyle(.switch).disabled(store.awake)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.softBox()
        HStack {
            if let end = store.awakeUntil { Hint("结束于  " + timeLabel(end)) }
            Spacer()
            Button(store.awake ? "结束防休眠" : "开始防休眠") { store.setAwake(!store.awake) }.buttonStyle(
                ActionStyle(filled: true))
        }
        Hint(store.powerError, error: true)
        Hint("关闭工具窗口后继续生效。到期或退出应用时自动释放，不更改锁屏和合盖策略。")
    }
}
struct ResourcePage: View {
    @Bindable var store: Store
    let names = ["CPU", "内存", "磁盘", "网络"]
    func series(_ h: HostSample) -> Double {
        switch store.metric {
        case 0: h.cpu
        case 1: h.mem
        case 2: h.read + h.write
        default: h.rx + h.tx
        }
    }
    func value(_ n: Double) -> String {
        store.metric == 0 ? decimal(n) + "%" : store.metric == 1 ? bytes(n) : speed(n)
    }
    @ViewBuilder var summary: some View {
        let h = store.frame.host
        let ready = store.samples.count > 1
        switch store.metric {
        case 0:
            Stat("CPU 总占用", ready ? decimal(h.cpu) : "—", "%")
            Spacer()
            Hint("\(ProcessInfo.processInfo.activeProcessorCount) 个逻辑核心")
        case 1:
            Stat("已用内存", h.mem > 0 ? decimal(h.mem / 1_073_741_824, 2) : "—", "GiB")
            Spacer()
            Hint("物理内存  " + decimal(h.total / 1_073_741_824, 0) + " GiB")
        case 2:
            Stat("磁盘读取", h.diskAvailable && ready ? speed(h.read) : "—", font: 26)
            Spacer()
            Stat("磁盘写入", h.diskAvailable && ready ? speed(h.write) : "—", highlight: false, font: 26)
        default:
            Stat("网卡下行", ready ? speed(h.rx) : "—", font: 26)
            Spacer()
            Stat("网卡上行", ready ? speed(h.tx) : "—", highlight: false, font: 26)
        }
    }
    var body: some View {
        let index = store.metric
        let rows = store.frame.processes.filter { $0.value(index) > 0 }.sorted {
            $0.value(index) > $1.value(index)
        }
        Modes([0, 1, 2, 3], $store.metric, label: "监控指标") { names[$0] }
        Instrument(inset: 20) {
            VStack(spacing: 13) {
                HStack(alignment: .bottom) { summary }
                VStack(spacing: 7) {
                    Trend(data: store.samples.map(series), height: 92)
                    HStack {
                        Hint((index > 1 ? "双向合计 · " : "") + "最近 \(store.samples.count) 次采样")
                        Spacer()
                        Hint("每 1.5 秒更新")
                    }
                }
            }
        }
        HStack {
            Text("进程排行").titleStyle()
            Spacer()
            Hint(["单核为 100%", "进程物理占用", "进程读写合计", "外部连接收发合计"][index])
        }
        if rows.isEmpty {
            Hint("正在等待有效的进程增量数据…")
        } else {
            LazyVStack(spacing: 11) {
                ForEach(rows.prefix(15)) { p in
                    HStack(spacing: 10) {
                        Text(p.name).lineLimit(1).truncationMode(.middle)
                        Text(String(p.id)).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                        Spacer()
                        GeometryReader { g in
                            Capsule().fill(Color.hairline).overlay(alignment: .leading) {
                                Capsule().fill(Color.ocean.opacity(0.75)).frame(
                                    width: g.size.width * p.value(index) / max(0.001, rows[0].value(index)))
                            }
                        }.frame(width: 92, height: 5)
                        Text(value(p.value(index))).monospacedDigit().frame(width: 98, alignment: .trailing)
                    }.frame(height: 21).contextMenu {
                        Button("查询此进程线路") {
                            store.routeQuery = p.name
                            store.selected = .proxy
                        }
                        Button("查看监听端口") {
                            store.portQuery = String(p.id)
                            store.selected = .ports
                        }
                    }
                }
            }.padding(.horizontal, 15).padding(.vertical, 12).frost()
        }
        if index == 3 { Hint("网卡按物理接口统计，不累加代理转发量。经代理的外部连接可能归属于代理进程。") }
    }
}
struct SettingsPage: View {
    @Bindable var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("外观").titleStyle()
                Spacer()
                Modes(["跟随系统", "浅色", "深色"], $store.theme, label: "外观") { $0 }.frame(width: 284)
            }
            Divider()
            HStack {
                Text(AppVariant.testing ? "测试版不随 Mac 登录启动" : "登录 Mac 时在菜单栏启动")
                Spacer()
                Toggle("登录 Mac 时在菜单栏启动", isOn: Binding(get: { store.login }, set: { store.setLogin($0) }))
                    .labelsHidden().toggleStyle(.switch).disabled(AppVariant.testing)
            }
            if !store.loginError.isEmpty {
                Hint(store.loginError, error: true)
                Button("打开系统登录项") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(ActionStyle())
            }
        }.softBox()
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("系统限速服务").titleStyle()
                    Hint(store.service.ready ? "已授权 · 退出应用后自动解除限速" : store.explanation)
                }
                Spacer()
                if store.needsInstall {
                    Button("授权限速") { store.authorize() }.buttonStyle(ActionStyle(filled: true)).disabled(
                        store.installing)
                } else if !AppVariant.testing {
                    Button("移除服务") { store.confirmRemove = true }.buttonStyle(ActionStyle()).disabled(
                        !store.initialized || store.installing)
                }
            }.alert("移除系统限速服务？", isPresented: $store.confirmRemove) {
                Button("取消", role: .cancel) {}
                Button("移除", role: .destructive) { store.authorize(false) }
            } message: {
                Text("将关闭限速并移除本机的后台服务。其他工具可继续使用。")
            }
            Hint("智能模式在 UU 远控期间限制其他应用的下行总速率。连续 15 秒未检测到画面流后解除，不改动系统代理或 Clash 规则。")
            if !store.authorizationError.isEmpty && store.service.ready {
                Hint(store.authorizationError, error: true)
            }
        }.softBox()
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("在本机保存诊断和测速历史").titleStyle()
                Spacer()
                Toggle("在本机保存诊断和测速历史", isOn: $store.historyEnabled).labelsHidden().toggleStyle(.switch).onChange(
                    of: store.historyEnabled
                ) { _, on in
                    if on {
                        store.save()
                    } else {
                        store.prefs.removeObject(forKey: "speed")
                        store.prefs.removeObject(forKey: "diagnosis")
                    }
                }
            }
            Hint("每类最多保留 30 条。诊断记录包含目标和出口 IP。不会保存代理连接列表和下载链接。")
        }.softBox()
        HStack {
            Button("清空历史") { store.confirmClear = true }.buttonStyle(ActionStyle()).disabled(
                store.reports.isEmpty && store.results.isEmpty)
            Spacer()
            Button("退出 " + AppVariant.name) { NSApp.terminate(nil) }.buttonStyle(ActionStyle())
        }.alert("清空全部诊断和测速历史？", isPresented: $store.confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { store.clear() }
        }
    }
}
