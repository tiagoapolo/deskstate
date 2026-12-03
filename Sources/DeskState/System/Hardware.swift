import IOKit.ps

enum Hardware {
    /// MacBooks are the only Macs with an internal battery, and the only ones with a lid.
    /// With the lid closed the built-in screen vanishes from the display list, so the displays
    /// alone can't tell a closed laptop from a desktop Mac.
    static let isLaptop: Bool = {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return false }
        return sources.contains { source in
            let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any]
            return description?["Type"] as? String == "InternalBattery"
        }
    }()
}
