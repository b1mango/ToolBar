import SwiftUI
import ToolBarCore

extension Color {
    static let ocean = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0.17, green: 0.77, blue: 0.82, alpha: 1)
                : NSColor(srgbRed: 0.05, green: 0.45, blue: 0.50, alpha: 1)
        })
    static let subtle = Color.primary.opacity(0.046)
    static let hairline = Color.primary.opacity(0.105)
    static let paper = Color(nsColor: .textBackgroundColor)
}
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
    var body: some View {
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 32, y: sz.height / 32)
            for i in 0...2 {
                let d = CGFloat(i) * 6
                var path = Path()
                path.move(to: CGPoint(x: 3, y: 10 + d))
                path.addLine(to: CGPoint(x: 16, y: 17 + d))
                path.addLine(to: CGPoint(x: 29, y: 10 + d))
                if i == 0 {
                    path.addLine(to: CGPoint(x: 16, y: 3))
                    path.closeSubpath()
                }
                ctx.stroke(
                    path, with: .color(.ocean),
                    style: StrokeStyle(lineWidth: 2.65, lineCap: .round, lineJoin: .round))
            }
            var p = Path()
            p.move(to: CGPoint(x: 11, y: 10))
            p.addLine(to: CGPoint(x: 16, y: 7.4))
            p.addLine(to: CGPoint(x: 21, y: 10))
            p.addLine(to: CGPoint(x: 16, y: 12.6))
            p.closeSubpath()
            ctx.fill(p, with: .color(.ocean))
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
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
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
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
            Text(title).font(.system(size: 12)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value).font(.system(size: font, weight: .semibold, design: .rounded)).monospacedDigit()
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
                error ? Color.orange : Color.secondary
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
        configuration.label.font(.system(size: 13, weight: .medium)).foregroundStyle(
            filled ? Color.white : Color.ocean
        ).padding(.horizontal, 13).frame(minHeight: 32).background(
            RoundedRectangle(cornerRadius: 8).fill(
                filled ? Color(red: 0.04, green: 0.43, blue: 0.47) : Color.ocean.opacity(0.10))
        ).opacity(!enabled ? 0.42 : (configuration.isPressed ? 0.7 : 1))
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
                    Text(text(item)).font(.system(size: 13, weight: value == item ? .semibold : .regular))
                        .foregroundStyle(value == item ? Color.primary : Color.secondary).frame(
                            maxWidth: .infinity, minHeight: 30
                        ).background {
                            if value == item {
                                RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .controlBackgroundColor))
                                    .shadow(color: .black.opacity(0.11), radius: 1.5, y: 0.8)
                            }
                        }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(value == item ? .isSelected : [])
            }
        }.padding(3).background(.primary.opacity(0.068), in: RoundedRectangle(cornerRadius: 10)).animation(
            reduced ? nil : .easeOut(duration: 0.14), value: value)
    }
}
struct Field: View {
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
            TextField(label, text: $text).textFieldStyle(.plain).accessibilityLabel(label)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }.buttonStyle(.plain).accessibilityLabel("清空")
            }
        }.padding(.horizontal, 10).frame(height: 34).background(
            Color.paper.opacity(0.65), in: RoundedRectangle(cornerRadius: 8)
        ).overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.hairline))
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
    var body: some View {
        Canvas { ctx, size in
            let maxY = max(0.001, data.max() ?? 0) * 1.12
            for j in 0...2 {
                let y = 3 + (size.height - 6) * CGFloat(j) / 2
                var g = Path()
                g.move(to: CGPoint(x: 0, y: y))
                g.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(g, with: .color(.hairline), style: StrokeStyle(lineWidth: 0.7, dash: [3, 4]))
            }
            guard !data.isEmpty else { return }
            let step = size.width / CGFloat(max(data.count - 1, 1))
            var path = Path()
            var end = CGPoint.zero
            for (i, n) in data.enumerated() {
                let pt = CGPoint(x: CGFloat(i) * step, y: size.height - 3 - (size.height - 6) * CGFloat(n / maxY))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                end = pt
            }
            var fill = path
            fill.addLine(to: CGPoint(x: end.x, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            ctx.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [.ocean.opacity(0.18), .ocean.opacity(0.01)]), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(
                path, with: .color(.ocean), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            ctx.fill(
                Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)), with: .color(.ocean))
        }.frame(height: height).padding(.horizontal, 3).accessibilityLabel("趋势图，共 \(data.count) 次采样")
    }
}
extension View {
    func softBox() -> some View {
        self.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
            Color.subtle, in: RoundedRectangle(cornerRadius: 11))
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
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Mark().frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("工具合集").font(.system(size: 17, weight: .semibold))
                        Text("ToolBar").font(.system(size: 12, weight: .medium)).tracking(0.35).foregroundStyle(
                            .secondary)
                    }
                }.padding(.horizontal, 9).padding(.bottom, 22)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                    TextField("查找工具", text: $store.search).textFieldStyle(.plain).focused($finding).onSubmit {
                        if let first = options.first { open(first) }
                    }.onExitCommand {
                        store.search = ""
                        finding = false
                    }
                    Text("⌘K").font(.system(size: 11)).foregroundStyle(.secondary)
                }.foregroundStyle(.secondary).padding(.horizontal, 9).frame(height: 33).background(
                    Color.paper.opacity(0.7), in: RoundedRectangle(cornerRadius: 8)
                ).overlay(RoundedRectangle(cornerRadius: 8).stroke(finding ? Color.ocean : Color.hairline))
                group("网络", Array(Tool.allCases.prefix(5)))
                group("系统", [.awake, .resources])
                if options.isEmpty { Text("未找到工具").foregroundStyle(.secondary).padding(12) }
                Spacer(minLength: 12)
                Divider().padding(.horizontal, 6).padding(.bottom, 8)
                if options.contains(.settings) { nav(.settings) }
            }.padding(.horizontal, 13).padding(.top, 43).padding(.bottom, 15).frame(width: 202).frame(
                maxHeight: .infinity
            ).background(Color(nsColor: .windowBackgroundColor))
            Rectangle().fill(Color.hairline).frame(width: 1)
            VStack(spacing: 0) {
                HStack {
                    Text(store.selected.rawValue).font(.system(size: 21, weight: .semibold))
                    Spacer()
                    accessory
                }.frame(height: 39).padding(.horizontal, 30).padding(.top, 32).padding(.bottom, 14)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) { page }.frame(
                        maxWidth: .infinity, alignment: .leading
                    ).padding(.horizontal, 30).padding(.bottom, 22)
                }.id(store.selected)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.paper)
        }.ignoresSafeArea().font(.system(size: 13)).tint(.ocean).frame(minWidth: 780, minHeight: 625)
            .background { Button("") { finding = true }.keyboardShortcut("k").hidden() }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("FocusToolSearch"))) { _ in
                finding = true
            }
            .animation(reduced ? nil : .easeOut(duration: 0.13), value: store.selected)
            .overlay(alignment: .bottom) {
                if !store.toast.isEmpty {
                    Text(store.toast).font(.system(size: 13, weight: .medium)).padding(.horizontal, 18).padding(
                        .vertical, 9
                    ).background(.regularMaterial, in: Capsule()).shadow(radius: 4).padding(.bottom, 18)
                }
            }
    }
    func open(_ t: Tool) {
        store.search = ""
        finding = false
        store.selected = t
    }
    @ViewBuilder func group(_ title: String, _ tools: [Tool]) -> some View {
        let show = tools.filter { options.contains($0) }
        if !show.isEmpty {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).padding(.leading, 10)
                .padding(.bottom, 6).padding(.top, 22)
            ForEach(show) { nav($0) }
        }
    }
    func nav(_ t: Tool) -> some View {
        let on = store.selected == t
        return Button {
            open(t)
        } label: {
            HStack(spacing: 11) {
                Image(systemName: t.symbol).font(.system(size: 15, weight: .regular)).frame(width: 20)
                Text(t.rawValue).font(.system(size: 14, weight: on ? .semibold : .regular))
                Spacer()
                if (t == .remote && store.operational && store.cap > 0) || (t == .awake && store.awake) {
                    Circle().fill(Color.ocean).frame(width: 6, height: 6)
                }
            }.foregroundStyle(on ? Color.ocean : Color.primary.opacity(0.83)).padding(.horizontal, 11).frame(
                height: 38
            ).background(on ? Color.ocean.opacity(0.115) : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.vertical, 1).accessibilityAddTraits(on ? .isSelected : [])
    }
    @ViewBuilder var accessory: some View {
        switch store.selected {
        case .remote: Tag(store.state, store.operational ? .ocean : .orange)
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
            }.help("刷新连接").disabled(store.routeBusy)
        case .ports:
            Button {
                store.loadPorts()
            } label: {
                Label(store.portBusy ? "读取中" : "刷新", systemImage: "arrow.clockwise")
            }.buttonStyle(ActionStyle()).disabled(store.portBusy)
        case .awake: Tag(store.awake ? "保持唤醒" : "已关闭", store.awake ? .ocean : .secondary)
        case .speed: Tag(store.speedBusy ? store.speedStatus : "手动测速", store.speedBusy ? .ocean : .secondary)
        case .resources: Tag("实时采样")
        case .settings: Text("ToolBar   1.0.0").foregroundStyle(.secondary)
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
        case .settings: SettingsPage(store: store)
        }
    }
}
