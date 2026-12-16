import Foundation
import IOKit.pwr_mgt

public final class AwakeLease {
    private var held = [IOPMAssertionID]()
    public init() {}
    public var active: Bool { !held.isEmpty }
    public func start(screen: Bool, seconds: Double = 0) throws {
        var next = [IOPMAssertionID]()
        var types = [kIOPMAssertionTypePreventUserIdleSystemSleep]
        if screen { types.append(kIOPMAssertionTypePreventUserIdleDisplaySleep) }
        for type in types {
            var id: IOPMAssertionID = 0
            let rc = IOPMAssertionCreateWithDescription(
                type as CFString, "ToolBar · 防休眠" as CFString, nil, nil, nil, seconds,
                kIOPMAssertionTimeoutActionRelease as CFString, &id)
            guard rc == kIOReturnSuccess else {
                for x in next { IOPMAssertionRelease(x) }
                throw ToolError("系统拒绝保持唤醒 (\(rc))")
            }
            next.append(id)
        }
        stop()
        held = next
    }
    public func stop() {
        for id in held { IOPMAssertionRelease(id) }
        held = []
    }
    deinit { stop() }
}
