import Foundation
import IOKit.pwr_mgt
import AwaitDogCore

/// 用 IOKit 电源断言实现防休眠（不派生 caffeinate 子进程）。
/// 进程退出时系统自动释放断言，不会残留。
final class PowerAssertionManager {
    private var assertionIDs: [IOPMAssertionID] = []
    private(set) var activeTypes: [String] = []

    func apply(mode: AwakeMode) {
        release()
        var types: [String] = []
        if mode != .displayOnly {
            types.append(kIOPMAssertionTypePreventUserIdleSystemSleep)
        }
        if mode != .systemOnly {
            types.append(kIOPMAssertionTypePreventUserIdleDisplaySleep)
        }
        for type in types {
            var assertionID: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                type as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "AwaitDog is keeping your Mac awake" as CFString,
                &assertionID
            )
            if result == kIOReturnSuccess {
                assertionIDs.append(assertionID)
                activeTypes.append(type)
            } else {
                NSLog("[AwaitDog] IOPMAssertionCreateWithName(%@) failed: %d", type, result)
            }
        }
    }

    func release() {
        for id in assertionIDs {
            _ = IOPMAssertionRelease(id)
        }
        assertionIDs.removeAll()
        activeTypes.removeAll()
    }

    deinit {
        release()
    }
}
