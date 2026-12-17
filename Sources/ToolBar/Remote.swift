import SwiftUI
import ToolBarCore

extension Store {
    var limitTitle: String { previewingLimit ? "预计总上限" : "当前总上限" }
    var limitText: String {
        if previewingLimit { return !sharedPath && cap > 0 ? decimal(cap) + " MB/s" : "不限速" }
        if !initialized || !service.ready { return "—" }
        return limited ? decimal(liveLimit) : "不限速"
    }
    var indicator: Color {
        previewingLimit || !initialized || mode == .off ? .secondary : operational ? .ocean : .orange
    }
}

// The stops are the supported presets, so each major tick is one actual selectable limit.
private struct LimitDial: View {
    let limit: Double
    let enabled: Bool
    var body: some View {
        let selected = Store.limits.firstIndex(of: limit) ?? 0
        ZStack {
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: 90)
                let segments = (Store.limits.count - 1) * 8
                func point(_ index: Int, _ r: CGFloat) -> CGPoint {
                    let angle = (Double(index) / Double(segments) * 252 - 216) * .pi / 180
                    return CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
                }
                let face = Path(ellipseIn: .init(x: center.x - 54, y: center.y - 54, width: 108, height: 108))
                ctx.fill(
                    face,
                    with: .linearGradient(
                        Gradient(colors: [.white.opacity(0.065), .black.opacity(0.08)]), startPoint: .zero,
                        endPoint: center))
                ctx.stroke(face, with: .color(.white.opacity(0.08)), lineWidth: 0.7)
                for i in 0...segments {
                    let major = i % 8 == 0
                    let lit = enabled && i <= selected * 8
                    var marker = Path()
                    marker.move(to: point(i, major ? 57 : 61))
                    marker.addLine(to: point(i, 67))
                    ctx.stroke(
                        marker, with: .color(lit ? .ice : .white.opacity(major ? 0.65 : 0.25)),
                        style: StrokeStyle(lineWidth: major ? 2.4 : 1.3, lineCap: .round))
                    if major {
                        let n = Store.limits[i / 8]
                        let label = decimal(n, n.rounded() == n ? 0 : 1)
                        ctx.draw(
                            Text(label).font(.system(size: 11, weight: .medium)).foregroundColor(
                                lit ? .ice : .white.opacity(0.74)), at: point(i, 80))
                    }
                }
                if enabled {
                    let pointer = point(selected * 8, 51)
                    ctx.fill(
                        Path(ellipseIn: .init(x: pointer.x - 3, y: pointer.y - 3, width: 6, height: 6)),
                        with: .color(.ice))
                }
            }.accessibilityHidden(true)
            VStack(spacing: 0) {
                Text(decimal(limit)).font(.system(size: 37, weight: .medium)).monospacedDigit().tracking(-1.1)
                Text("MB/s").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.76))
            }.offset(y: 10)
            Text("预设上限").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8)).offset(
                y: 69)
        }.frame(width: 184, height: 162).accessibilityElement(children: .ignore)
            .accessibilityLabel("预设上限").accessibilityValue(decimal(limit) + " MB/s")
    }
}
struct RemotePage: View {
    @Bindable var store: Store
    @FocusState private var downloadFocused: Bool
    var body: some View {
        let compact = !store.recentHealth.isEmpty
        Instrument(inset: compact ? 14 : 20) {
            VStack(spacing: compact ? 11 : 15) {
                HStack(spacing: 24) {
                    LimitDial(limit: store.limit, enabled: store.mode != .off)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("其他应用下行").font(.system(size: 13, weight: .medium))
                            Spacer()
                            Text("估算值").foregroundStyle(.white.opacity(0.68)).font(.system(size: 12))
                        }
                        Text(store.backgroundRates.isEmpty ? "—" : speed(store.backgroundRate))
                            .font(.system(size: 27, weight: .medium)).monospacedDigit().foregroundStyle(Color.ice)
                        Trend(data: store.backgroundRates, height: 52)
                        HStack {
                            Text(store.limitTitle).foregroundStyle(.white.opacity(0.74))
                            Spacer()
                            Text(store.limitText + (store.limited ? " MB/s" : "")).monospacedDigit().fontWeight(
                                .medium)
                        }
                    }
                }
                Rectangle().fill(.white.opacity(0.14)).frame(height: 1)
                HStack(spacing: 10) {
                    Image(systemName: "display").font(.system(size: 15, weight: .medium))
                    Text("UU 远程").fontWeight(.medium)
                    Text(store.uu.running ? store.policy.session.rawValue : "未运行").foregroundStyle(
                        .white.opacity(0.7))
                    Spacer(minLength: 4)
                    if store.limited && store.service.exemptions > 0 {
                        Label("已豁免", systemImage: "checkmark.shield").foregroundStyle(Color.ice)
                            .help("已排除 \(store.service.exemptions) 个 UU 本地端口")
                    }
                    if store.uu.running {
                        Text(store.uu.readable ? speed(store.uu.rate) : "—").monospacedDigit()
                            .help("检测到的 UU 活跃流量")
                    }
                }.lineLimit(1)
            }
        }
        VStack(alignment: .leading, spacing: compact ? 10 : 15) {
            HStack {
                Text("限速模式").titleStyle()
                Spacer()
                Modes(LimitMode.allCases, $store.mode) { $0.rawValue }.frame(width: 224)
            }
            HStack(spacing: 10) {
                Hint(store.explanation, error: !store.previewingLimit && store.initialized && !store.operational)
                Spacer(minLength: 0)
                if store.needsInstall {
                    Button("授权限速") { store.authorize() }.buttonStyle(ActionStyle(filled: true)).disabled(
                        store.installing)
                }
            }
            Divider()
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.mode == .fixed ? "固定上限" : "远控时的上限").titleStyle()
                    Hint(store.mode == .smart ? "发生拥塞且下载繁忙时自动调低" : store.mode == .off ? "已保留预设值" : "其他应用共享同一上限")
                }
                Spacer()
                Menu {
                    Picker("下载上限", selection: $store.limit) {
                        ForEach(Store.limits, id: \.self) { v in Text(decimal(v) + " MB/s").tag(v) }
                    }.pickerStyle(.inline).labelsHidden()
                } label: {
                    Label(decimal(store.limit) + " MB/s", systemImage: "chevron.up.chevron.down")
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .padding(.horizontal, 12).frame(minHeight: 33).raisedSurface(9)
                    .accessibilityLabel("下载上限").accessibilityValue(decimal(store.limit) + " MB/s")
                    .disabled(store.mode == .off)
            }
            if !store.recentHealth.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { health }
                    VStack(alignment: .leading, spacing: 8) { health }
                }
            }
        }.padding(.horizontal, 20).padding(.vertical, compact ? 13 : 17).frost()
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "shield.lefthalf.filled").foregroundStyle(Color.quiet)
            Hint("自动排除 UU。其他应用共享限额，包括前台网页、视频和后台下载。")
        }.padding(.horizontal, 4)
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
            }.buttonStyle(.plain).foregroundStyle(Color.ocean)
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
struct QuickPanel: View {
    @Bindable var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 8) {
                Mark().frame(width: 32, height: 32)
                Text(AppVariant.name).font(.system(size: 17, weight: .semibold))
                Spacer()
                Button {
                    store.show?(.settings)
                } label: {
                    Image(systemName: "gearshape").frame(width: 24, height: 24)
                }.buttonStyle(.plain).help("设置").accessibilityLabel("设置")
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power").frame(width: 24, height: 24)
                }.buttonStyle(.plain).help("退出 " + AppVariant.name).accessibilityLabel("退出 " + AppVariant.name)
            }
            Instrument(inset: 16, radius: 17) {
                VStack(spacing: 14) {
                    HStack {
                        Text("远控优先").titleStyle()
                        Spacer()
                        Tag(store.state, store.indicator)
                    }
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.limitTitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                            Text(store.limitText + (store.limited ? " MB/s" : "")).font(
                                .system(size: 21, weight: .medium)
                            ).foregroundStyle(Color.ice)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 7) {
                            Text("其他下行估算").font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                            Text(speed(store.backgroundRate)).monospacedDigit().fontWeight(.medium)
                        }
                    }
                }
            }
            Modes(LimitMode.allCases, $store.mode) { $0.rawValue }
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
            HStack(spacing: 4) {
                ForEach([Tool.diagnosis, .proxy, .resources, .autopilot]) { tool in
                    Button {
                        store.show?(tool)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tool.symbol).font(.system(size: 13, weight: .medium))
                            Text(tool.rawValue).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.87)
                        }.frame(maxWidth: .infinity, minHeight: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 6).padding(.vertical, 5).frost(12)
            Button {
                store.show?(.remote)
            } label: {
                Text("打开工具合集").frame(maxWidth: .infinity)
            }.buttonStyle(ActionStyle(filled: true))
        }.font(.system(size: 13)).foregroundStyle(Color.ink).tint(.ocean).padding(18).frame(width: 342)
            .fixedSize(horizontal: false, vertical: true).background(WorkspaceBackdrop(compact: true))
    }
}
