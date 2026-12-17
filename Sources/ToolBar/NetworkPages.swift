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
            VStack(spacing: 9) {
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
            }.softBox()
            VStack(spacing: 2) {
                KeyValue("DNS · " + report.dnsHost, report.dns)
                KeyValue("直连出口 IP", report.directIP)
                KeyValue("经 Clash 出口 IP", report.proxyIP)
            }
            Hint(store.diagnosisHint)
        } else if !store.diagBusy {
            Instrument {
                VStack(spacing: 22) {
                    HStack(spacing: 5) {
                        hop("laptopcomputer", "本机")
                        link
                        hop("wifi.router", "网关")
                        link
                        hop("globe", "公网")
                        if !store.peer.isEmpty {
                            link
                            hop("desktopcomputer", "指定对端")
                        }
                    }.padding(.horizontal, 6)
                    Rectangle().fill(Color.hairline).frame(height: 1)
                    Text("每个目标探测 6 次，记录延迟、抖动和未回复率，同时查询 DNS 和出口 IP。")
                        .foregroundStyle(Color.quiet).font(.system(size: 12)).lineSpacing(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("定位卡顿").titleStyle()
                Hint("分别在下载中和暂停下载后测一次。若网关稳定，只有公网延迟升高，优先检查出口拥塞。")
            }.softBox()
        }
        Hint("部分网络会限制 Ping 或外部 DNS。UDP 未回复率仅反映探测目标，UU 画面丢包请看远控面板。")
    }
    func hop(_ symbol: String, _ name: String) -> some View {
        VStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(Color.ocean).frame(
                height: 34)
            Text(name).fontWeight(.medium)
        }.frame(width: 72)
    }
    var link: some View {
        Rectangle().fill(
            LinearGradient(
                colors: [.ocean.opacity(0.16), .ocean.opacity(0.76), .ocean.opacity(0.16)], startPoint: .leading,
                endPoint: .trailing)
        )
        .frame(height: 1).offset(y: -13)
    }
}
struct SpeedPage: View {
    @Bindable var store: Store
    var body: some View {
        let r = store.shownResult
        Modes(SpeedKind.allCases, $store.speedKind, label: "测速线路") { $0.rawValue }.disabled(store.speedBusy)
            .onChange(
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
        Instrument {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 24) {
                    Stat("下载", r?.down.map { decimal($0) } ?? "—", "Mbps").frame(
                        maxWidth: .infinity, alignment: .leading)
                    Rectangle().fill(Color.hairline).frame(width: 1, height: 52)
                    Stat("上传", r?.up.map { decimal($0) } ?? "—", "Mbps", highlight: false).frame(
                        maxWidth: .infinity, alignment: .leading)
                }
                if store.speedBusy { ProgressView().progressViewStyle(.linear) }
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
                    Text("测速会短时占用带宽").font(.system(size: 12)).foregroundStyle(Color.quiet)
                }
            }
        }
        .alert("UU 正在远控", isPresented: $store.speedConfirm) {
            Button("取消", role: .cancel) {}
            Button("继续测速") { store.startSpeed() }
        } message: {
            Text("主动测速可能导致短时卡顿。")
        }
        if let r {
            Hint(timeLabel(r.date) + "  ·  " + r.route)
            Hint(r.warning, error: true)
        }
        if !store.speedError.isEmpty { Hint(store.speedError, error: true) }
        Text("测速历史").titleStyle()
        if store.results.isEmpty {
            Hint("暂无记录。测速后，可以在这里对比不同线路的上传和下载速度。")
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
                        }.frame(height: 46).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if store.expanded == row.id {
                        VStack(alignment: .leading, spacing: 7) {
                            KeyValue("PID · \(row.pid)", row.app)
                            Hint(row.path.isEmpty ? "系统未提供进程路径" : row.path)
                            HStack {
                                Button("复制 PID") { store.copy(String(row.pid)) }.buttonStyle(ActionStyle())
                                Spacer()
                                Button("查询代理线路  ›") {
                                    store.routeQuery = row.name
                                    store.selected = .proxy
                                }.buttonStyle(.plain).foregroundStyle(Color.ocean)
                            }
                        }.padding(12).background(Color.subtle, in: RoundedRectangle(cornerRadius: 10)).padding(
                            .bottom, 10)
                    }
                    if row.id != rows.last?.id { Divider() }
                }
            }.padding(.horizontal, 16).padding(.vertical, 4).frost()
        }
    }
}
