import AppKit
import SwiftUI
import ToolBarCore

private enum AppImages {
    static let cache = NSCache<NSString, NSImage>()
    static func image(_ row: RouteInfo) -> NSImage? {
        let path = row.processPath
        guard let range = path.range(of: ".app/"),
            path.hasPrefix("/Applications/") || path.hasPrefix("/System/Applications/")
                || path.hasPrefix(NSHomeDirectory() + "/Applications/")
        else { return nil }
        let root = String(path[..<range.lowerBound]) + ".app"
        guard !root.contains("/../") else { return nil }
        if let image = cache.object(forKey: root as NSString) { return image }
        let image = NSWorkspace.shared.icon(forFile: root)
        cache.countLimit = 100
        cache.setObject(image, forKey: root as NSString)
        return image
    }
}
struct ProxyPage: View {
    @Bindable var store: Store
    var body: some View {
        let routing = store.routing
        let q = Routing.lookupKey(store.routeQuery)
        let groups = routing.groups(for: q, filter: store.routeFilter, byHost: store.routeByHost)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Field("搜索应用、域名或出口", $store.routeQuery)
                Modes([false, true], $store.routeByHost, label: "连接分组") { $0 ? "域名" : "应用" }.frame(width: 136)
            }
            if !store.routeError.isEmpty {
                EmptyPanel("network.slash", "Clash 连接不可用", store.routeError)
            } else if store.routeTime == nil {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 100)
            } else {
                HStack(spacing: 16) {
                    ForEach(RouteFilter.allCases, id: \.self) { filter in
                        Button {
                            store.routeFilter = filter
                        } label: {
                            Text(filter.rawValue).font(
                                .system(size: 13, weight: store.routeFilter == filter ? .semibold : .regular)
                            ).foregroundStyle(store.routeFilter == filter ? Color.ocean : Color.secondary).padding(
                                .vertical, 5
                            ).overlay(alignment: .bottom) {
                                if store.routeFilter == filter { Capsule().fill(Color.ocean).frame(height: 2) }
                            }
                        }.buttonStyle(.plain).accessibilityAddTraits(
                            store.routeFilter == filter ? .isSelected : [])
                    }
                    Spacer()
                    if let date = store.routeTime {
                        Text(date.formatted(date: .omitted, time: .standard)).monospacedDigit().foregroundStyle(
                            .secondary
                        ).font(.system(size: 12))
                    }
                    Button {
                        store.routeDetails.toggle()
                    } label: {
                        Image(systemName: "info.circle").font(.system(size: 14)).foregroundStyle(.secondary)
                    }.buttonStyle(.plain).help("查看内核连接信息").accessibilityLabel("内核信息")
                }
                if store.routeDetails {
                    HStack {
                        Text("Clash Verge").fontWeight(.medium)
                        Spacer()
                        Text(
                            [
                                routing.mode.uppercased(), routing.port > 0 ? "端口 \(routing.port)" : "",
                                "TUN " + (routing.tun.map { $0 ? "开启" : "关闭" } ?? "未知"),
                            ].filter { !$0.isEmpty }.joined(separator: "   ·   ")
                        ).foregroundStyle(.secondary)
                    }.softBox()
                }
                if groups.isEmpty {
                    if !q.isEmpty, store.routeFilter == .all, let rule = routing.prediction(q) {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("未观测到活动连接", systemImage: "waveform.path").titleStyle()
                            HStack {
                                Text("规则预计").foregroundStyle(.secondary)
                                Text(rule.policy == "DIRECT" ? "直连" : rule.policy).fontWeight(.semibold)
                                Spacer()
                            }
                            Hint("\(rule.type) · \(rule.value)")
                            Hint("仅供参考，实际出口需要在访问时确认")
                        }.softBox()
                    } else {
                        EmptyPanel(
                            "magnifyingglass",
                            store.routeFilter == .all ? "暂未观测到连接" : "没有匹配的\(store.routeFilter.rawValue)连接",
                            "仅显示 Clash 当前可见的连接")
                    }
                } else {
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            Text((store.routeByHost ? "域名" : "应用") + "  \(groups.count)").frame(
                                maxWidth: .infinity, alignment: .leading)
                            Text("实际出口").frame(maxWidth: .infinity, alignment: .leading)
                            Text("连接数").frame(width: 46, alignment: .trailing)
                            Color.clear.frame(width: 12, height: 1)
                        }.font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).padding(
                            .horizontal, 12
                        ).frame(height: 32)
                        Divider()
                        LazyVStack(spacing: 0) {
                            ForEach(groups) { group in
                                row(group)
                                if group.id != groups.last?.id { Divider().padding(.leading, 46) }
                            }
                        }
                    }.padding(.horizontal, 4).padding(.vertical, 4).frost()
                }
            }
        }
    }
    func row(_ group: RouteGroup) -> some View {
        let open = store.expandedRoute == group.id
        let exits = group.exits
        let label = exits.count > 1 ? "\(exits.count) 条线路" : exits.first ?? "未知"
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                store.expandedRoute = open ? nil : group.id
            } label: {
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        if !group.byHost, let first = group.items.first, let icon = AppImages.image(first) {
                            Image(nsImage: icon).resizable().frame(width: 26, height: 26)
                        } else {
                            Image(
                                systemName: group.byHost
                                    ? "globe" : (group.title == "未识别应用" ? "questionmark.app" : "terminal")
                            ).font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 26, height: 26)
                        }
                        Text(group.byHost ? group.title : (group.items.first?.label ?? group.title)).fontWeight(
                            .medium
                        ).truncationMode(.middle).help(group.title)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        Image(systemName: group.direct ? "arrow.up.right" : "arrow.triangle.branch")
                            .font(.system(size: 12, weight: .medium))
                        Text(label).font(.system(size: 13)).foregroundStyle(Color.ink).truncationMode(.middle)
                    }.foregroundStyle(group.direct ? Color.quiet : Color.ocean)
                        .frame(maxWidth: .infinity, alignment: .leading).help(exits.joined(separator: "\n"))
                    Text(String(group.items.count)).frame(width: 46, alignment: .trailing).foregroundStyle(
                        Color.quiet)
                    Image(systemName: open ? "chevron.down" : "chevron.right").font(
                        .system(size: 10, weight: .medium)
                    ).foregroundStyle(.secondary).frame(width: 12)
                }.lineLimit(1).monospacedDigit().padding(.horizontal, 12).frame(height: 44).contentShape(
                    Rectangle()
                ).background(
                    open ? Color.ocean.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(CommandStyle()).accessibilityHint(open ? "收起明细" : "展开线路明细")
            if open {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        if group.byHost || group.title != group.items.first?.label {
                            Text(group.title).fontWeight(.medium).textSelection(.enabled).fixedSize(
                                horizontal: false, vertical: true)
                        } else {
                            Text("访问 \(group.targets.count) 个目标").foregroundStyle(Color.quiet)
                        }
                        Spacer(minLength: 8)
                        Text("已下载  " + bytes(Double(group.bytes))).monospacedDigit().foregroundStyle(Color.quiet)
                            .fixedSize()
                    }
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(group.lines) { line in
                            if let item = line.rows.first {
                                Divider()
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(group.byHost ? item.label : item.host).fontWeight(.medium)
                                            .textSelection(.enabled)
                                        Spacer(minLength: 8)
                                        Text(
                                            line.protocols + "   ·   " + String(line.rows.count) + " 条   ·   "
                                                + bytes(Double(line.bytes))
                                        )
                                        .foregroundStyle(Color.quiet).font(.system(size: 12)).monospacedDigit()
                                        .fixedSize()
                                    }
                                    Text(item.route).foregroundStyle(Color.ocean).textSelection(.enabled)
                                    Hint(
                                        [item.process == item.app ? "" : item.process, item.rule].filter {
                                            !$0.isEmpty
                                        }.joined(separator: "   ·   "))
                                }.fixedSize(horizontal: false, vertical: true).padding(.vertical, 11).contextMenu {
                                    Button("复制域名") { store.copy(item.host) }
                                    Button("复制线路") { store.copy(item.route) }
                                }
                            }
                        }
                    }
                }.padding(.top, 12).padding(.leading, 45).padding(.trailing, 16)
            }
        }
    }
}
