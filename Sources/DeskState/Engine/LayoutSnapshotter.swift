import AppKit
import DeskStateCore
import OSLog

/// Keeps a recent copy of the layout, so it can be saved when a display disconnects or the user
/// logs out. By then it's too late to read it: macOS has already moved the windows off the missing
/// display, and apps are quitting.
///
/// One copy is kept per set of displays, and only once the displays have stayed the same for a few
/// seconds, so a copy never holds windows that macOS is in the middle of moving. Window positions
/// are read shortly after apps are switched, launched or quit (at most every few seconds, since
/// finding windows on other Spaces takes a moment), and every minute. Tabs are slower to
/// read (AppleScript), so they are read every few minutes and moved along with their windows in between.
@MainActor
final class LayoutSnapshotter {
    private struct Snapshot {
        var workspace: Workspace
        var takenAt: Date
    }

    private static let refreshInterval: Duration = .seconds(60)
    private static let minimumGap: TimeInterval = 10
    private static let tabsInterval: TimeInterval = 120
    private static let settleTime: TimeInterval = 5

    private let capture: WindowCapture
    private let log = Logger(subsystem: "io.github.deskstate", category: "snapshot")

    private var snapshots: [String: Snapshot] = [:]
    private var lastTabs: [String: [BrowserWindow]] = [:]
    private var tabsReadAt = Date.distantPast
    private var refreshedAt = Date.distantPast
    private var fingerprint = ""
    private var displaysStableSince = Date()
    private var pausedUntil = Date.distantPast
    private var isPaused = false
    private var timer: Task<Void, Never>?
    private var pendingRefresh: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    /// Whether to read browser tabs. Only browsers DeskState is already allowed to control are
    /// asked, so reading never brings up an Automation prompt out of the blue.
    var readsTabs = false

    init(capture: WindowCapture) {
        self.capture = capture
    }

    var isRunning: Bool { timer != nil }

    func start() {
        guard timer == nil else { return }
        // Launched with the displays as they are; no need to wait for them to settle.
        fingerprint = DisplayInfo.fingerprint(Displays.current())
        displaysStableSince = Date().addingTimeInterval(-Self.settleTime)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleRefresh() }
            })
        }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                self?.refresh()
                try? await Task.sleep(for: Self.refreshInterval)
            }
        }
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach(center.removeObserver)
        observers.removeAll()
        timer?.cancel()
        timer = nil
        pendingRefresh?.cancel()
        pendingRefresh = nil
        snapshots.removeAll()
        lastTabs.removeAll()
        tabsReadAt = .distantPast
    }

    // MARK: Pausing

    /// macOS is about to rearrange displays: hold the copies as they are until things settle.
    func displaysWillChange() {
        pausedUntil = max(pausedUntil, Date().addingTimeInterval(Self.settleTime))
    }

    /// While DeskState moves windows itself, nothing is read.
    func pause() { isPaused = true }

    func resume() {
        isPaused = false
        pausedUntil = max(pausedUntil, Date().addingTimeInterval(2))
    }

    // MARK: Reading

    /// The copy taken while `displays` were connected, as it was before anything changed.
    func snapshot(for displays: [DisplayInfo]) -> Workspace? {
        snapshots[DisplayInfo.fingerprint(displays)]?.workspace
    }

    /// Reads window positions now, if it's safe to, and returns the copy for `displays`.
    /// Tabs come from the last time they were read.
    func freshSnapshot(for displays: [DisplayInfo]) -> Workspace? {
        refresh(readTabs: false)
        return snapshot(for: displays)
    }

    private func scheduleRefresh() {
        guard pendingRefresh == nil else { return }
        let wait = max(1.5, Self.minimumGap - Date().timeIntervalSince(refreshedAt))
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.pendingRefresh = nil
            self?.refresh()
        }
    }

    /// `readTabs`: `nil` reads them when they're due.
    private func refresh(readTabs: Bool? = nil) {
        let now = Date()
        guard timer != nil, !isPaused, now >= pausedUntil, AXAccess.isTrusted else { return }

        let displays = Displays.current()
        let current = DisplayInfo.fingerprint(displays)
        if current != fingerprint {
            fingerprint = current
            displaysStableSince = now
        }
        guard now.timeIntervalSince(displaysStableSince) >= Self.settleTime else { return }

        refreshedAt = now
        let tabsDue = readsTabs && (readTabs ?? (now.timeIntervalSince(tabsReadAt) >= Self.tabsInterval))
        var workspace = capture.captureWorkspace(named: "") { tabsDue && BrowserBridge.isAllowedWithoutAsking($0) }
        // Reading took a moment (AppleScript runs the run loop); if the displays changed meanwhile,
        // this copy can't be trusted.
        guard DisplayInfo.fingerprint(Displays.current()) == current, Date() >= pausedUntil, !isPaused else { return }

        if tabsDue {
            tabsReadAt = now
            for app in workspace.apps {
                if let tabs = app.browserWindows { lastTabs[app.bundleID] = tabs }
            }
        }
        if readsTabs {
            for index in workspace.apps.indices where workspace.apps[index].browserWindows == nil {
                let app = workspace.apps[index]
                guard let tabs = lastTabs[app.bundleID] else { continue }
                workspace.apps[index].browserWindows = AutoUpdate.carryTabs(tabs, to: app.windows)
            }
        }

        snapshots[current] = Snapshot(workspace: workspace, takenAt: now)
        log.debug("Snapshot of \(workspace.windowCount) windows (tabs read: \(tabsDue))")
    }
}
