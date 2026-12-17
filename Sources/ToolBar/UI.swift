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
            Image(systemName: "t.square").resizable().scaledToFit().foregroundStyle(Color.ocean)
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
            Circle().fill(color).frame(width: 5, height: 5)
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
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return configuration.label.font(.system(size: 13, weight: .medium))
            .foregroundStyle(filled ? Color.controlText : Color.ink)
            .padding(.horizontal, 12).frame(minHeight: 32)
            .background(shape.fill(filled ? Color.controlFill : Color.raised))
            .overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.75))
            .opacity(!enabled ? 0.45 : (configuration.isPressed ? 0.66 : 1))
    }
}

/// Shared hover and pressed feedback for flat command rows, sidebar items and popover shortcuts.
struct CommandStyle: ButtonStyle {
    var selected = false
    private var hovered = State(initialValue: false)
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        configuration.isPressed
                            ? Color.hairline
                            : selected ? .selection : hovered.wrappedValue && enabled ? .subtle : .clear)
            }
            .onHover { hovered.wrappedValue = $0 }
            .opacity(enabled ? 1 : 0.5)
    }
}

struct Modes<T: Hashable>: View {
    let labels: [T]
    @Binding var value: T
    let text: (T) -> String
    let label: String
    init(_ labels: [T], _ value: Binding<T>, label: String, text: @escaping (T) -> String) {
        self.labels = labels
        self._value = value
        self.label = label
        self.text = text
    }
    var body: some View {
        Picker(label, selection: $value) {
            ForEach(labels, id: \.self) { item in Text(text(item)).tag(item) }
        }.pickerStyle(.segmented).labelsHidden().controlSize(.large).tint(.selectedControl)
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
        }.padding(.horizontal, 10).frame(height: 32).well(focused: focused)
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
    var compact = false
    var inspectable = false
    private var cursor = State<CGFloat?>(initialValue: nil)
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { ctx, size in
            let tint = Color.ocean
            let maxY = max(0.001, data.max() ?? 0) * 1.12
            for j in 0..<(compact ? 0 : 3) {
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
            let start: CGFloat = data.count == 1 ? size.width - 3 : 3
            var path = Path()
            var end = CGPoint.zero
            for (i, n) in data.enumerated() {
                let pt = CGPoint(
                    x: start + CGFloat(i) * step, y: size.height - 3 - (size.height - 6) * CGFloat(n / maxY))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                end = pt
            }
            var fill = path
            fill.addLine(to: CGPoint(x: end.x, y: size.height))
            fill.addLine(to: CGPoint(x: start, y: size.height))
            fill.closeSubpath()
            ctx.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [tint.opacity(0.16), tint.opacity(0.01)]), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(
                path, with: .color(tint), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            if inspectable, let fraction = cursor.wrappedValue, data.count > 1 {
                let index = Int((fraction * CGFloat(data.count - 1)).rounded())
                let sample = data[index]
                let x = start + CGFloat(index) * step
                end = CGPoint(x: x, y: size.height - 3 - (size.height - 6) * CGFloat(sample / maxY))
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(line, with: .color(tint.opacity(0.45)), lineWidth: 1)
                let label = Text(speed(sample)).font(.system(size: 12, weight: .medium)).monospacedDigit()
                    .foregroundColor(.ink)
                let resolved = ctx.resolve(label)
                let width = resolved.measure(in: size).width + 16
                let origin = x + width + 10 < size.width ? x + 8 : x - width - 8
                let bounds = CGRect(x: origin, y: 2, width: width, height: 24)
                let box = Path(roundedRect: bounds, cornerRadius: 6)
                ctx.fill(box, with: .color(.panel))
                ctx.stroke(box, with: .color(.hairline), lineWidth: 1)
                ctx.draw(resolved, at: .init(x: bounds.midX, y: bounds.midY))
            }
            ctx.fill(
                Path(ellipseIn: CGRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)), with: .color(tint))
        }.overlay {
            if inspectable {
                GeometryReader { area in
                    Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                        switch phase {
                        case .active(let point):
                            cursor.wrappedValue = min(1, max(0, (point.x - 3) / max(1, area.size.width - 6)))
                        case .ended: cursor.wrappedValue = nil
                        }
                    }
                }
            }
        }.frame(height: height).padding(.horizontal, 3).accessibilityLabel("趋势图，共 \(data.count) 次采样")
    }
}
extension View {
    func softBox() -> some View {
        self.padding(16).frame(maxWidth: .infinity, alignment: .leading).frost()
    }
    func titleStyle() -> some View { self.font(.system(size: 14, weight: .semibold)) }
}
enum WindowLayout {
    static let titleInset: CGFloat = 36
    static let sidebarWidth: CGFloat = 200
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
                    Text(store.selected.rawValue).font(.system(size: 21, weight: .semibold))
                    Spacer()
                    accessory
                }.frame(height: 36).padding(.top, WindowLayout.titleInset).padding(.bottom, 8).padding(
                    .horizontal, 28
                )
                .frame(maxWidth: 970)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) { page }
                            .frame(maxWidth: 914, alignment: .leading)
                            .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 24)
                            .frame(maxWidth: .infinity)
                    }.id(store.selected).onChange(of: store.showHelp) { _, open in
                        guard open && store.selected == .remote else { return }
                        withAnimation(reduced ? nil : .easeOut(duration: 0.18)) {
                            proxy.scrollTo("downloadEnd", anchor: .bottom)
                        }
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.background(Color.paper).ignoresSafeArea()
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
                Mark().frame(width: 32, height: 32)
                Text("ToolBar").font(.system(size: 18, weight: .semibold)).tracking(-0.45)
                if AppVariant.testing { Text("测试版").font(.system(size: 11)).foregroundStyle(Color.quiet) }
            }.frame(height: 36).padding(.leading, 6).padding(.bottom, 16).accessibilityElement(children: .combine)
                .accessibilityLabel("工具合集 " + AppVariant.name)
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
            }.foregroundStyle(Color.quiet).padding(.horizontal, 10).frame(height: 30).well(focused: finding)
            group("网络", Array(Tool.allCases.prefix(5)))
            group("系统", [.awake, .resources, .menuBar, .autopilot])
            if options.isEmpty { Text("未找到工具").foregroundStyle(.secondary).padding(12) }
            Spacer(minLength: 12)
            Divider().padding(.horizontal, 8).padding(.bottom, 8)
            if options.contains(.settings) { nav(.settings) }
        }.padding(.horizontal, 12).padding(.top, WindowLayout.titleInset).padding(.bottom, 12).frame(
            width: WindowLayout.sidebarWidth
        )
        .frame(maxHeight: .infinity).background(Mist(tint: .rail))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.hairline).frame(width: 0.5) }
    }
    func open(_ t: Tool) {
        store.search = ""
        finding = false
        store.selected = t
    }
    @ViewBuilder func group(_ title: String, _ tools: [Tool]) -> some View {
        let show = tools.filter { options.contains($0) }
        if !show.isEmpty {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.quiet).padding(.leading, 10)
                .padding(.bottom, 6).padding(.top, 20)
            ForEach(show) { nav($0) }
        }
    }
    func nav(_ t: Tool) -> some View {
        let on = store.selected == t
        return Button {
            open(t)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: t.symbol).font(.system(size: 15, weight: on ? .medium : .regular))
                    .foregroundStyle(on ? Color.ocean : Color.quiet).frame(width: 21)
                Text(t.rawValue).font(.system(size: 13, weight: on ? .medium : .regular)).foregroundStyle(
                    on ? Color.ocean : Color.ink)
                Spacer()
                if (t == .remote && store.limited) || (t == .awake && store.awake) {
                    Circle().fill(Color.ocean).frame(width: 6, height: 6)
                }
            }.padding(.horizontal, 10).frame(height: 34).contentShape(Rectangle())
        }.buttonStyle(CommandStyle(selected: on)).padding(.vertical, 1)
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
        case .menuBar:
            Text(store.spacing.currentLabel).monospacedDigit().foregroundStyle(Color.quiet)
        case .autopilot: AutopilotActions(store: store)
        case .settings:
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? "开发版"
            let build = info?["CFBundleVersion"] as? String
            Text("ToolBar   " + version + (build.map { " (\($0))" } ?? "")).foregroundStyle(.secondary)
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
        case .menuBar: MenuBarPage(store: store)
        case .autopilot: AutopilotPage(store: store)
        case .settings: SettingsPage(store: store)
        }
    }
}
