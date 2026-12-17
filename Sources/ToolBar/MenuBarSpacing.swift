import Foundation
import ToolBarCore

/// Only the current user's spacing override. A missing key follows macOS defaults.
struct MenuBarSpacing {
    static let standard = 16
    static let range = 4...24
    private static let key = "NSStatusItemSpacing" as CFString
    private let domain: CFString
    private(set) var current: Int?
    private(set) var error = ""
    private(set) var loaded = false
    var draft = standard

    init(isolated: Bool = false) {
        domain =
            isolated ? "cc.b1mango.toolbar.tests.spacing.\(getpid())" as CFString : kCFPreferencesAnyApplication
    }

    var currentLabel: String {
        guard loaded else { return "未读取" }
        return current.map { "已设置  \($0) pt" } ?? "系统默认"
    }
    var canApply: Bool {
        loaded && Self.range.contains(draft) && draft != (current ?? Self.standard)
    }

    mutating func discard() {
        draft = min(Self.range.upperBound, max(Self.range.lowerBound, current ?? Self.standard))
        error = ""
    }

    private func read() throws -> Int? {
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else {
            throw ToolError("无法同步菜单栏偏好，请重新读取。")
        }
        guard
            let value = CFPreferencesCopyValue(
                Self.key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        else { return nil }
        if let text = value as? String, let number = Int(text) { return number }
        if CFGetTypeID(value) == CFNumberGetTypeID(), let number = value as? Int { return number }
        throw ToolError("现有间距格式异常，请检查系统偏好后重试。")
    }

    mutating func refresh() {
        do {
            let value = try read()
            if !loaded || value != current { adopt(value) }
            error = ""
        } catch {
            loaded = false
            self.error = error.localizedDescription
        }
    }

    private mutating func adopt(_ value: Int?) {
        current = value
        discard()
        loaded = true
    }

    @discardableResult
    mutating func apply(reset: Bool = false) -> Bool {
        guard loaded, reset ? current != nil : canApply else { return false }
        do {
            let existing = try read()
            guard existing == current else {
                adopt(existing)
                throw ToolError("其他应用已更改间距，已重新读取。请确认后再调整。")
            }
            guard !CFPreferencesAppValueIsForced(Self.key, domain) else {
                throw ToolError("这台 Mac 的菜单栏间距由管理策略控制。")
            }
            let value: Int? = reset ? nil : draft
            CFPreferencesSetValue(
                Self.key, value.map { NSNumber(value: $0) }, domain, kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost)
            let saved = try read()
            adopt(saved)
            guard saved == value else { throw ToolError("系统没有保存间距，请重新设置。") }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}
