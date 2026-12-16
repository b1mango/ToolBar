import ServiceManagement
import SwiftUI
import ToolBarCore

struct AwakePage: View {
    @Bindable var store: Store
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: store.awake ? "cup.and.saucer.fill" : "cup.and.saucer").font(
                .system(size: 44, weight: .light)
            ).foregroundStyle(Color.ocean).padding(.bottom, 4)
            if let end = store.awakeUntil {
                Text(end, style: .timer).font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit().multilineTextAlignment(.center)
            } else {
                Text(store.awake ? "手动结束" : "按系统设置休眠").font(.system(size: 23, weight: .semibold))
            }
            Hint(store.awake ? (store.screen ? "Mac 和显示器均保持唤醒" : "系统保持运行，屏幕可按时熄灭") : "开始后，Mac 在空闲时仍可继续下载或处理任务。")
        }.padding(.vertical, 23).frame(maxWidth: .infinity)
        Modes([30, 60, 120, 0], $store.minutes) { [30: "30 分钟", 60: "1 小时", 120: "2 小时", 0: "手动"][$0] ?? "" }
            .disabled(store.awake)
        Toggle("同时保持屏幕常亮", isOn: $store.screen).toggleStyle(.switch).disabled(store.awake)
        Divider()
        HStack {
            Button(store.awake ? "结束防休眠" : "开始防休眠") { store.setAwake(!store.awake) }.buttonStyle(
                ActionStyle(filled: true))
            Spacer()
            if let end = store.awakeUntil { Hint("结束于  " + timeLabel(end)) }
        }
        Hint(store.powerError, error: true)
        Hint("关闭工具窗口后继续生效。到期或退出应用时自动释放，不更改锁屏和合盖策略。")
    }
}
struct ResourcePage: View {
    @Bindable var store: Store
    let names = ["CPU", "内存", "磁盘", "网络"]
    func series(_ h: HostSample) -> Double { [h.cpu, h.mem, h.read + h.write, h.rx + h.tx][store.metric] }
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
        Modes([0, 1, 2, 3], $store.metric) { names[$0] }
        HStack(alignment: .bottom) { summary }.padding(.top, 5)
        VStack(spacing: 5) {
            Trend(data: store.samples.map(series), height: 92)
            HStack {
                Hint(index > 1 ? "双向合计 · 最近 60 次采样" : "最近 60 次采样")
                Spacer()
                Hint("每 1.5 秒更新")
            }
        }
        Divider()
        HStack {
            Text("进程排行").titleStyle()
            Spacer()
            Hint(["单核为 100%", "进程物理占用", "进程读写合计", "外部连接收发合计"][index])
        }
        if rows.isEmpty { Hint("正在等待有效的进程增量数据…") }
        LazyVStack(spacing: 12) {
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
        }
        if index == 3 { Hint("网卡按物理接口统计，不累加代理转发量。经代理的外部连接可能归属于代理进程。") }
    }
}
struct SettingsPage: View {
    @Bindable var store: Store

    var body: some View {
        Text("通用").titleStyle()
        Toggle("登录 Mac 时在菜单栏启动", isOn: Binding(get: { store.login }, set: { store.setLogin($0) })).toggleStyle(
            .switch)
        if !store.loginError.isEmpty {
            Hint(store.loginError, error: true)
            Button("打开系统登录项") { SMAppService.openSystemSettingsLoginItems() }
        }
        HStack {
            Text("外观")
            Spacer()
            Picker("外观", selection: $store.theme) { ForEach(["跟随系统", "浅色", "深色"], id: \.self) { Text($0) } }
                .labelsHidden().frame(width: 150)
        }
        Divider()
        Text("本机网络").titleStyle()
        VStack(spacing: 4) {
            KeyValue("下载入口", Store.url)
            KeyValue("Clash 上游", "127.0.0.1:7897")
            KeyValue("远控结束后解除限速", "15 秒")
            KeyValue("主动测速", "仅手动启动")
        }
        Hint("下载入口仅监听本机。关闭窗口后继续运行，退出 ToolBar 会断开经入口转发的连接。")
        Divider()
        Text("隐私与记录").titleStyle()
        Toggle("在本机保存诊断和测速历史", isOn: $store.historyEnabled).toggleStyle(.switch).onChange(of: store.historyEnabled)
        { _, on in
            if on {
                store.save()
            } else {
                store.prefs.removeObject(forKey: "speed")
                store.prefs.removeObject(forKey: "diagnosis")
            }
        }
        Hint("每类最多保留 30 条。诊断记录包含目标和出口 IP。不会保存代理连接列表和下载链接。")
        HStack {
            Button("清空历史") { store.confirmClear = true }.disabled(store.reports.isEmpty && store.results.isEmpty)
            Spacer()
            Button("退出 ToolBar") { NSApp.terminate(nil) }
        }.alert("清空全部诊断和测速历史？", isPresented: $store.confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { store.clear() }
        }
    }
}
