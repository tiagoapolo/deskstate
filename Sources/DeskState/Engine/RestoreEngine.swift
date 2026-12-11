import AppKit
import DeskStateCore
import OSLog

/// Puts a saved workspace back: launches apps, reopens tabs, moves windows.
@MainActor
final class RestoreEngine {
    struct Report {
        var windowsMoved = 0
        var appsLaunched = 0
        var browserWindowsOpened = 0
        var failedApps: [String] = []

        func summary(for name: String, mode: RestoreMode) -> String {
            var parts: [String] = []
            if mode != .appsOnly { parts.append("\(windowsMoved) window\(windowsMoved == 1 ? "" : "s")") }
            if appsLaunched > 0 { parts.append("\(appsLaunched) app\(appsLaunched == 1 ? "" : "s") launched") }
            if browserWindowsOpened > 0 { parts.append("\(browserWindowsOpened) browser window\(browserWindowsOpened == 1 ? "" : "s")") }
            if !failedApps.isEmpty { parts.append("couldn’t open \(failedApps.joined(separator: ", "))") }
            return "Restored “\(name)”" + (parts.isEmpty ? "" : ": " + parts.joined(separator: ", "))
        }
    }

    private let browsers: BrowserBridge
    private let log = Logger(subsystem: "io.github.deskstate", category: "restore")

    init(browsers: BrowserBridge) {
        self.browsers = browsers
    }

    func restore(_ workspace: Workspace, mode: RestoreMode) async -> Report {
        var report = Report()
        let mapper = DisplayMapper(saved: workspace.displays, current: Displays.current())
        let apps = workspace.includedApps.filter { $0.bundleID != Bundle.main.bundleIdentifier }
        let splitView = SplitView.members(of: workspace)

        // Launch everything missing at once, so slow apps start in parallel.
        var launched: Set<String> = []
        if mode != .layoutOnly {
            for app in apps where Self.running(app.bundleID) == nil {
                if launch(app) {
                    launched.insert(app.bundleID)
                    report.appsLaunched += 1
                } else {
                    report.failedApps.append(app.name)
                }
            }
        }
        guard mode != .appsOnly else { return report }

        for app in apps {
            let justLaunched = launched.contains(app.bundleID)
            let running = justLaunched ? await waitUntilLaunched(app.bundleID) : Self.running(app.bundleID)
            guard let running else { continue }

            if let saved = app.browserWindows, !saved.isEmpty,
               let result = restoreBrowser(app.bundleID, saved: saved, mapper: mapper, openMissing: mode == .full) {
                report.windowsMoved += result.moved
                report.browserWindowsOpened += result.opened
                // AppleScript can't take a window out of full screen; Split View windows go through Accessibility.
                var splitOnly = app
                splitOnly.windows = app.windows.filter { $0.splitViewGroup != nil }
                await restoreWindows(splitOnly, running: running, mapper: mapper, splitView: splitView, waitForWindows: false)
            } else {
                report.windowsMoved += await restoreWindows(app, running: running, mapper: mapper, splitView: splitView,
                                                            waitForWindows: justLaunched)
            }

            if app.isHidden {
                running.hide()
            } else if running.isHidden {
                running.unhide()
            }
        }
        log.info("\(report.summary(for: workspace.name, mode: mode), privacy: .public)")
        return report
    }

    // MARK: Apps

    private static func running(_ bundleID: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    }

    private func launch(_ app: AppState) -> Bool {
        let savedURL = app.bundlePath
            .map(URL.init(fileURLWithPath:))
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        guard let url = savedURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else {
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration, completionHandler: nil)
        return true
    }

    private func waitUntilLaunched(_ bundleID: String, timeout: Duration = .seconds(20)) async -> NSRunningApplication? {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if let app = Self.running(bundleID), app.isFinishedLaunching { return app }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return Self.running(bundleID)
    }

    // MARK: Windows

