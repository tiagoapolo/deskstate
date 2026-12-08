import AppKit
import DeskStateCore

/// Reads the current arrangement of apps, windows, displays and browser tabs.
@MainActor
struct WindowCapture {
    let browsers: BrowserBridge

    func captureWorkspace(named name: String, includeTabs: Bool) -> Workspace {
        captureWorkspace(named: name) { includeTabs && BrowserBridge.isSupported($0) }
    }

    /// Reads tabs only from the browsers `readsTabs` accepts; others are captured like any app.
    func captureWorkspace(named name: String, readsTabs: (String) -> Bool) -> Workspace {
        let displays = Displays.current()
        let ownBundleID = Bundle.main.bundleIdentifier

        var apps: [AppState] = []
        // For each captured window, in order: the Spaces it is on if it is full screen.
        var fullScreenSpaces: [Set<Int>?] = []

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier,
                  bundleID != ownBundleID
            else { continue }

            var windows: [WindowState] = []
            for window in AXUIElement.application(pid: app.processIdentifier).allStandardWindows(pid: app.processIdentifier) {
                guard let frame = window.frame else { continue }
                let isFullScreen = window.isFullScreen
                windows.append(WindowState(
                    title: window.title,
                    frame: frame,
                    displayUUID: DisplayInfo.bestMatch(for: frame, in: displays)?.uuid,
                    isMinimized: window.isMinimized,
                    isFullScreen: isFullScreen
                ))
                fullScreenSpaces.append(isFullScreen ? window.windowID.flatMap(SpaceWindows.spaces(of:)) : nil)
            }

            let browserWindows = BrowserBridge.isSupported(bundleID) && readsTabs(bundleID)
                ? browsers.captureWindows(bundleID: bundleID, displays: displays)
                : nil

            apps.append(AppState(
                bundleID: bundleID,
                name: app.localizedName ?? bundleID,
                bundlePath: app.bundleURL?.path,
                isHidden: app.isHidden,
                windows: windows,
                browserWindows: browserWindows
            ))
        }

        // Full-screen windows sharing a Space are in Split View together.
        var groups = SplitView.groups(fullScreenSpaces).makeIterator()
        for appIndex in apps.indices {
            for windowIndex in apps[appIndex].windows.indices {
                apps[appIndex].windows[windowIndex].splitViewGroup = groups.next() ?? nil
            }
        }

        return Workspace(name: name, displays: displays, apps: apps)
    }
}
