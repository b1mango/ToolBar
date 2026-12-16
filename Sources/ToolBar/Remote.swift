import SwiftUI
import ToolBarCore

struct RemotePage: View {
    @Bindable var store: Store
    var body: some View {
        Modes(LimitMode.allCases, $store.mode) { $0.rawValue }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Stat(
                    "受管下载总上限", store.operational ? (store.cap > 0 ? decimal(store.cap) : "不限速") : "待检查",
                    store.operational && store.cap > 0 ? "MB/s" : "")
                Spacer()
                VStack(alignment: .trailing, spacing: 5) {
                    Text(store.uu.running ? "UU · " + store.policy.session.rawValue : "UU 未运行").fontWeight(.medium)
                    Hint("网卡下行  " + speed(store.uu.interfaceRate))
                }
            }
            HStack {
                Hint(store.explanation, error: store.initialized && !store.operational)
                Spacer()
                if store.initialized && !store.operational { Button("重试") { store.retry() } }
            }
            if !store.recentHealth.isEmpty {
                HStack {
                    ForEach(store.recentHealth) { p in
                        Tag(
                            p.title + "  " + ms(p.latency) + "  ·  " + decimal(p.loss, 0) + "% 未回复",
                            p.loss > 0 ? .orange : .ocean)
                    }
                }
            }
        }.padding(.vertical, 3)
        Divider()
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.mode == .fixed ? "固定上限" : "默认上限").titleStyle()
                Hint("多条下载连接共享，UU 画面流保持原线路")
            }
            Spacer()
            Picker("下载上限", selection: $store.limit) {
                ForEach([0.5, 1, 1.5, 2, 3, 4, 6, 8], id: \.self) { v in Text(decimal(v) + " MB/s").tag(v) }
            }.labelsHidden().frame(width: 128).controlSize(.large)
        }
        Divider()
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("受管下载").titleStyle()
                Text("·  \(store.stats.flows.count) 条连接").foregroundStyle(.secondary)
                Spacer()
                Text(speed(store.stats.speed)).monospacedDigit().fontWeight(.semibold)
            }
            GeometryReader { g in
                let maxRate = max(1, max(store.stats.speed, store.cap * 1e6))
                Capsule().fill(Color.hairline).overlay(alignment: .leading) {
                    Capsule().fill(Color.ocean).frame(width: g.size.width * min(1, store.stats.speed / maxRate))
                }
            }.frame(height: 7)
            if store.stats.flows.isEmpty { Hint("粘贴下载链接，或将下载器接入下方入口。未接入的应用和 QUIC 流量不受限。") }
            ForEach(store.stats.flows.prefix(6)) { row in
                HStack {
                    Circle().fill(Color.ocean).frame(width: 7, height: 7)
                    Text(row.host.isEmpty ? "连接中" : row.host).lineLimit(1)
                    Spacer()
                    Text(bytes(Double(row.bytes))).foregroundStyle(.secondary)
                    Text(speed(row.speed)).frame(width: 100, alignment: .trailing)
                }.monospacedDigit()
            }
            if store.uu.interfaceRate > max(1_200_000, store.stats.speed + 900_000) {
                Button("网卡流量高于受管下载，查看进程 ›") {
                    store.metric = 3
                    store.selected = .resources
                }.buttonStyle(.link)
            }
            HStack {
                Field("粘贴 HTTPS 文件链接", $store.downloadURL, icon: "link").onSubmit { store.chooseDownload() }
                    .disabled(store.downloading)
                Button(store.downloading ? "取消下载" : "新建下载") {
                    if store.downloading { store.downloadJob?.cancel() } else { store.chooseDownload() }
                }.buttonStyle(ActionStyle(filled: true)).disabled(
                    !store.downloading && (!store.operational || store.downloadURL.isEmpty))
            }
            if !store.downloadNote.isEmpty { Hint(store.downloadNote, error: store.downloadFailed) }
        }
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Image(systemName: "cable.connector").foregroundStyle(Color.ocean)
                Text("下载器入口").fontWeight(.medium)
                Spacer()
                Text(Store.url).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                Button {
                    store.copy(Store.url)
                } label: {
                    Image(systemName: "doc.on.doc")
                }.buttonStyle(.borderless).help("复制代理地址")
            }
            DisclosureGroup("接入说明与终端命令", isExpanded: $store.showHelp) {
                VStack(alignment: .leading, spacing: 9) {
                    Hint("只给下载器设置这个 HTTP 代理。ToolBar 转发至 Clash 7897，HTTPS 内容保持加密。原有连接需重新建立，退出前请移除下载器的专用入口。")
                    HStack {
                        Text("HTTPS_PROXY=\(Store.url) 你的下载命令").font(.system(size: 11, design: .monospaced))
                            .lineLimit(2)
                        Spacer()
                        Button("复制前缀") {
                            store.copy(
                                "env HTTP_PROXY=\(Store.url) HTTPS_PROXY=\(Store.url) http_proxy=\(Store.url) https_proxy=\(Store.url) "
                            )
                        }
                    }
                }.padding(.top, 7)
            }.font(.system(size: 12))
        }.softBox()
        HStack {
            Tag(store.operational ? "本机入口已就绪" : "本机入口待检查", store.operational ? .ocean : .orange)
            Spacer()
            Button("网络诊断  ›") { store.selected = .diagnosis }.buttonStyle(.link)
        }
    }
}
struct QuickPanel: View {
    @Bindable var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Mark().frame(width: 25, height: 25)
                Text("工具合集").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button {
                    store.show?(.settings)
                } label: {
                    Image(systemName: "gearshape")
                }.buttonStyle(.plain).help("设置")
            }
            Divider()
            HStack {
                Text("远控优先").titleStyle()
                Spacer()
                Tag(store.state, store.operational ? .ocean : .orange)
            }
            Modes(LimitMode.allCases, $store.mode) { $0.rawValue }
            HStack {
                Stat(
                    "受管下载上限", store.operational ? (store.cap == 0 ? "不限速" : decimal(store.cap)) : "待检查",
                    store.operational && store.cap > 0 ? "MB/s" : "", font: 24)
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(speed(store.stats.speed)).monospacedDigit()
                    Hint("\(store.stats.flows.count) 条连接")
                }
            }
            Hint(store.explanation)
            Divider()
            HStack {
                Label("防休眠", systemImage: Tool.awake.symbol)
                Spacer()
                Button(store.awake ? "结束" : store.minutes == 0 ? "开启" : "开启 \(store.minutes) 分钟") {
                    store.setAwake(!store.awake)
                }.buttonStyle(ActionStyle())
            }
            if !store.powerError.isEmpty { Hint(store.powerError, error: true) }
            HStack {
                ForEach([Tool.diagnosis, .proxy, .resources]) { tool in
                    Button {
                        store.show?(tool)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: tool.symbol).font(.system(size: 17))
                            Text(tool.rawValue).font(.system(size: 12))
                        }.frame(maxWidth: .infinity, minHeight: 58).background(
                            Color.subtle, in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain)
                }
            }
            HStack {
                Button {
                    store.show?(nil)
                } label: {
                    Text("打开工具合集").frame(maxWidth: .infinity)
                }.buttonStyle(ActionStyle(filled: true))
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power").frame(width: 22, height: 26)
                }.buttonStyle(.plain).help("退出 ToolBar")
            }
        }.font(.system(size: 13)).tint(.ocean).padding(18).frame(width: 350).fixedSize(
            horizontal: false, vertical: true
        ).background(Color.paper)
    }
}
