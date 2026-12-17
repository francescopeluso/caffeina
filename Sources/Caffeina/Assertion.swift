import IOKit.pwr_mgt

struct Assertion {
    private var ids: [IOPMAssertionID] = []
    private(set) var display = false
    var isHeld: Bool { !ids.isEmpty }

    mutating func set(active: Bool, display: Bool) {
        guard active != isHeld || display != self.display else { return }
        release()
        guard active else { return }
        self.display = display
        let types = display
            ? [kIOPMAssertionTypePreventUserIdleDisplaySleep, kIOPMAssertionTypePreventUserIdleSystemSleep]
            : [kIOPMAssertionTypePreventUserIdleSystemSleep]
        for type in types {
            var id = IOPMAssertionID(0)
            if IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Caffeina" as CFString, &id) == kIOReturnSuccess {
                ids.append(id)
            }
        }
    }

    mutating func release() {
        ids.forEach { IOPMAssertionRelease($0) }
        ids.removeAll()
    }
}
