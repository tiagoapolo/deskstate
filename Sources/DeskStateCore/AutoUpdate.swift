import Foundation

/// Keeping workspaces up to date on their own: which workspace a snapshot of the screen belongs to,
/// and how the snapshot is folded into what was saved.
public enum AutoUpdate {
    public enum Reason: String, Codable, Sendable, CaseIterable {
        case displayDisconnected
        case locked
        case sleep
        case powerOff

        /// "display disconnected", as in "Updated “Work” · display disconnected".
        public var label: String {
            switch self {
            case .displayDisconnected: "display disconnected"
            case .locked: "Mac locked"
            case .sleep: "Mac went to sleep"
            case .powerOff: "logging out"
            }
        }
    }

    /// The workspace that a layout on `displays` belongs to, among those kept up to date: one whose
    /// display rule matches `displays`. The workspace restored last wins, then the most specific
    /// rule, then the one higher in the list. `nil` when none matches, so a layout is never saved
    /// into a workspace made for other monitors.
    public static func target(in workspaces: [Workspace], for displays: [DisplayInfo], lastRestored: UUID?) -> Workspace? {
        let matches = workspaces.enumerated().compactMap { offset, workspace -> (workspace: Workspace, score: Int, offset: Int)? in
            guard workspace.isKeptUpToDate, let score = workspace.displayMatch(displays) else { return nil }
            return (workspace, score, offset)
        }
        if let lastRestored, let match = matches.first(where: { $0.workspace.id == lastRestored }) {
            return match.workspace
        }
        return matches
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.offset < $1.offset }
            .first?.workspace
    }

    /// Whether `snapshot` is worth saving into `saved`: it shows at least one window of an app the
    /// workspace restores. An empty screen (everything quit, or not read yet) never overwrites a workspace.
    public static func hasContent(_ snapshot: Workspace, for saved: Workspace) -> Bool {
        snapshot.apps.contains { saved.isIncluded($0.bundleID) && !$0.windows.isEmpty }
    }

    /// `saved` brought up to date with `snapshot`.
    ///
    /// Apps with windows in the snapshot take their new windows. Apps that weren't running, or had
    /// no windows open, keep the windows they were saved with, so a workspace never loses an app
    /// because it happened to be closed. New apps with windows are added; apps the user left out stay
    /// left out. Tabs are saved only when `includeTabs`; when a browser's tabs couldn't be read this
    /// time, its saved tabs are kept. The name, triggers and display rule are not touched.
    public static func merge(_ snapshot: Workspace, into saved: Workspace, includeTabs: Bool, at date: Date = Date()) -> Workspace {
        var fresh: [String: AppState] = [:]
        for app in snapshot.apps where !app.windows.isEmpty && fresh[app.bundleID] == nil {
            fresh[app.bundleID] = app
        }

        var apps = saved.apps.map { old -> AppState in
            guard var new = fresh.removeValue(forKey: old.bundleID) else { return old }
            new.browserWindows = includeTabs ? (new.browserWindows ?? old.browserWindows) : nil
            return new
        }
        for app in snapshot.apps {
            guard var new = fresh.removeValue(forKey: app.bundleID) else { continue }
            if !includeTabs { new.browserWindows = nil }
            apps.append(new)
        }

        var result = saved
        result.apps = apps
        // Displays seen now, plus older ones that kept apps' windows may still point to.
        let seen = Set(snapshot.displays.map(\.uuid))
        result.displays = snapshot.displays + saved.displays.filter { !seen.contains($0.uuid) }
        if result.apps != saved.apps || result.displays != saved.displays {
            result.updatedAt = date
        }
        return result
    }

    /// Browser windows whose tabs were read earlier, moved to where the browser's windows are now.
    /// Reading tabs is slow, so it happens less often than reading window positions.
    public static func carryTabs(_ tabs: [BrowserWindow], to windows: [WindowState]) -> [BrowserWindow] {
        var result = tabs
        for pair in WindowMatcher.match(saved: tabs.map(\.title), current: windows.map(\.title)) {
            result[pair.saved].frame = windows[pair.current].frame
            result[pair.saved].displayUUID = windows[pair.current].displayUUID
        }
        return result
    }
}

/// A workspace as it was before its last automatic update, so the update can be undone.
public struct AutoUpdateBackup: Codable, Hashable, Sendable {
    public var workspace: Workspace
    public var updatedAt: Date
    public var reason: AutoUpdate.Reason

    public init(workspace: Workspace, updatedAt: Date, reason: AutoUpdate.Reason) {
        self.workspace = workspace
        self.updatedAt = updatedAt
        self.reason = reason
    }
}
