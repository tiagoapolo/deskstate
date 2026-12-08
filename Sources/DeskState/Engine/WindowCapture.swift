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

        let apps: [AppState] = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier,
                  bundleID != ownBundleID
            else { return nil }

            let windows = AXUIElement.application(pid: app.processIdentifier)
                .allStandardWindows(pid: app.processIdentifier)
                .compactMap { window -> WindowState? in
                    guard let frame = window.frame else { return nil }
                    return WindowState(
                        title: window.title,
                        frame: frame,
                        displayUUID: DisplayInfo.bestMatch(for: frame, in: displays)?.uuid,
                        isMinimized: window.isMinimized,
                        isFullScreen: window.isFullScreen
                    )
                }

            let browserWindows = BrowserBridge.isSupported(bundleID) && readsTabs(bundleID)
                ? browsers.captureWindows(bundleID: bundleID, displays: displays)
                : nil

            return AppState(
                bundleID: bundleID,
                name: app.localizedName ?? bundleID,
                bundlePath: app.bundleURL?.path,
                isHidden: app.isHidden,
                windows: windows,
                browserWindows: browserWindows
            )
        }

        return Workspace(name: name, displays: displays, apps: apps)
    }
}