    @discardableResult
    private func restoreWindows(
        _ app: AppState,
        running: NSRunningApplication,
        mapper: DisplayMapper,
        splitView: [Int: [String]],
        waitForWindows: Bool
    ) async -> Int {
        guard !app.windows.isEmpty else { return 0 }
        let pid = running.processIdentifier
        let axApp = AXUIElement.application(pid: pid)
        // Every Space: a window on another Space is moved and resized there.
        var windows = axApp.allStandardWindows(pid: pid)

        if waitForWindows {
            // Wait until every window is back, or the count has held still for a moment.
            let deadline = ContinuousClock.now + .seconds(10)
            var stableTicks = 0
            while windows.count < app.windows.count, ContinuousClock.now < deadline,
                  windows.isEmpty || stableTicks < 4 {
                try? await Task.sleep(for: .milliseconds(400))
                let next = axApp.allStandardWindows(pid: pid)
                stableTicks = next.count == windows.count ? stableTicks + 1 : 0
                windows = next
            }
        }
        guard !windows.isEmpty else { return 0 }

        let pairs = WindowMatcher.match(saved: app.windows.map(\.title), current: windows.map(\.title))

        // Apps with "enhanced user interface" on (set by assistive tools) animate and fight frame changes.
        let enhancedUI = axApp.bool("AXEnhancedUserInterface") == true
        if enhancedUI { axApp.setBool("AXEnhancedUserInterface", false) }
        for pair in pairs {
            await apply(app.windows[pair.saved], to: windows[pair.current], mapper: mapper, splitView: splitView)
        }
        if enhancedUI { axApp.setBool("AXEnhancedUserInterface", true) }
        return pairs.count
    }

    private func apply(_ saved: WindowState, to window: AXWindow, mapper: DisplayMapper, splitView: [Int: [String]]) async {
        let target = mapper.map(saved.frame, from: saved.displayUUID)

        if let group = saved.splitViewGroup, let members = splitView[group] {
            await applySplitView(saved, members: members, to: window, target: target)
            return
        }

        if window.isFullScreen {
            let targetDisplay = mapper.targetDisplay(forSaved: saved.displayUUID)
            if saved.isFullScreen, let frame = window.frame, let targetDisplay,
               targetDisplay.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                return // Already full screen on the right display.
            }
            window.setFullScreen(false)
            try? await Task.sleep(for: .milliseconds(900)) // Let the exit animation finish.
        }
        if window.isMinimized, !saved.isMinimized {
            window.setMinimized(false)
            try? await Task.sleep(for: .milliseconds(300))
        }

        window.setFrame(target)

        if saved.isFullScreen {
            window.setFullScreen(true)
            try? await Task.sleep(for: .milliseconds(900))
        } else if saved.isMinimized, !window.isMinimized {
            window.setMinimized(true)
        }
    }

    /// A window saved in Split View. If its apps still share a full-screen Space it's left alone.
    /// Otherwise the split can't be rebuilt (macOS can't put a window into an existing Space), so
    /// the window leaves full screen and takes its half of the display, next to its partner.
    private func applySplitView(_ saved: WindowState, members: [String], to window: AXWindow, target: CGRect) async {
        if window.isFullScreen, let id = window.windowID, let spaces = SpaceWindows.spaces(of: id),
           spaces.count == 1, let space = spaces.first,
           SplitView.holds(SpaceWindows.owners(onSpace: space), members: members) {
            return
        }
        if window.isFullScreen {
            window.setFullScreen(false)
            try? await Task.sleep(for: .milliseconds(900)) // Let the exit animation finish.
        }
        if window.isMinimized {
            window.setMinimized(false)
            try? await Task.sleep(for: .milliseconds(300))
        }
        window.setFrame(target)
    }

    // MARK: Browsers

    /// Reuses open windows that already hold most of a saved window's tabs, and opens the rest.
    /// Returns `nil` when the browser can't be scripted, so the caller falls back to Accessibility.
    private func restoreBrowser(
        _ bundleID: String,
        saved: [BrowserWindow],
        mapper: DisplayMapper,
        openMissing: Bool
    ) -> (moved: Int, opened: Int)? {
        guard var available = browsers.liveWindows(bundleID: bundleID) else { return nil }
        var moved = 0
        var opened = 0

        for window in saved {
            let bounds = mapper.map(window.frame, from: window.displayUUID)
            if let index = available.firstIndex(where: {
                WindowMatcher.urlOverlap(saved: window.tabs, current: $0.urls) >= 0.5
            }) {
                let live = available.remove(at: index)
                if browsers.setBounds(bundleID: bundleID, windowID: live.id, bounds: bounds) { moved += 1 }
            } else if openMissing,
                      browsers.createWindow(bundleID: bundleID, tabs: window.tabs, activeTabIndex: window.activeTabIndex, bounds: bounds) {
                opened += 1
                moved += 1
            }
        }
        return (moved, opened)
    }
}
