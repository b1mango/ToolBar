import SwiftUI

struct MenuBarPage: View {
    @Bindable var store: Store
    private var spacing: MenuBarSpacing { store.spacing }
    private let presets = [8, 10, 16, 20]
    private var points: Binding<Double> {
        Binding(get: { Double(spacing.draft) }, set: { store.spacing.draft = Int($0.rounded()) })
    }

    var body: some View {
        Instrument {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("图标间距预览").titleStyle()
                    Spacer()
                    Text(comparison).font(.system(size: 12)).monospacedDigit()
                        .foregroundStyle(Color.quiet)
                }
                VStack(spacing: 0) {
                    previewRow("系统默认", points: MenuBarSpacing.standard, selected: false)
                    Divider()
                    previewRow(
                        spacing.canApply || !spacing.loaded ? "预览" : "当前", points: spacing.draft, selected: true)
                }
            }
        }
        Instrument {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Text("全局间距").titleStyle()
                    Spacer()
                    Text("\(spacing.draft) pt").font(.system(size: 18, weight: .medium)).monospacedDigit()
                        .foregroundStyle(Color.ocean)
                    Stepper("微调间距", value: $store.spacing.draft, in: MenuBarSpacing.range)
                        .labelsHidden().accessibilityValue("\(spacing.draft) 点")
                }
                HStack(spacing: 12) {
                    Text("紧凑")
                    Slider(
                        value: points,
                        in: Double(MenuBarSpacing.range.lowerBound)...Double(MenuBarSpacing.range.upperBound)
                    ) {
                        Text("全局图标间距")
                    }.labelsHidden().accessibilityValue("\(spacing.draft) 点")
                    Text("宽松")
                }.font(.system(size: 12)).foregroundStyle(Color.quiet)
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { value in
                        let selected = spacing.draft == value
                        Button {
                            store.spacing.draft = value
                        } label: {
                            Text("\(value) pt").monospacedDigit().fontWeight(.medium)
                                .foregroundStyle(selected ? Color.ocean : Color.quiet)
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }.buttonStyle(CommandStyle(selected: selected))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.padding(4).well(12)
            }.disabled(!spacing.loaded)
        }
        HStack(spacing: 12) {
            Button("恢复系统默认") { save(reset: true) }.buttonStyle(ActionStyle())
                .disabled(!spacing.loaded || spacing.current == nil)
            Spacer()
            if spacing.canApply && MenuBarSpacing.range.contains(spacing.current ?? MenuBarSpacing.standard) {
                Button("撤销调整") { store.spacing.discard() }
                    .buttonStyle(.plain).foregroundStyle(Color.quiet)
            }
            Button("应用间距") { save(reset: false) }.buttonStyle(ActionStyle(filled: true))
                .disabled(!spacing.canApply)
        }
        if !spacing.error.isEmpty {
            HStack {
                Hint(spacing.error, error: true)
                Spacer()
                Button("重新读取") { store.spacing.refresh() }.buttonStyle(ActionStyle())
            }
        }
        Hint("更改对当前用户生效。部分 App 需要退出后重新打开，自定义布局的图标可能保持原样。")
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                store.spacing.refresh()
            }
    }

    private var comparison: String {
        let delta = MenuBarSpacing.standard - spacing.draft
        if delta == 0 { return "与系统默认间距相同" }
        return (delta > 0 ? "每个图标约节省 " : "每个图标约增加 ") + "\(abs(delta)) pt"
    }

    private func previewRow(_ label: String, points: Int, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Text(label).fontWeight(.medium).frame(width: 56, alignment: .leading)
            Text("\(points) pt").monospacedDigit().foregroundStyle(selected ? Color.ocean : Color.quiet)
            Spacer(minLength: 4)
            HStack(spacing: CGFloat(points)) {
                Image(nsImage: AppDelegate.tenon).renderingMode(.template)
                    .foregroundStyle(selected ? Color.ocean : Color.quiet)
                ForEach(
                    ["cpu", "headphones", "moon.fill", "bell.fill", "wifi", "battery.75percent", "switch.2"],
                    id: \.self
                ) { symbol in
                    Image(systemName: symbol).frame(width: 20)
                }
            }.font(.system(size: 15, weight: .medium)).foregroundStyle(selected ? Color.ink : Color.quiet)
                .accessibilityHidden(true)
        }.frame(height: 52).accessibilityElement(children: .combine)
    }

    private func save(reset: Bool) {
        if store.spacing.apply(reset: reset) {
            store.flash(reset ? "已恢复系统默认间距" : "全局间距已设为 \(spacing.draft) pt")
        }
    }
}
