import SwiftUI
import ToolBarCore

struct DiagnosisPage: View {
    @Bindable var store: Store

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading) {
                Hint("指定对端 · 可选")
                Field("主机名或 IP", $store.peer, icon: "desktopcomputer")
            }
            VStack(alignment: .leading) {
                Hint("DNS 测试域名")
                Field("www.apple.com", $store.dns, icon: "globe")
            }
        }.disabled(store.diagBusy)
        if store.diagBusy {
            ProgressView().progressViewStyle(.linear)
            Hint("正在探测网关与公网，并分别查询直连和代理出口…")
        }
        if !store.diagError.isEmpty { Hint(store.diagError, error: true) }
        if let report = store.report {
            HStack {
                Text("探测结果").titleStyle()
                Spacer()
                Menu(timeLabel(report.date)) {
                    ForEach(store.reports) { d in
                        Button(timeLabel(d.date) + " · " + d.dnsHost) {
                            store.reportID = d.id
                            store.probeIndex = 0
                        }
                    }
                }.fixedSize()
            }
            VStack(spacing: 7) {
                HStack {
                    Text("探测目标")
                    Spacer()
                    Text("平均延迟").frame(width: 85, alignment: .trailing)
                    Text("抖动").frame(width: 78, alignment: .trailing)
                    Text("未回复").frame(width: 95, alignment: .trailing)
                }.font(.system(size: 12)).foregroundStyle(.secondary)
                ForEach(Array(report.probes.enumerated()), id: \.element.id) { idx, p in
                    Button {
                        store.probeIndex = idx
                    } label: {
                        HStack(spacing: 8) {
                            Text(p.title).fontWeight(.medium)
                            Text(p.target).font(.system(size: 11)).lineLimit(1).foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                            Text(ms(p.latency)).frame(width: 85, alignment: .trailing)
                            Text(ms(p.jitter)).frame(width: 78, alignment: .trailing)
                            Text(p.sent == 0 ? "探测失败" : decimal(p.loss) + "%").frame(
                                width: 95, alignment: .trailing
                            ).foregroundStyle(p.loss > 0 || p.sent == 0 ? Color.orange : Color.primary)
                        }.monospacedDigit().padding(.vertical, 7).contentShape(Rectangle()).background {
                            if idx == store.probeIndex {
                                RoundedRectangle(cornerRadius: 6).fill(Color.ocean.opacity(0.08)).padding(
                                    .horizontal, -7)
                            }
                        }
                    }.buttonStyle(.plain)
                }
                if report.probes.indices.contains(store.probeIndex) {
                    let p = report.probes[store.probeIndex]
                    if !p.replies.isEmpty {
                        Trend(data: p.replies, height: 51)
                        HStack {
                            Hint("\(p.title) · 已回复 \(p.replies.count) / \(p.sent) 次")
                            Spacer()
                            Hint("峰值  " + ms(p.replies.max()))
                        }
                    }
                }
            }
            Divider()
            VStack(spacing: 2) {
                KeyValue("DNS · " + report.dnsHost, report.dns)
                KeyValue("直连出口 IP", report.directIP)
                KeyValue("经 Clash 出口 IP", report.proxyIP)
            }
            Hint(store.diagnosisHint)
        } else if !store.diagBusy {
            EmptyPanel("waveform.path.ecg", "检查从本机到公网的连接", "一次测量网关、两个公网目标和指定对端，记录丢包、延迟、抖动、DNS 与出口 IP。")
            VStack(alignment: .leading, spacing: 7) {
                Text("如何判断卡顿来源").titleStyle()
                Hint("在同一网络分别记录下载繁忙和暂停时的结果。网关正常而公网异常时，优先检查出口拥塞。每项探测 6 次，部分网络会限制 Ping 或外部 DNS。")
            }.softBox()
        }
        Hint("公网对照 Ping 与 UDP DNS 请求。UDP 未回复率仅反映这两个目标，UU 画面丢包以远控面板为准。")
    }
}
struct ProxyPage: View {
    @Bindable var store: Store
    var body: some View {
        let q = Routing.lookupKey(store.routeQuery)
        let r = store.routing
        let rows = r.routes.filter { $0.matches(q) }
        Field("查找应用、进程、域名或线路", $store.routeQuery)
        if !store.routeError.isEmpty {
            Hint(store.routeError, error: true)
        } else {
            HStack {
                Tag(
                    store.routeTime == nil
                        ? "连接中" : r.mode.isEmpty ? "Clash Verge" : "Clash Verge · " + r.mode.uppercased())
                Spacer()
                if store.routeTime != nil {
                    Hint(
                        (r.port > 0 ? "本机 \(r.port)" : "端口未知") + "   ·   TUN "
                            + (r.tun.map { $0 ? "开启" : "关闭" } ?? "未知"))
                }
            }
            if !q.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    if let rule = r.prediction(q) {
                        HStack {
                            Text("规则候选").fontWeight(.medium)
                            Spacer()
                            Text(rule.policy).foregroundStyle(Color.ocean).fontWeight(.semibold)
                        }
                        Hint(rule.type + " · " + rule.value + "。规则集、进程和连接条件可能改变匹配结果。")
                    } else {
                        Hint("没有可直接匹配的简单规则。以实际连接为准。")
                    }
                }.softBox()
            }
            HStack {
                Text("当前连接").titleStyle()
                Hint("\(rows.count) 条")
                Spacer()
                if let t = store.routeTime { Hint(t.formatted(date: .omitted, time: .standard)) }
            }
            if rows.isEmpty {
                EmptyPanel(
                    "point.3.connected.trianglepath.dotted", "未观测到匹配的连接",
                    "打开目标应用并发起访问。Clash 未接管或已经结束的连接可能不可见，无法直接判定出口。")
            } else {
                Hint("按下载量排序，线路从策略组指向实际出口。进程信息由 Mihomo 提供。")
                LazyVStack(spacing: 10) {
                    ForEach(rows) { route in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(route.host).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(bytes(Double(route.bytes))).monospacedDigit().foregroundStyle(.secondary)
                            }
                            Text(route.route).foregroundStyle(Color.ocean).lineLimit(2).textSelection(.enabled)
                            Text(
                                [route.process, route.proto, route.rule].filter { !$0.isEmpty }.joined(
                                    separator: "   ·   ")
                            ).font(.system(size: 12)).lineLimit(2).foregroundStyle(.secondary)
                        }.contextMenu {
                            Button("复制域名") { store.copy(route.host) }
                            Button("复制线路") { store.copy(route.route) }
                        }
                        Divider()
                    }
                }
            }
        }
    }
}
struct SpeedPage: View {
    @Bindable var store: Store
    var body: some View {
        let r = store.shownResult
        Modes(SpeedKind.allCases, $store.speedKind) { $0.rawValue }.disabled(store.speedBusy).onChange(
            of: store.speedKind
        ) { _, _ in store.speedError = "" }
        if store.speedKind == .lan {
            HStack {
                Field("运行 iPerf3 的主机或 IP", $store.speedPeer, icon: "desktopcomputer")
                Field("端口", $store.speedPort, icon: "number").frame(width: 115)
            }.disabled(store.speedBusy)
            HStack {
                Hint("请先在自己的局域网对端启动 iPerf3 服务。每个方向测试 3 秒。 ")
                Spacer()
                Button("复制服务命令") { store.copy("iperf3 -s -p " + String(UInt16(store.speedPort) ?? 5201)) }
            }
        } else {
            Hint(
                "Cloudflare · 固定下载 10 MB、上传 4 MB，计入建连耗时。"
                    + (store.speedKind == .proxy ? "经本机 Clash 7897，出口取决于当前规则。" : "绕过系统代理，仍受 VPN 或 TUN 路由影响。"))
        }
        Divider()
        HStack {
            Stat("下载", r?.down.map { decimal($0) } ?? "待测", r?.down == nil ? "" : "Mbps").frame(
                maxWidth: .infinity, alignment: .leading)
            Stat("上传", r?.up.map { decimal($0) } ?? "待测", r?.up == nil ? "" : "Mbps", highlight: false).frame(
                maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 6)
        if store.speedBusy { ProgressView().progressViewStyle(.linear) }
        if let r {
            Hint(timeLabel(r.date) + "  ·  " + r.route)
            Hint(r.warning, error: true)
        }
        if !store.speedError.isEmpty { Hint(store.speedError, error: true) }
        HStack {
            Button(store.speedBusy ? "停止测速" : "开始测速") {
                if store.speedBusy {
                    store.speedJob?.cancel()
                } else if store.policy.active {
                    store.speedConfirm = true
                } else {
                    store.startSpeed()
                }
            }.buttonStyle(ActionStyle(filled: true))
            Spacer()
            Hint("测速会短时占用带宽")
        }
        .alert("UU 正在远控", isPresented: $store.speedConfirm) {
            Button("取消", role: .cancel) {}
            Button("继续测速") { store.startSpeed() }
        } message: {
            Text("主动测速可能导致短时卡顿。")
        }
        Divider()
        Text("测速历史").titleStyle()
        if store.results.isEmpty {
            EmptyPanel("gauge.with.dots.needle.67percent", "暂无测速记录", "切换直连和代理进行同条件测试，结果将按时间保存在这里。")
        } else {
            ForEach(store.results) { s in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.kind.rawValue + "  ·  " + s.target).lineLimit(1)
                        Hint(timeLabel(s.date))
                    }
                    Spacer()
                    Text(
                        "↓ " + (s.down.map { decimal($0) } ?? "—") + "    ↑ " + (s.up.map { decimal($0) } ?? "—")
                            + " Mbps"
                    ).monospacedDigit()
                }
            }
        }
    }
}
struct PortPage: View {
    @Bindable var store: Store
    var body: some View {
        let rows = store.ports.filter { $0.matches(store.portQuery) }
        Field("输入端口、进程、PID 或协议", $store.portQuery)
        HStack {
            Text("本机监听与 UDP 绑定").titleStyle()
            Hint("\(rows.count) 项")
            Spacer()
            if let date = store.portDate { Hint(date.formatted(date: .omitted, time: .standard)) }
        }
        if rows.isEmpty {
            EmptyPanel("terminal", store.portBusy ? "读取中" : "未发现匹配项", "只显示系统允许读取的本机端口。")
        } else {
            LazyVStack(spacing: 0) {
                ForEach(rows) { row in
                    Button {
                        store.expanded = store.expanded == row.id ? nil : row.id
                    } label: {
                        HStack(spacing: 10) {
                            Text(String(row.port)).fontWeight(.semibold).monospacedDigit().frame(
                                width: 53, alignment: .leading)
                            Text(row.proto).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.ocean)
                            Text(row.name).lineLimit(1)
                            Spacer()
                            Text(row.address).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName: store.expanded == row.id ? "chevron.down" : "chevron.right").font(
                                .system(size: 10)
                            ).foregroundStyle(.secondary)
                        }.frame(height: 40).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if store.expanded == row.id {
                        VStack(alignment: .leading, spacing: 7) {
                            KeyValue("PID · \(row.pid)", row.app)
                            Hint(row.path.isEmpty ? "系统未提供进程路径" : row.path)
                            HStack {
                                Button("复制 PID") { store.copy(String(row.pid)) }
                                Spacer()
                                Button("查询代理线路  ›") {
                                    store.routeQuery = row.name
                                    store.selected = .proxy
                                }.buttonStyle(.link)
                            }
                        }.softBox().padding(.bottom, 10)
                    }
                    Divider()
                }
            }
        }
    }
}
