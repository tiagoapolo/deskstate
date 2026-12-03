import AppKit
import ApplicationServices

/// Accessibility permission checks.
enum AXAccess {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to Privacy & Security › Accessibility.
    static func promptForTrust() {
        // The literal value of kAXTrustedCheckOptionPrompt (a C global that Swift 6 rejects).
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Private HIServices calls, looked up at run time.
enum AXPrivate {
    typealias GetWindow = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    static let getWindow: GetWindow? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow")
        .map { unsafeBitCast($0, to: GetWindow.self) }
}

/// A top-level window of another app, reached through the Accessibility API.
/// Use only on the main actor.
struct AXWindow {
    let element: AXUIElement

    var title: String { element.string("AXTitle") ?? "" }
    var isStandard: Bool { element.string("AXSubrole") == "AXStandardWindow" }
    var isMinimized: Bool { element.bool("AXMinimized") ?? false }
    var isFullScreen: Bool { element.bool("AXFullScreen") ?? false }

    /// The window server's id for the window, through a private call that every window manager uses.
    var windowID: CGWindowID? {
        guard let getWindow = AXPrivate.getWindow else { return nil }
        var id: CGWindowID = 0
        return getWindow(element, &id) == .success && id != 0 ? id : nil
    }

    var frame: CGRect? {
        guard let origin = element.point("AXPosition"), let size = element.size("AXSize") else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// Size, then position, then size again: a window moving to a smaller display may refuse
    /// a size that only fits after it has moved.
    func setFrame(_ frame: CGRect) {
        element.setSize(frame.size)
        element.setPoint(frame.origin)
        element.setSize(frame.size)
    }

    func setMinimized(_ value: Bool) { element.setBool("AXMinimized", value) }
    func setFullScreen(_ value: Bool) { element.setBool("AXFullScreen", value) }
}

extension AXUIElement {
    static func application(pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        // Don't let one hung app stall a whole capture or restore.
        AXUIElementSetMessagingTimeout(element, 1.0)
        return element
    }

    /// Standard windows on the Spaces showing now. Use `allStandardWindows(pid:)` for every Space.
    func standardWindows() -> [AXWindow] {
        guard let windows = value("AXWindows") as? [AXUIElement] else { return [] }
        return windows.map(AXWindow.init).filter(\.isStandard)
    }

    /// Standard windows on every Space: the showing ones first, then those on hidden Spaces.
    @MainActor
    func allStandardWindows(pid: pid_t) -> [AXWindow] {
        guard let all = value("AXWindows") as? [AXUIElement] else { return [] } // Not responding.
        let showing = all.map(AXWindow.init)
        let known = Set(showing.compactMap(\.windowID))
        return showing.filter(\.isStandard) + SpaceWindows.offSpaceWindows(pid: pid, known: known)
    }

    func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func string(_ attribute: String) -> String? { value(attribute) as? String }
    func bool(_ attribute: String) -> Bool? { (value(attribute) as? NSNumber)?.boolValue }

    func point(_ attribute: String) -> CGPoint? {
        var point = CGPoint.zero
        guard let value = axValue(attribute), AXValueGetValue(value, .cgPoint, &point) else { return nil }
        return point
    }

    func size(_ attribute: String) -> CGSize? {
        var size = CGSize.zero
        guard let value = axValue(attribute), AXValueGetValue(value, .cgSize, &size) else { return nil }
        return size
    }

    func setPoint(_ point: CGPoint) {
        var point = point
        if let value = AXValueCreate(.cgPoint, &point) { set("AXPosition", value) }
    }

    func setSize(_ size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) { set("AXSize", value) }
    }

    func setBool(_ attribute: String, _ value: Bool) {
        set(attribute, NSNumber(value: value))
    }

    @discardableResult
    func set(_ attribute: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(self, attribute as CFString, value) == .success
    }

    private func axValue(_ attribute: String) -> AXValue? {
        guard let value = value(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }
}
