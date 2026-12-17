import SwiftUI
import ToolBarCore

extension Store {
    var limitText: String {
        if !initialized || !service.ready { return "—" }
        return limited ? decimal(liveLimit) : "不限速"
    }
    var indicator: Color { !initialized || mode == .off ? .secondary : operational ? .ocean : .orange }
}
struct RemotePage: View {
    @Bindable var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 24) {
                Stat("其他应用下行总上限", store.limitText, store.limited ? "MB/s" : "", font: 32).frame(
                    minWidth: 152, alignment: .leading)
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 6) {
                        Text("其他下行估算").foregroundStyle(.secondary)
                        Text(speed(store.backgroundRate)).monospacedDigit().fontWeight(.medium)
                    }.font(.system(size: 12))
                    Trend(data: store.backgroundRates, height: 54)
                }
            }
            Divider()
            HStack(spacing: 10) {
                Image(systemName: "display").font(.system(size: 16, weight: .medium)).foregroundStyle(Color.ocean)
                Text("UU 远程").fontWeight(.semibold)
                Text(store.uu.running ? store.policy.session.rawValue : "未运行").foregroundStyle(.secondary)
                Spacer()
                if store.limited && store.service.exemptions > 0 {
                    Label("已豁免", systemImage: "checkmark.shield.fill").foregroundStyle(Color.ocean).help(
                        "已排除 \(store.service.exemptions) 个 UU 本地端口")
                }
                if store.uu.running {
                    Text(store.uu.readable ? speed(store.uu.rate) : "—").monospacedDigit().frame(
                        minWidth: 66, alignment: .trailing
                    ).help("检测到的 UU 活跃流量")
                }
            }
        }.padding(20).background(
            LinearGradient(
                colors: [Color.ocean.opacity(0.105), Color.ocean.opacity(0.025)], startPoint: .topLeading,
                endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 17)
        ).overlay(RoundedRectangle(cornerRadius: 17).stroke(Color.ocean.opacity(0.14)))
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("限速模式").titleStyle()
                Spacer()
                Modes(LimitMode.allCases, $store.mode) { $0.rawValue }.frame(width: 246)
            }
            HStack(spacing: 10) {
                Hint(store.explanation, error: store.initialized && !store.operational)
                Spacer(minLength: 0)
                if store.needsInstall {
                    Button("授权限速") { store.authorize() }.buttonStyle(ActionStyle(filled: true)).disabled(
                        store.installing)
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.mode == .fixed ? "固定上限" : "远控时的上限").titleStyle()
                    Hint(store.mode == .smart ? "网络拥塞且下载繁忙时，自动降低上限" : "多条下载共享同一上限")
                }
                Spacer()
                Picker("下载上限", selection: $store.limit) {
                    ForEach([0.5, 1, 1.5, 2, 3, 4, 6, 8], id: \.self) { v in Text(decimal(v) + " MB/s").tag(v) }
                }.labelsHidden().frame(width: 127).controlSize(.large).disabled(store.mode == .off)
            }.padding(.vertical, 3)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(Color.ocean)
                Hint("自动排除 UU。其余应用共用限额，包括前台网页、视频和后台下载。")
            }.padding(.top, 3)
            if !store.recentHealth.isEmpty {
                HStack {
                    ForEach(store.recentHealth) { p in
                        Tag(
                            p.title + "  " + ms(p.latency) + "  ·  " + decimal(p.loss, 0) + "% 未回复",
                            p.loss > 0 ? .orange : .ocean)
                    }
                }
            }
        }.padding(.horizontal, 3)
        Divider()
        HStack(spacing: 12) {
            Button {
                store.metric = 3
                store.selected = .resources
            } label: {
                Label("查看网络占用", systemImage: "chart.bar")
            }.buttonStyle(ActionStyle())
            Button {
                store.selected = .diagnosis
            } label: {
                Label("网络诊断", systemImage: Tool.diagnosis.symbol)
            }.buttonStyle(ActionStyle())
            Spacer()
            Button {
                store.showHelp.toggle()
            } label: {
                Label(
                    store.downloading ? "下载中" : "新建下载",
                    systemImage: store.showHelp ? "chevron.up" : "arrow.down.circle")
            }.buttonStyle(.borderless)
        }
        if store.showHelp {
            HStack {
                Field("粘贴 HTTPS 文件链接", $store.downloadURL, icon: "link").onSubmit { store.chooseDownload() }
                    .disabled(store.downloading)
                Button(store.downloading ? "取消下载" : "保存文件") {
                    if store.downloading { store.downloadJob?.cancel() } else { store.chooseDownload() }
                }.buttonStyle(ActionStyle(filled: true)).disabled(!store.downloading && store.downloadURL.isEmpty)
            }
            Hint(store.downloadNote, error: store.downloadFailed)
        }
    }
}
struct QuickPanel: View {
    @Bindable var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 8) {
                Mark().frame(width: 32, height: 32)
                Text("工具合集").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button {
                    store.show?(.settings)
                } label: {
                    Image(systemName: "gearshape").frame(width: 24, height: 24)
                }.buttonStyle(.plain).help("设置")
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power").frame(width: 24, height: 24)
                }.buttonStyle(.plain).help("退出 ToolBar")
            }
            HStack {
                Text("远控优先").titleStyle()
                Spacer()
                Tag(store.state, store.indicator)
            }
            Modes(LimitMode.allCases, $store.mode) { $0.rawValue }
            HStack(spacing: 12) {
                Stat("其他应用下行总上限", store.limitText, store.limited ? "MB/s" : "", font: 22)
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Hint("其他下行估算")
                    Text(speed(store.backgroundRate)).monospacedDigit().fontWeight(.medium)
                }
            }
            if store.needsInstall {
                Button("打开远控优先并授权") { store.show?(.remote) }.buttonStyle(.link)
            } else {
                Hint(store.explanation)
            }
            Divider()
            HStack {
                Label("防休眠", systemImage: Tool.awake.symbol)
                Spacer()
                Button(store.awake ? "结束" : store.minutes == 0 ? "开启" : "开启 \(store.minutes) 分钟") {
                    store.setAwake(!store.awake)
                }.buttonStyle(ActionStyle())
            }
            if !store.powerError.isEmpty { Hint(store.powerError, error: true) }
            HStack(spacing: 8) {
                ForEach([Tool.diagnosis, .proxy, .resources]) { tool in
                    Button {
                        store.show?(tool)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: tool.symbol).font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Color.ocean)
                            Text(tool.rawValue).font(.system(size: 12))
                        }.frame(maxWidth: .infinity, minHeight: 58).background(
                            Color.subtle, in: RoundedRectangle(cornerRadius: 11))
                    }.buttonStyle(.plain)
                }
            }
            Button {
                store.show?(.remote)
            } label: {
                Text("打开工具合集").frame(maxWidth: .infinity)
            }.buttonStyle(ActionStyle(filled: true))
        }.font(.system(size: 13)).tint(.ocean).padding(18).frame(width: 342).fixedSize(
            horizontal: false, vertical: true
        ).background(Color.paper)
    }
}
