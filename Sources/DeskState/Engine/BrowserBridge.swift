import AppKit
import DeskStateCore
import OSLog

/// Reads and reopens browser tabs through AppleScript (needs the Automation permission).
@MainActor
final class BrowserBridge {
    enum Family { case safari, chromium }

    private static let families: [String: Family] = [
        "com.apple.Safari": .safari,
        "com.apple.SafariTechnologyPreview": .safari,
        "com.google.Chrome": .chromium,
        "com.google.Chrome.beta": .chromium,
        "com.google.Chrome.dev": .chromium,
        "com.google.Chrome.canary": .chromium,
        "org.chromium.Chromium": .chromium,
        "com.microsoft.edgemac": .chromium,
        "com.brave.Browser": .chromium,
        "com.vivaldi.Vivaldi": .chromium,
    ]

    static func isSupported(_ bundleID: String) -> Bool { families[bundleID] != nil }

    /// Whether the user already allowed DeskState to control this running browser. Never asks.
    static func isAllowedWithoutAsking(_ bundleID: String) -> Bool {
        guard isSupported(bundleID) else { return false }
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let desc = target.aeDesc else { return false }
        return AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, false) == noErr
    }

    /// The last choice made on the save page, for workspaces that haven't got a browser yet.
    static let saveTabsDefaultsKey = "saveBrowserTabs"

    /// Whether `workspace` keeps browser tabs: what it did last time it had a browser, otherwise
    /// the last choice made on the save page.
    static func savesTabs(_ workspace: Workspace?) -> Bool {
        if let browser = workspace?.apps.first(where: { isSupported($0.bundleID) }) {
            return browser.browserWindows != nil
        }
        return UserDefaults.standard.object(forKey: saveTabsDefaultsKey) as? Bool ?? true
    }

    struct LiveWindow {
        let id: Int
        let urls: [String]
    }

    private let log = Logger(subsystem: "io.github.deskstate", category: "browser")

    // MARK: Reading

    /// Every normal (non-private) window with its tabs, or `nil` if the browser can't be scripted.
    func captureWindows(bundleID: String, displays: [DisplayInfo]) -> [BrowserWindow]? {
        guard let family = Self.families[bundleID] else { return nil }
        let activeIndex = family == .safari ? "index of current tab of w" : "active tab index of w"
        let item = "{name of w, bounds of w, \(activeIndex), URL of every tab of w}"
        guard let result = run(listScript(bundleID: bundleID, family: family, item: item)) else { return nil }

        return result.items.compactMap { entry in
            let fields = entry.items
            guard fields.count == 4, let frame = Self.rect(fromBounds: fields[1]) else { return nil }
            let tabs = fields[3].items.compactMap(\.stringValue).filter(Self.isRestorable)
            guard !tabs.isEmpty else { return nil }
            let active = min(max(Int(fields[2].int32Value) - 1, 0), tabs.count - 1)
            return BrowserWindow(
                title: fields[0].stringValue ?? "",
                frame: frame,
                displayUUID: DisplayInfo.bestMatch(for: frame, in: displays)?.uuid,
                tabs: tabs,
                activeTabIndex: active
            )
        }
    }

    func liveWindows(bundleID: String) -> [LiveWindow]? {
        guard let family = Self.families[bundleID],
              let result = run(listScript(bundleID: bundleID, family: family, item: "{id of w, URL of every tab of w}"))
        else { return nil }

        return result.items.compactMap { entry in
            let fields = entry.items
            guard fields.count == 2 else { return nil }
            return LiveWindow(id: Int(fields[0].int32Value), urls: fields[1].items.compactMap(\.stringValue))
        }
    }

    // MARK: Writing

    @discardableResult
    func createWindow(bundleID: String, tabs: [String], activeTabIndex: Int, bounds: CGRect) -> Bool {
        guard let family = Self.families[bundleID], let first = tabs.first else { return false }
        let moreTabs = tabs.dropFirst()
            .map { "make new tab at end of tabs with properties {URL:\(Self.quote($0))}" }
            .joined(separator: "\n")
        let active = activeTabIndex + 1

        let source = switch family {
        case .safari: """
            tell application id "\(bundleID)"
                make new document with properties {URL:\(Self.quote(first))}
                set w to front window
                tell w
                    \(moreTabs)
                    set current tab to tab \(active)
                end tell
                set bounds of w to \(Self.boundsLiteral(bounds))
            end tell
            """
        case .chromium: """
            tell application id "\(bundleID)"
                set w to make new window
                set URL of active tab of w to \(Self.quote(first))
                tell w
                    \(moreTabs)
                    set active tab index to \(active)
                end tell
                set bounds of w to \(Self.boundsLiteral(bounds))
            end tell
            """
        }
        return run(source) != nil
    }

    @discardableResult
    func setBounds(bundleID: String, windowID: Int, bounds: CGRect) -> Bool {
        let source = """
            tell application id "\(bundleID)" to set bounds of (first window whose id is \(windowID)) to \(Self.boundsLiteral(bounds))
            """
        return run(source) != nil
    }

    // MARK: Helpers

    private func listScript(bundleID: String, family: Family, item: String) -> String {
        let append = family == .chromium
            ? "if mode of w is not \"incognito\" then set end of out to \(item)"
            : "set end of out to \(item)"
        return """
            tell application id "\(bundleID)"
                set out to {}
                repeat with w in windows
                    try
                        \(append)
                    end try
                end repeat
                return out
            end tell
            """
    }

    private func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            // -1743: the user has not allowed DeskState to control this browser.
            log.error("AppleScript failed: \(error, privacy: .public)")
            return nil
        }
        return result
    }

    private static func isRestorable(_ url: String) -> Bool {
        URL(string: url)?.scheme != nil
    }

    private static func rect(fromBounds descriptor: NSAppleEventDescriptor) -> CGRect? {
        let values = descriptor.items.map(\.doubleValue)
        guard values.count == 4 else { return nil }
        return CGRect(x: values[0], y: values[1], width: values[2] - values[0], height: values[3] - values[1])
    }

    private static func boundsLiteral(_ rect: CGRect) -> String {
        "{\(Int(rect.minX)), \(Int(rect.minY)), \(Int(rect.maxX)), \(Int(rect.maxY))}"
    }

    private static func quote(_ string: String) -> String {
        let escaped = string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}

private extension NSAppleEventDescriptor {
    var items: [NSAppleEventDescriptor] {
        guard numberOfItems > 0 else { return [] }
        return (1...numberOfItems).compactMap { atIndex($0) }
    }
}
