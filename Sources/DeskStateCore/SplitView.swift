import Foundation

/// Two apps side by side in one full-screen Space (macOS Split View).
///
/// macOS offers no way to put a window into an existing Space, so a split can't be rebuilt once one
/// of its apps has left it. Restoring then places the apps side by side on the desktop instead,
/// each in its half of the display.
public enum SplitView {
    /// For each full-screen window, given the Spaces it is on, the Split View group it belongs to:
    /// the full-screen Space it shares with at least one other window. `nil` for a window alone in
    /// its Space, a window that isn't full screen (`nil` Spaces), or one on several Spaces.
    public static func groups(_ spaces: [Set<Int>?]) -> [Int?] {
        let single = spaces.map { $0?.count == 1 ? $0?.first : nil }
        var counts: [Int: Int] = [:]
        for space in single.compactMap({ $0 }) { counts[space, default: 0] += 1 }
        return single.map { space in space.flatMap { counts[$0, default: 0] > 1 ? $0 : nil } }
    }

    /// The apps in each Split View group of `workspace`, one entry per window.
    public static func members(of workspace: Workspace) -> [Int: [String]] {
        var members: [Int: [String]] = [:]
        for app in workspace.includedApps {
            for window in app.windows {
                if let group = window.splitViewGroup { members[group, default: []].append(app.bundleID) }
            }
        }
        return members.filter { $0.value.count > 1 }
    }

    /// Whether the apps on a Space (one entry per window) still hold every window of a group.
    public static func holds(_ owners: [String], members: [String]) -> Bool {
        var available = Dictionary(owners.map { ($0, 1) }, uniquingKeysWith: +)
        for bundleID in members {
            guard let count = available[bundleID], count > 0 else { return false }
            available[bundleID] = count - 1
        }
        return true
    }
}
