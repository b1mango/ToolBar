import SwiftUI
import ToolBarCore

extension Store {
    var limitTitle: String { previewingLimit ? "预计总上限" : "当前总上限" }
    var limitText: String {
        if previewingLimit { return !sharedPath && cap > 0 ? decimal(cap) + " MB/s" : "不限速" }
        if !initialized || !service.ready { return "—" }
        return limited ? decimal(liveLimit) + " MB/s" : "不限速"
    }
    var indicator: Color {
        previewingLimit || !initialized || mode == .off ? .secondary : operational ? .ocean : .warningInk
    }
    var otherDownload: String { backgroundRates.isEmpty ? "—" : speed(backgroundRate) }
    var viewerStatus: String { uu.running ? policy.session.rawValue : "未运行" }
}

struct RemotePage: View {
    @Bindable var store: Store
    @FocusState private var downloadFocused: Bool
    var body: some View {
        let compact = store.showHelp || !store.recentHealth.isEmpty
        Instrument(inset: compact ? 16 : 20) {
            VStack(alignment: .leading, spacing: compact ? 12 : 16) {
                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("其他应用下行估算").foregroundStyle(Color.quiet)
                        Text(store.otherDownload).font(.system(size: 32, weight: .medium)).monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 8) {
                        Text(store.limitTitle).foregroundStyle(Color.quiet)
                        Text(store.limitText).font(.system(size: 17, weight: .medium)).monospacedDigit()
                    }.padding(.bottom, 3)
                }.lineLimit(1).minimumScaleFactor(0.8)
                VStack(spacing: 8) {
                    Trend(data: store.backgroundRates, height: compact ? 62 : 96, inspectable: true)
                    HStack {
                        Text(store.backgroundRates.count < 2 ? "采样中…" : "最近 \(store.backgroundRates.count) 次采样")
                        Spacer()
                        if let peak = store.backgroundRates.max() { Text("峰值  " + speed(peak)) }
                    }.font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.quiet)
                }
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: "display").font(.system(size: 15)).foregroundStyle(Color.quiet)
                    Text("UU 远程").fontWeight(.medium)
                    Text(store.viewerStatus).foregroundStyle(Color.quiet)
                    Spacer(minLength: 4)
                    if store.limited && store.service.exemptions > 0 {
                        Label("已豁免", systemImage: "checkmark.shield").foregroundStyle(Color.ocean)
                            .help("已排除 \(store.service.exemptions) 个 UU 本地端口")
                    }
                    if store.uu.running && (store.policy.active || store.uu.rate > 0) {
                        Text(store.uu.readable ? speed(store.uu.rate) : "—").monospacedDigit()
                            .help("检测到的 UU 活跃流量")
                    }
                }.lineLimit(1)
            }
        }
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("限速模式").titleStyle()
                    Hint(
                        store.previewingLimit ? "预览设置不会改变系统限速" : store.explanation,
                        error: !store.previewingLimit && store.initialized && !store.operational)
                }
                Spacer(minLength: 4)
                Modes(LimitMode.allCases, $store.mode, label: "限速模式") { $0.rawValue }.frame(width: 192)
            }
            if store.needsInstall {
                Button("授权限速") { store.authorize() }.buttonStyle(ActionStyle(filled: true)).disabled(
                    store.installing)
            }
            Divider()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.mode == .fixed ? "固定上限" : "远控时的上限").titleStyle()
                    Hint(store.mode == .smart ? "下载繁忙且网络拥塞时自动调低" : store.mode == .off ? "已保留预设值" : "其他应用共享同一上限")
                }
                Spacer()
                Menu {
                    Picker("下载上限", selection: $store.limit) {
                        ForEach(Store.limits, id: \.self) { v in Text(decimal(v) + " MB/s").tag(v) }
                    }.pickerStyle(.inline).labelsHidden()
                } label: {
                    HStack(spacing: 8) {
                        Text(decimal(store.limit) + " MB/s").monospacedDigit().fontWeight(.medium)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .medium))
                    }.foregroundStyle(Color.ink).padding(.horizontal, 12).frame(height: 30).well()
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("下载上限").accessibilityValue(decimal(store.limit) + " MB/s")
                    .disabled(store.mode == .off).opacity(store.mode == .off ? 0.55 : 1)
            }
            if !store.recentHealth.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { health }
                    VStack(alignment: .leading, spacing: 8) { health }
                }
            }
        }.padding(.horizontal, 20).padding(.vertical, 16).frost()
        HStack(spacing: 8) {
            Image(systemName: "shield").foregroundStyle(Color.quiet)
            Hint("UU 单独放行，前台网页、视频和后台下载共享上限")
        }.padding(.horizontal, 2)
        HStack(spacing: 8) {
            Button {
                store.metric = 3
                store.selected = .resources
            } label: {
                Label("网络占用", systemImage: "chart.bar")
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
                    systemImage: store.showHelp ? "chevron.up" : "arrow.down.circle"
                )
                .padding(.horizontal, 8).frame(height: 32)
            }.buttonStyle(CommandStyle()).foregroundStyle(Color.ocean)
        }
        if store.showHelp {
            HStack {
                Field("粘贴 HTTPS 文件链接", $store.downloadURL, icon: "link").onSubmit { store.chooseDownload() }
                    .disabled(store.downloading).focused($downloadFocused).onAppear {
                        downloadFocused = !store.downloading
                    }
                Button(store.downloading ? "取消下载" : "保存文件") {
                    if store.downloading { store.downloadJob?.cancel() } else { store.chooseDownload() }
                }.buttonStyle(ActionStyle(filled: true)).disabled(!store.downloading && store.downloadURL.isEmpty)
            }
            Hint(store.downloadNote, error: store.downloadFailed)
            Color.clear.frame(height: 1).padding(.bottom, 12).id("downloadEnd").accessibilityHidden(true)
        }
    }
    @ViewBuilder var health: some View {
        ForEach(store.recentHealth) { p in
            Tag(
                p.title + "  " + ms(p.latency) + "  ·  " + decimal(p.loss, 0) + "% 未回复",
                p.loss > 0 ? .orange : .ocean)
        }
    }
}
