import CoreGraphics
import Foundation

/// A physical display as it was (or is) connected.
///
/// All rectangles use the global Quartz / Accessibility coordinate space:
/// origin at the top-left of the primary display, y growing downwards.
public struct DisplayInfo: Codable, Hashable, Sendable {
    /// Stable identifier from `CGDisplayCreateUUIDFromDisplayID`; survives reboots and reconnects.
    public var uuid: String
    public var name: String
    public var frame: CGRect
    /// The frame minus the menu bar and Dock.
    public var visibleFrame: CGRect
    public var isMain: Bool
    /// The laptop's own screen. Optional so files written before this field existed still decode.
    public var isBuiltIn: Bool?

    public init(uuid: String, name: String, frame: CGRect, visibleFrame: CGRect, isMain: Bool, isBuiltIn: Bool? = nil) {
        self.uuid = uuid
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.isMain = isMain
        self.isBuiltIn = isBuiltIn
    }

    /// An order-independent key for a set of connected displays.
    public static func fingerprint(_ displays: [DisplayInfo]) -> String {
        displays.map(\.uuid).sorted().joined(separator: "+")
    }

    /// The display that holds most of `frame`, or the nearest one if it is off-screen.
    public static func bestMatch(for frame: CGRect, in displays: [DisplayInfo]) -> DisplayInfo? {
        let overlaps = displays.map { ($0, $0.frame.intersection(frame).area) }
        if let best = overlaps.max(by: { $0.1 < $1.1 }), best.1 > 0 {
            return best.0
        }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return displays.min { $0.frame.distance(to: center) < $1.frame.distance(to: center) }
    }
}

/// One window of an app, as captured through the Accessibility API.
public struct WindowState: Codable, Hashable, Sendable {
    public var title: String
    public var frame: CGRect
    public var displayUUID: String?
    public var isMinimized: Bool
    public var isFullScreen: Bool
    /// Full-screen windows sharing one Split View Space have the same number; `nil` otherwise.
    /// The numbers only mean something within one saved workspace. Optional so files written
    /// before this field existed still decode.
    public var splitViewGroup: Int?

    public init(
        title: String,
        frame: CGRect,
        displayUUID: String?,
        isMinimized: Bool = false,
        isFullScreen: Bool = false,
        splitViewGroup: Int? = nil
    ) {
        self.title = title
        self.frame = frame
        self.displayUUID = displayUUID
        self.isMinimized = isMinimized
        self.isFullScreen = isFullScreen
        self.splitViewGroup = splitViewGroup
    }
}

/// A browser window and its tabs, as captured through AppleScript.
public struct BrowserWindow: Codable, Hashable, Sendable {
    public var title: String
    public var frame: CGRect
    public var displayUUID: String?
    public var tabs: [String]
    /// Zero-based index of the selected tab.
    public var activeTabIndex: Int

    public init(title: String, frame: CGRect, displayUUID: String?, tabs: [String], activeTabIndex: Int) {
        self.title = title
        self.frame = frame
        self.displayUUID = displayUUID
        self.tabs = tabs
        self.activeTabIndex = activeTabIndex
    }
}

public struct AppState: Codable, Hashable, Sendable, Identifiable {
    public var id: String { bundleID }
    public var bundleID: String
    public var name: String
    public var bundlePath: String?
    public var isHidden: Bool
    public var windows: [WindowState]
    /// Tabs per window for supported browsers; `nil` for other apps or when tabs could not be read.
    public var browserWindows: [BrowserWindow]?

    public init(
        bundleID: String,
        name: String,
        bundlePath: String?,
        isHidden: Bool = false,
        windows: [WindowState],
        browserWindows: [BrowserWindow]? = nil
    ) {
        self.bundleID = bundleID
        self.name = name
        self.bundlePath = bundlePath
        self.isHidden = isHidden
        self.windows = windows
        self.browserWindows = browserWindows
    }
}

