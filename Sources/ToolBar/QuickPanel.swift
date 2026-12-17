import SwiftUI
import ToolBarCore

struct QuickPanel: View {
    @Bindable var store: Store

    var body: some View {
        VStack(spacing: 0) {
            let host = store.frame.host
            let ready = store.samples.count > 1
            VStack(spacing: 8) {
                Button {
                    store.show?(.resources)
                } label: {
                    HStack(spacing: 8) {
                        Mark().frame(width: 24, height: 24)
                        Text("资源监控").font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text("查看进程").font(.system(size: 12)).foregroundStyle(Color.quiet)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.quiet)
                    }.padding(.horizontal, 6).frame(height: 32)
                }.buttonStyle(CommandStyle())
                HStack(spacing: 8) {
                    metric(0, "CPU", "cpu", ready ? decimal(host.cpu) + "%" : "—", store.samples.map(\.cpu))
                    metric(
                        1, "内存", "memorychip", host.mem > 0 ? decimal(host.mem / 1_073_741_824) + " GiB" : "—",
                        store.samples.map(\.mem))
                }
                VStack(spacing: 2) {
                    pair(3, "网络", "network", ready ? speed(host.rx) : "—", ready ? speed(host.tx) : "—")
                    pair(
                        2, "磁盘", "internaldrive", ready && host.diskAvailable ? speed(host.read) : "—",
                        ready && host.diskAvailable ? speed(host.write) : "—")
                }
            }.padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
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
                ForEach([Tool.remote, .diagnosis, .proxy, .autopilot]) { tool in
                    Button {
                        store.show?(tool)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: tool.symbol).font(.system(size: 16)).frame(height: 18)
                            Text(tool.rawValue).font(.system(size: 11)).lineLimit(1)
                        }.frame(maxWidth: .infinity, minHeight: 52)
                    }.buttonStyle(CommandStyle()).help(tool == .remote ? "远控优先 · " + store.state : tool.rawValue)
                }
            }.padding(.horizontal, 10).padding(.vertical, 6)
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
                action(Tool.menuBar.symbol, Tool.menuBar.rawValue) { store.show?(.menuBar) }
                action("gearshape", "设置") { store.show?(.settings) }
                action("power", "退出 " + AppVariant.name) { NSApp.terminate(nil) }
            }.padding(.horizontal, 10).padding(.vertical, 6).foregroundStyle(Color.quiet).background(Color.subtle)
        }.font(.system(size: 13)).foregroundStyle(Color.ink).tint(.ocean).frame(width: 328)
            .fixedSize(horizontal: false, vertical: true).background(Mist(tint: .paper))
    }

    private func select(_ index: Int) {
        store.metric = index
        store.show?(.resources)
    }

    private func metric(_ index: Int, _ title: String, _ symbol: String, _ value: String, _ values: [Double])
        -> some View
    {
        Button {
            select(index)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(
                    Color.quiet)
                Text(value).font(.system(size: 21, weight: .semibold)).monospacedDigit().lineLimit(1)
                    .minimumScaleFactor(0.8)
                Trend(data: values, height: 28, compact: true).accessibilityHidden(true)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 9).well(
                10)
        }.buttonStyle(CommandStyle()).help("查看" + title + "排行")
    }

    private func pair(_ index: Int, _ title: String, _ symbol: String, _ first: String, _ second: String)
        -> some View
    {
        Button {
            select(index)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).frame(width: 16).foregroundStyle(Color.quiet)
                Text(title).fontWeight(.medium)
                Spacer(minLength: 0)
                ForEach(0..<2, id: \.self) { n in
                    HStack(spacing: 4) {
                        if index == 3 {
                            Image(systemName: n == 0 ? "arrow.down" : "arrow.up")
                                .font(.system(size: 11, weight: .bold)).foregroundStyle(Color.ocean)
                                .accessibilityLabel(n == 0 ? "下行" : "上行")
                        } else {
                            Text(n == 0 ? "读" : "写").foregroundStyle(Color.quiet)
                        }
                        Text(n == 0 ? first : second).monospacedDigit()
                    }.frame(width: 104, alignment: .trailing)
                }
            }.font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 6).frame(
                height: 26)
        }.buttonStyle(CommandStyle()).help("查看" + title + "排行")
    }

    private func action(_ symbol: String, _ label: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 30, height: 28)
        }.buttonStyle(CommandStyle()).help(label).accessibilityLabel(label)
    }
}
