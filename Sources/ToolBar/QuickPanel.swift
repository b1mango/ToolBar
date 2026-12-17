import SwiftUI
import ToolBarCore

struct QuickPanel: View {
    @Bindable var store: Store

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    store.show?(.remote)
                } label: {
                    HStack(spacing: 8) {
                        Mark().frame(width: 26, height: 26)
                        Text("远控优先").font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Tag(store.state, store.indicator)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.quiet)
                    }.frame(height: 34).padding(.horizontal, 6)
                }.buttonStyle(CommandStyle()).padding(.horizontal, -6).help("打开远控优先").accessibilityLabel(
                    "远控优先，" + store.state)
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("其他应用下行估算").font(.system(size: 12)).foregroundStyle(Color.quiet)
                        Text(store.otherDownload).font(.system(size: 20, weight: .medium)).monospacedDigit()
                    }.frame(width: 118, alignment: .leading)
                    Trend(data: Array(store.backgroundRates.suffix(22)), height: 28, compact: true)
                        .frame(maxWidth: .infinity).accessibilityHidden(true)
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(store.limitTitle).font(.system(size: 12)).foregroundStyle(Color.quiet)
                        Text(store.limitText).font(.system(size: 15, weight: .medium)).monospacedDigit()
                    }.frame(width: 82, alignment: .trailing)
                }.lineLimit(1).minimumScaleFactor(0.78)
                Modes(LimitMode.allCases, $store.mode, label: "限速模式") { $0.rawValue }
                if store.needsInstall {
                    Button("打开远控优先并授权") { store.show?(.remote) }.buttonStyle(.link)
                } else if store.previewingLimit {
                    Text("预览设置不会改变系统限速").font(.system(size: 12)).foregroundStyle(Color.quiet)
                } else {
                    Hint(store.explanation, error: store.initialized && !store.operational)
                }
            }.padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 14)
            Divider().padding(.horizontal, 18)
            HStack(spacing: 8) {
                Button {
                    store.show?(.awake)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: store.awake ? "cup.and.saucer.fill" : Tool.awake.symbol)
                            .font(.system(size: 15)).foregroundStyle(store.awake ? Color.ocean : .quiet)
                        Text("防休眠").fontWeight(.medium).foregroundStyle(Color.ink)
                        Spacer()
                        if let end = store.awakeUntil {
                            Text(end, style: .timer).monospacedDigit().multilineTextAlignment(.trailing)
                        } else {
                            Text(store.minutes == 0 ? "手动结束" : "\(store.minutes) 分钟")
                        }
                    }.padding(.horizontal, 6).frame(height: 32)
                }.foregroundStyle(Color.quiet).buttonStyle(CommandStyle()).help("设置防休眠时长")
                Toggle("防休眠", isOn: Binding(get: { store.awake }, set: { store.setAwake($0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }.padding(.leading, 12).padding(.trailing, 18).padding(.vertical, 6)
            if !store.powerError.isEmpty {
                Hint(store.powerError, error: true).padding(.horizontal, 18).padding(.bottom, 8)
            }
            Divider().padding(.horizontal, 18)
            HStack(spacing: 4) {
                ForEach([Tool.diagnosis, .proxy, .resources, .autopilot]) { tool in
                    Button {
                        store.show?(tool)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: tool.symbol).font(.system(size: 16)).frame(height: 18)
                            Text(tool.rawValue).font(.system(size: 11)).lineLimit(1)
                        }.frame(maxWidth: .infinity, minHeight: 52)
                    }.buttonStyle(CommandStyle())
                }
            }.padding(.horizontal, 10).padding(.vertical, 8)
            Divider()
            HStack(spacing: 4) {
                Button {
                    store.show?(store.selected)
                } label: {
                    HStack(spacing: 6) {
                        Text("打开 " + AppVariant.name).font(.system(size: 12, weight: .medium))
                        Image(systemName: "arrow.up.forward").font(.system(size: 10, weight: .semibold))
                    }.frame(height: 28).padding(.horizontal, 8)
                }.buttonStyle(CommandStyle())
                Spacer()
                action("gearshape", "设置") { store.show?(.settings) }
                action("power", "退出 " + AppVariant.name) { NSApp.terminate(nil) }
            }.padding(.horizontal, 10).padding(.vertical, 6).foregroundStyle(Color.quiet).background(Color.subtle)
        }.font(.system(size: 13)).foregroundStyle(Color.ink).tint(.ocean).frame(width: 328)
            .fixedSize(horizontal: false, vertical: true).background(Mist(tint: .paper))
    }

    private func action(_ symbol: String, _ label: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 30, height: 28)
        }.buttonStyle(CommandStyle()).help(label).accessibilityLabel(label)
    }
}