public struct Workspace: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var updatedAt: Date
    public var displays: [DisplayInfo]
    public var apps: [AppState]
    /// Restore automatically after the Mac wakes from sleep.
    public var restoreOnWake: Bool
    /// Restore automatically when the connected displays change to match `displayRule`.
    public var restoreOnDisplayChange: Bool
    /// Which monitors (and lid state) trigger `restoreOnDisplayChange`. Workspaces saved before
    /// rules existed have none and match when exactly their saved displays are connected.
    public var displayRule: DisplayRule?
    /// Apps the user chose to leave out. Their saved windows stay in `apps`, so they can be switched
    /// back on later, but restores skip them, and updating the workspace keeps leaving them out.
    /// Optional so files written before this field existed still decode.
    public var excludedBundleIDs: Set<String>?
    /// Save the layout automatically when a display disconnects, the Mac locks or sleeps, or the
    /// user logs out. Optional so files written before this field existed still decode.
    public var keepUpToDate: Bool?

    public init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        displays: [DisplayInfo],
        apps: [AppState],
        restoreOnWake: Bool = false,
        restoreOnDisplayChange: Bool = false,
        displayRule: DisplayRule? = nil,
        excludedBundleIDs: Set<String>? = nil,
        keepUpToDate: Bool? = nil
    ) {
        self.displayRule = displayRule
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.displays = displays
        self.apps = apps
        self.restoreOnWake = restoreOnWake
        self.restoreOnDisplayChange = restoreOnDisplayChange
        self.excludedBundleIDs = excludedBundleIDs
        self.keepUpToDate = keepUpToDate
    }

    public var isKeptUpToDate: Bool { keepUpToDate ?? false }

    /// This workspace with the apps in `excluded` marked as left out.
    /// Earlier exclusions of apps missing from this capture are kept, so an app that was left
    /// out stays left out even if it wasn't running when the workspace was updated.
    public func excluding(_ excluded: Set<String>, previouslyExcluded: Set<String> = []) -> Workspace {
        var copy = self
        let captured = Set(apps.map(\.bundleID))
        let all = excluded.union(previouslyExcluded.subtracting(captured))
        copy.excludedBundleIDs = all.isEmpty ? nil : all
        return copy
    }

    public func isIncluded(_ bundleID: String) -> Bool {
        !(excludedBundleIDs?.contains(bundleID) ?? false)
    }

    /// Switches one saved app on or off.
    public mutating func setIncluded(_ bundleID: String, _ included: Bool) {
        var excluded = excludedBundleIDs ?? []
        if included { excluded.remove(bundleID) } else { excluded.insert(bundleID) }
        excludedBundleIDs = excluded.isEmpty ? nil : excluded
    }

    /// The apps a restore brings back.
    public var includedApps: [AppState] { apps.filter { isIncluded($0.bundleID) } }

    public var displayFingerprint: String { DisplayInfo.fingerprint(displays) }

    /// Whether the display trigger fires for `current`, and how specific the match is
    /// (higher wins when several workspaces match). `nil` when it doesn't match.
    public func displayMatch(_ current: [DisplayInfo]) -> Int? {
        if let displayRule {
            return displayRule.matches(current) ? displayRule.specificity : nil
        }
        // Saved before rules existed: exactly the saved displays.
        return displayFingerprint == DisplayInfo.fingerprint(current) ? displays.count * 2 : nil
    }

    /// Identifies when the display trigger fires, to keep one workspace per situation.
    public var displayTriggerKey: String { displayRule?.key ?? "legacy:" + displayFingerprint }
    /// Saved with at least one external monitor connected.
    public var hasExternalDisplay: Bool { displays.contains { $0.isBuiltIn == false } }
    /// The external monitors' names, e.g. "Studio Display + DELL U2723QE".
    public var externalDisplayNames: String {
        displays.filter { $0.isBuiltIn == false }.map(\.name).joined(separator: " + ")
    }
    public var windowCount: Int { includedApps.reduce(0) { $0 + $1.windows.count } }
    public var tabCount: Int { includedApps.reduce(0) { $0 + ($1.browserWindows ?? []).reduce(0) { $0 + $1.tabs.count } } }

    /// This workspace without browser tabs: browsers are then restored like any other app,
    /// by launching them and moving their windows, without reopening pages.
    public func withoutTabs() -> Workspace {
        var copy = self
        for index in copy.apps.indices { copy.apps[index].browserWindows = nil }
        return copy
    }
}

public enum RestoreMode: String, Codable, Sendable, CaseIterable {
    /// Launch missing apps, reopen browser tabs, and move every window back.
    case full
    /// Only move windows of apps that are already running.
    case layoutOnly
    /// Only launch apps that are not running; leave windows alone.
    case appsOnly
}

extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }

    func distance(to point: CGPoint) -> CGFloat {
        let dx = max(minX - point.x, 0, point.x - maxX)
        let dy = max(minY - point.y, 0, point.y - maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
