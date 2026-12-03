import AppKit
import DeskStateCore

@MainActor
enum Displays {
    /// The connected displays, in the global top-left-origin coordinate space used by Accessibility.
    static func current() -> [DisplayInfo] {
        let screens = NSScreen.screens
        // screens[0] holds the menu bar; Cocoa's bottom-left origin is measured from it.
        let primaryHeight = screens.first?.frame.height ?? 0

        return screens.compactMap { screen in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? NSNumber else { return nil }
            let id = CGDirectDisplayID(number.uint32Value)
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                  let uuidString = CFUUIDCreateString(nil, uuid) as String?
            else { return nil }

            return DisplayInfo(
                uuid: uuidString,
                name: screen.localizedName,
                frame: CGDisplayBounds(id),
                visibleFrame: flip(screen.visibleFrame, primaryHeight: primaryHeight),
                isMain: CGDisplayIsMain(id) != 0,
                isBuiltIn: CGDisplayIsBuiltin(id) != 0
            )
        }
    }

    private static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
