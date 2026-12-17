import SwiftUI
import ToolBarCore

func decimal(_ n: Double, _ digits: Int = 1) -> String { String(format: "%.*f", digits, n) }
func bytes(_ n: Double) -> String {
    if n >= 1e9 { return decimal(n / 1e9, 2) + " GB" }
    if n >= 1e6 { return decimal(n / 1e6, 2) + " MB" }
    if n >= 1000 { return decimal(n / 1000) + " KB" }
    return String(Int(n)) + " B"
}
func speed(_ n: Double) -> String { bytes(n) + "/s" }
func timeLabel(_ time: Date) -> String {
    time.formatted(.dateTime.month().day().hour().minute().second().locale(Locale(identifier: "zh_CN")))
}
func ms(_ n: Double?) -> String { n.map { decimal($0) + " ms" } ?? "—" }
struct Mark: View {
    private static let icon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap {
        NSImage(contentsOf: $0)
    }
    var body: some View {
        if let icon = Self.icon {
            Image(nsImage: icon).resizable().interpolation(.high).aspectRatio(1, contentMode: .fit)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "briefcase.fill").resizable().scaledToFit().foregroundStyle(Color.ocean)
                .accessibilityHidden(true)
        }
    }
}
struct Tag: View {
    let text: String
    var color: Color = .ocean
    init(_ text: String, _ color: Color = .ocean) {
        self.text = text
        self.color = color
    }
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6).background(
                Circle().fill(color.opacity(0.15)).padding(-3)
            ).padding(.trailing, 3)
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.quiet)
        }
    }
}
struct Stat: View {
    let title: String, value: String, unit: String
    var highlight: Bool
    var font: CGFloat
    init(_ title: String, _ value: String, _ unit: String = "", highlight: Bool = true, font: CGFloat = 32) {
        self.title = title
        self.value = value
        self.unit = unit
        self.highlight = highlight
        self.font = font
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.quiet)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value).font(.system(size: font, weight: .medium)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.72)
                if !unit.isEmpty { Text(unit).font(.system(size: 13, weight: .medium)) }
            }.foregroundStyle(highlight ? Color.ocean : Color.primary)
        }.accessibilityElement(children: .combine)
    }
}
struct Hint: View {
    let text: String
    let error: Bool
    init(_ text: String, error: Bool = false) {
        self.text = text
        self.error = error
    }
    var body: some View {
        if !text.isEmpty {
            Text(text).font(.system(size: 12)).lineSpacing(3).foregroundStyle(
                error ? Color.warningInk : Color.quiet
            ).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }
}
struct KeyValue: View {
    let key: String, value: String
    init(_ key: String, _ value: String) {
        self.key = key
        self.value = value
    }
    var body: some View {
        HStack(spacing: 16) {
            Text(key).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(value).monospacedDigit().textSelection(.enabled).multilineTextAlignment(.trailing)
        }.frame(minHeight: 28)
    }
}
struct ActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var filled: Bool = false
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let accent = scheme == .dark ? Color.ice : Color(rgb: 0x143A40)
        return configuration.label.font(.system(size: 13, weight: .medium))
            .foregroundStyle(filled ? (scheme == .dark ? Color(rgb: 0x0B2427) : Color.white) : Color.ink)
            .padding(.horizontal, 14).frame(minHeight: 34)
            .background(
                shape.fill(filled ? accent : Color.raised.opacity(0.8))
                    .overlay(
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.4), .black.opacity(0.08)], startPoint: .top,
                                endPoint: .bottom), lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
            )
            .opacity(!enabled ? 0.45 : (configuration.isPressed ? 0.66 : 1))
    }
}
struct Modes<T: Hashable>: View {
    let labels: [T]
    @Binding var value: T
    let text: (T) -> String
    @Environment(\.accessibilityReduceMotion) var reduced
    init(_ labels: [T], _ value: Binding<T>, text: @escaping (T) -> String) {
        self.labels = labels
        self._value = value
        self.text = text
    }
    var body: some View {
        HStack(spacing: 3) {
            ForEach(labels, id: \.self) { item in
                Button {
                    value = item
                } label: {
                    let active = value == item
                    Text(text(item)).font(.system(size: 13, weight: active ? .semibold : .regular))
                        .lineLimit(1).foregroundStyle(active ? Color.ink : Color.quiet)
                        .frame(maxWidth: .infinity, minHeight: 29)
                        .background { if active { Color.clear.raisedSurface(8) } }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(value == item ? .isSelected : [])
            }
        }.padding(3).well(11).animation(reduced ? nil : .easeOut(duration: 0.14), value: value)
    }
}
struct Field: View {
    @FocusState private var focused: Bool
    let icon: String, label: String
    @Binding var text: String
    init(_ label: String, _ text: Binding<String>, icon: String = "magnifyingglass") {
        self.icon = icon
        self.label = label
        self._text = text
    }
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon).foregroundStyle(.secondary)
            TextField(label, text: $text).focused($focused).textFieldStyle(.plain).accessibilityLabel(label)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }.buttonStyle(.plain).accessibilityLabel("清空")
            }
        }.padding(.horizontal, 11).frame(height: 36).well(focused: focused)
    }
}
struct EmptyPanel: View {
    let icon: String, title: String, note: String
    init(_ icon: String, _ title: String, _ note: String) {
        self.icon = icon
        self.title = title
        self.note = note
    }
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 29, weight: .light)).foregroundStyle(Color.ocean)
            Text(title).font(.system(size: 15, weight: .medium))
            Hint(note).multilineTextAlignment(.center).frame(maxWidth: 380)
        }.padding(26).frame(maxWidth: .infinity, minHeight: 150)
    }
}
struct Trend: View {
    var data: [Double]
    var height: CGFloat = 78
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { ctx, size in
            let tint: Color = scheme == .dark ? .ice : Color(rgb: 0x00675F)
            let maxY = max(0.001, data.max() ?? 0) * 1.12
            for j in 0...2 {
                let y = 3 + (size.height - 6) * CGFloat(j) / 2
                var g = Path()
                g.move(to: CGPoint(x: 0, y: y))
                g.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(
                    g, with: .color(scheme == .dark ? .white.opacity(0.17) : .black.opacity(0.10)),
                    style: StrokeStyle(lineWidth: 0.7, dash: [3, 4]))
            }
            guard !data.isEmpty else { return }
            let plotWidth = size.width - 6
            let step = plotWidth / CGFloat(max(data.count - 1, 1))
            var path = Path()
            var end = CGPoint.zero
            for (i, n) in data.enumerated() {
                let pt = CGPoint(
                    x: 3 + CGFloat(i) * step, y: size.height - 3 - (size.height - 6) * CGFloat(n / maxY))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                end = pt
            }
            var fill = path
            fill.addLine(to: CGPoint(x: end.x, y: size.height))
            fill.addLine(to: CGPoint(x: 3, y: size.height))
            fill.closeSubpath()
            ctx.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [tint.opacity(0.24), tint.opacity(0.01)]), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(
                path, with: .color(tint), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            ctx.fill(
                Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)), with: .color(tint))
        }.frame(height: height).padding(.horizontal, 3).accessibilityLabel("趋势图，共 \(data.count) 次采样")
    }
}
extension View {
    func softBox() -> some View {
        self.padding(17).frame(maxWidth: .infinity, alignment: .leading).frost(15)
    }
    func titleStyle() -> some View { self.font(.system(size: 14, weight: .semibold)) }
}
struct Root: View {
    @Bindable var store: Store
    @FocusState var finding: Bool
    @Environment(\.accessibilityReduceMotion) var reduced
    var options: [Tool] {
        Tool.allCases.filter {
            store.search.isEmpty
                || ($0.rawValue + " " + $0.keywords).localizedCaseInsensitiveContains(store.search)
        }
    }
    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Text(store.selected.rawValue).font(.system(size: 24, weight: .semibold))
                    Spacer()
                    accessory
                }.frame(height: 40).padding(.top, 34).padding(.bottom, 7).padding(.horizontal, 26)
                    .frame(maxWidth: 966)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) { page }
                            .frame(maxWidth: 914, alignment: .leading)
                            .padding(.horizontal, 26).padding(.top, 13).padding(.bottom, 20)
                            .frame(maxWidth: .infinity)
                    }.id(store.selected).onChange(of: store.showHelp) { _, open in
                        guard open && store.selected == .remote else { return }
                        withAnimation(reduced ? nil : .easeOut(duration: 0.18)) {
                            proxy.scrollTo("downloadEnd", anchor: .bottom)
                        }
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.background(WorkspaceBackdrop()).ignoresSafeArea()
            .font(.system(size: 13)).foregroundStyle(Color.ink).tint(.ocean).frame(minWidth: 780, minHeight: 625)
            .background { Button("") { finding = true }.keyboardShortcut("k").hidden() }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("FocusToolSearch"))) { _ in
                finding = true
            }
            .overlay(alignment: .bottom) {
                if !store.toast.isEmpty {
                    Text(store.toast).font(.system(size: 13, weight: .medium)).padding(.horizontal, 18)
                        .padding(.vertical, 10).frost(16, floating: true).padding(.bottom, 18)
                }
            }
    }
    var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Mark().frame(width: 38, height: 38)
                Text("ToolBar").font(.system(size: 21, weight: .semibold)).tracking(-0.6)
                if AppVariant.testing { Text("β").font(.headline).foregroundStyle(Color.ocean) }
            }.padding(.leading, 5).padding(.bottom, 20).accessibilityLabel("工具合集 " + AppVariant.name)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium))
                TextField("查找工具", text: $store.search).textFieldStyle(.plain).focused($finding).onSubmit {
                    if let first = options.first { open(first) }
                }.onExitCommand {
                    store.search = ""
                    finding = false
                }
                if store.search.isEmpty {
                    Text("⌘K").font(.system(size: 11))
                } else {
                    Button {
                        store.search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain).accessibilityLabel("清空")
                }
            }.foregroundStyle(Color.quiet).padding(.horizontal, 10).frame(height: 33).well(focused: finding)
            group("网络", Array(Tool.allCases.prefix(5)))
            group("系统", [.awake, .resources, .autopilot])
            if options.isEmpty { Text("未找到工具").foregroundStyle(.secondary).padding(12) }
            Spacer(minLength: 12)
            Divider().padding(.horizontal, 8).padding(.bottom, 8)
            if options.contains(.settings) { nav(.settings) }
        }.padding(.horizontal, 12).padding(.top, 29).padding(.bottom, 12).frame(width: 190)
            .frame(maxHeight: .infinity).frost(23, floating: true).padding(.vertical, 13).padding(.leading, 13)
            .animation(reduced ? nil : .easeOut(duration: 0.13), value: store.selected)
    }
    func open(_ t: Tool) {
        store.search = ""
        finding = false
        store.selected = t
    }
    @ViewBuilder func group(_ title: String, _ tools: [Tool]) -> some View {
        let show = tools.filter { options.contains($0) }
        if !show.isEmpty {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.quiet).padding(.leading, 10)
                .padding(.bottom, 6).padding(.top, 22)
            ForEach(show) { nav($0) }
        }
    }
    func nav(_ t: Tool) -> some View {
        let on = store.selected == t
        return Button {
            open(t)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: t.symbol).font(.system(size: 16, weight: on ? .medium : .regular))
                    .foregroundStyle(on ? Color.ocean : Color.quiet).frame(width: 21)
                Text(t.rawValue).font(.system(size: 14, weight: on ? .semibold : .regular))
                Spacer()
                if (t == .remote && store.limited) || (t == .awake && store.awake) {
                    Circle().fill(Color.ocean).frame(width: 6, height: 6)
                }
            }.padding(.horizontal, 13).frame(height: 40).contentShape(Rectangle())
        }.buttonStyle(NavigationStyle(active: on)).padding(.vertical, 1)
            .accessibilityAddTraits(on ? .isSelected : [])
    }
    @ViewBuilder var accessory: some View {
        switch store.selected {
        case .remote: Tag(store.state, store.indicator)
        case .diagnosis:
            Button(store.diagBusy ? "停止诊断" : "开始诊断") {
                if store.diagBusy { store.diagJob?.cancel() } else { store.diagnose() }
            }.buttonStyle(ActionStyle(filled: true))
        case .proxy:
            Toggle("自动刷新", isOn: $store.autoRefresh).toggleStyle(.switch).controlSize(.small)
            Button {
                Task { await store.loadRoutes() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }.buttonStyle(ActionStyle()).help("刷新连接").accessibilityLabel("刷新连接").disabled(store.routeBusy)
        case .ports:
            Button {
                store.loadPorts()
            } label: {
                Label(store.portBusy ? "读取中" : "刷新", systemImage: "arrow.clockwise")
            }.buttonStyle(ActionStyle()).disabled(store.portBusy)
        case .awake: Tag(store.awake ? "保持唤醒" : "已关闭", store.awake ? .ocean : .secondary)
        case .speed: if store.speedBusy { Tag(store.speedStatus) }
        case .resources: Tag("实时采样")
        case .autopilot: AutopilotActions(store: store)
        case .settings:
            Text("ToolBar   " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "开发版"))
                .foregroundStyle(.secondary)
        }
    }
    @ViewBuilder var page: some View {
        switch store.selected {
        case .remote: RemotePage(store: store)
        case .diagnosis: DiagnosisPage(store: store)
        case .proxy: ProxyPage(store: store)
        case .speed: SpeedPage(store: store)
        case .ports: PortPage(store: store)
        case .awake: AwakePage(store: store)
        case .resources: ResourcePage(store: store)
        case .autopilot: AutopilotPage(store: store)
        case .settings: SettingsPage(store: store)
        }
    }
}

private struct NavigationStyle: ButtonStyle {
    let active: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background {
            if active {
                Color.clear.raisedSurface(12)
                    .overlay(alignment: .leading) { Capsule().fill(Color.ocean).frame(width: 3, height: 15) }
            } else if configuration.isPressed {
                RoundedRectangle(cornerRadius: 12).fill(Color.subtle)
            }
        }
    }
}
