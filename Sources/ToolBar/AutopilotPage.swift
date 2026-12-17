import SwiftUI
import ToolBarCore

struct AutopilotActions: View {
    @Bindable var store: Store

    var body: some View {
        let batch = store.autopilot?.batch
        HStack(spacing: 10) {
            if let file = batch?.reportURL {
                Button(batch?.closed == nil ? "查看进度" : "查看晨报") {
                    if !NSWorkspace.shared.open(file) { store.flash("未能打开报告") }
                }.buttonStyle(ActionStyle())
            }
            Button(store.stoppingBatch ? "正在结束" : "结束托管") {
                store.confirmBatch = batch?.id
            }.buttonStyle(ActionStyle()).disabled(batch == nil || batch?.closed != nil || store.stoppingBatch)
                .confirmationDialog(
                    "结束本次托管？",
                    isPresented: Binding(
                        get: { store.confirmBatch != nil }, set: { if !$0 { store.confirmBatch = nil } }
                    ), titleVisibility: .visible, presenting: store.confirmBatch
                ) { id in
                    Button("停止派发", role: .destructive) {
                        store.stoppingBatch = true
                        Task {
                            defer { store.stoppingBatch = false }
                            do {
                                try await AutopilotPanel.stop(id)
                                store.flash("已停止派发，进行中的任务继续运行")
                            } catch { store.flash(error.localizedDescription) }
                            if store.selected == .autopilot { store.refreshPage() }
                        }
                    }
                    Button("取消", role: .cancel) {}
                } message: { _ in
                    Text("不再安排新任务。已启动的任务和远程进程会继续运行。")
                }
        }
    }
}

struct AutopilotPage: View {
    @Bindable var store: Store
    private var deadline: String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: store.hostingTime)
        let clock = String(format: "%02d:%02d", parts.hour ?? 8, parts.minute ?? 0)
        let now = Date()
        let next = Calendar.current.nextDate(after: now, matching: parts, matchingPolicy: .nextTime) ?? now
        return (Calendar.current.isDate(next, inSameDayAs: now) ? "今天 " : "明天 ") + clock
    }

    var body: some View {
        status
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Text("截止")
                HStack(spacing: 6) {
                    Image(systemName: "clock").foregroundStyle(Color.ocean).accessibilityHidden(true)
                    DeadlinePicker(time: $store.hostingTime).fixedSize()
                }.padding(.horizontal, 10).frame(height: 30).well()
            }
            Menu {
                ForEach(["均衡", "省额度", "质量优先", "赶进度"], id: \.self) { option in
                    Button {
                        store.hostingStyle = option
                    } label: {
                        if store.hostingStyle == option {
                            Label(option, systemImage: "checkmark")
                        } else {
                            Text(option)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(store.hostingStyle)
                    Image(systemName: "chevron.down").font(.caption)
                }.padding(.horizontal, 10).frame(height: 28).well()
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("执行偏好").accessibilityLabel(
                "执行偏好"
            ).accessibilityValue(store.hostingStyle)
            Spacer(minLength: 0)
            Toggle("允许 Windows", isOn: $store.allowsWindows).toggleStyle(.switch).controlSize(.small)
        }.padding(.horizontal, 4)
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                card(.night)
                card(.away)
            }
            GridRow {
                card(.mac)
                card(.finish)
            }
        }
        Hint("复制后发到 T3 主控会话。单机托管始终只用 Mac。")
    }

    @ViewBuilder var status: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Overnight Autopilot").font(.system(size: 15, weight: .semibold))
                Spacer()
                if let panel = store.autopilot {
                    Tag(panel.watching ? "监听中" : "监听已停止", panel.watching ? .ocean : .warningInk)
                }
            }
            if let panel = store.autopilot {
                HStack {
                    if let batch = panel.batch {
                        Text(batch.closed ?? "\(batch.name) · \(batch.jobs.count) 项").titleStyle()
                        if batch.closed == nil {
                            Text(Date(timeIntervalSince1970: batch.end), style: .time).monospacedDigit()
                            Text("截止")
                        }
                    } else {
                        Text("暂无托管任务")
                    }
                    Spacer()
                    Text("Magpie · " + panel.routeLabel).foregroundStyle(panel.gateway ? Color.quiet : .warningInk)
                }
                if let batch = panel.batch {
                    ForEach(batch.jobs.indices, id: \.self) { i in
                        let job = batch.jobs[i]
                        Divider()
                        HStack {
                            Text(job.title).lineLimit(1).help(job.title)
                            Spacer()
                            if !job.note.isEmpty {
                                Text(job.note).foregroundStyle(Color.quiet).lineLimit(1).help(job.note)
                            }
                            Text(job.label).fixedSize().foregroundStyle(
                                ["blocked", "decision", "rejected"].contains(job.phase) ? Color.warningInk : .ocean
                            )
                        }
                    }
                }
            } else if !store.autopilotError.isEmpty {
                Hint(store.autopilotError, error: true)
            } else {
                Text("正在读取本机状态…").foregroundStyle(Color.quiet)
            }
        }.padding(16).frost()
    }

    func card(_ mode: HostingMode) -> some View {
        let prompt = mode.prompt(until: deadline, style: store.hostingStyle, windows: store.allowsWindows)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: mode.symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(
                    Color.ocean)
                Text(mode.rawValue).font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 4)
                Button {
                    store.copy(prompt)
                } label: {
                    Label("复制", systemImage: "doc.on.doc")
                }.buttonStyle(ActionStyle()).accessibilityLabel("复制" + mode.rawValue + "指令")
            }
            Text(verbatim: prompt).font(.system(size: 13)).foregroundStyle(Color.quiet).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).frost(16)
    }
}

// Leave the field transparent so the shared control surface handles both appearances.
private struct DeadlinePicker: NSViewRepresentable {
    @Binding var time: Date

    final class Coordinator: NSObject {
        var time: Binding<Date>
        init(_ time: Binding<Date>) { self.time = time }

        @objc func changed(_ picker: NSDatePicker) {
            time.wrappedValue = picker.dateValue
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($time) }

    func makeNSView(context: Context) -> NSDatePicker {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinute
        picker.isBezeled = false
        picker.isBordered = false
        picker.drawsBackground = false
        picker.backgroundColor = .clear
        picker.textColor = .labelColor
        picker.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        picker.setAccessibilityLabel("截止时间")
        picker.dateValue = time
        picker.target = context.coordinator
        picker.action = #selector(Coordinator.changed(_:))
        return picker
    }

    func updateNSView(_ picker: NSDatePicker, context: Context) {
        context.coordinator.time = $time
        if picker.dateValue != time { picker.dateValue = time }
    }
}
