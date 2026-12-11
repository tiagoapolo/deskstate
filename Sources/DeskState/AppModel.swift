import AppKit
import DeskStateCore
import Observation
import OSLog
import ServiceManagement

/// App state and every user-facing action. The UI, hotkeys, URL scheme and triggers all go through here.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    /// When workspaces kept up to date are saved. Each can be switched off in Settings.
    enum AutoUpdateMoment: String, CaseIterable {
        case displayDisconnected, lockOrSleep, logOut

        init(_ reason: AutoUpdate.Reason) {
            switch reason {
            case .displayDisconnected: self = .displayDisconnected
            case .locked, .sleep: self = .lockOrSleep
            case .powerOff: self = .logOut
            }
        }

        var defaultsKey: String { "autoUpdate." + rawValue }
    }

    struct Status: Equatable {
        var text: String
        var isError = false
        var id = UUID()
    }

    private(set) var workspaces: [Workspace] = []
    private(set) var isTrusted = AXAccess.isTrusted
    private(set) var restoringID: UUID?
    private(set) var canUndo = false
    private(set) var displayCount = 1
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var status: Status?
    private(set) var autoUpdateMoments = Set(AutoUpdateMoment.allCases.filter {
        UserDefaults.standard.object(forKey: $0.defaultsKey) as? Bool ?? true
    })
    /// Each workspace as it was before its last automatic update, to undo it.
    private(set) var autoUpdateBackups: [UUID: AutoUpdateBackup] = [:]

    var isRestoring: Bool { restoringID != nil }

    @ObservationIgnored private let store = WorkspaceStore()
    @ObservationIgnored private let browsers: BrowserBridge
    @ObservationIgnored private let capture: WindowCapture
    @ObservationIgnored private let engine: RestoreEngine
    @ObservationIgnored private let triggers = TriggerMonitor()
    @ObservationIgnored private let snapshotter: LayoutSnapshotter
    @ObservationIgnored private var lastRestoredID: UUID?
    @ObservationIgnored private var undoSnapshot: Workspace?
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private var trustTask: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "io.github.deskstate", category: "app")

    private init() {
        browsers = BrowserBridge()
        capture = WindowCapture(browsers: browsers)
        engine = RestoreEngine(browsers: browsers)
        snapshotter = LayoutSnapshotter(capture: capture)
    }

    func start() {
        do {
            workspaces = try store.load()
        } catch {
            log.error("Could not load workspaces: \(error, privacy: .public)")
            show("Couldn’t read saved workspaces", isError: true)
        }
        do {
            let backups = try store.loadBackups()
            autoUpdateBackups = Dictionary(backups.map { ($0.workspace.id, $0) }) { _, latest in latest }
        } catch {
            log.error("Could not load auto-update backups: \(error, privacy: .public)")
        }
        displayCount = Displays.current().count
        registerHotKeys()
        triggers.start(TriggerMonitor.Handlers(
            restore: { [weak self] fired in self?.handleTriggers(fired) },
            save: { [weak self] reason, before in self?.autoUpdate(reason, before: before) },
            displaysWillChange: { [weak self] in self?.snapshotter.displaysWillChange() }
        ))
        updateSnapshotter()
        if !isTrusted { watchTrust() }
    }

    // MARK: Permissions

    func requestAccessibility() {
        AXAccess.promptForTrust()
        AXAccess.openSettings()
        watchTrust()
    }

    private func requireTrust() -> Bool {
        if AXAccess.isTrusted { return true }
        AXAccess.promptForTrust()
        watchTrust()
        show("Allow DeskState in Accessibility settings first", isError: true)
        return false
    }

    private func watchTrust() {
        guard trustTask == nil else { return }
        trustTask = Task {
            while !AXAccess.isTrusted {
                try? await Task.sleep(for: .seconds(1.5))
            }
            isTrusted = true
            trustTask = nil
        }
    }

    // MARK: Saving

    func workspace(named name: String) -> Workspace? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return workspaces.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    var suggestedName: String {
        var n = workspaces.count + 1
        while workspace(named: "Workspace \(n)") != nil { n += 1 }
        return "Workspace \(n)"
    }

    /// What's on screen now (apps, windows, tabs), for the save page to choose apps from.
    func captureCurrentLayout() -> Workspace? {
        guard requireTrust() else { return nil }
        return capture.captureWorkspace(named: "", includeTabs: true)
    }

    /// Saves `captured` without the `excluded` apps and returns the workspace's id.
    ///
    /// With `replacingID` it updates that workspace (and may rename it). Without, it replaces
    /// a workspace of the same name, keeping its id and triggers, or adds a new one.
    /// `restoreOnDisplayChange` sets the display trigger; `nil` keeps the workspace's current one.
    @discardableResult
    func save(
        _ captured: Workspace,
        named rawName: String,
        excluding excluded: Set<String>,
        replacing replacingID: UUID? = nil,
        restoreOnDisplayChange: Bool? = nil
    ) -> UUID? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }

        let sameName = workspace(named: name)
        if let replacingID, let sameName, sameName.id != replacingID {
            show("A workspace named “\(name)” already exists", isError: true)
            return nil
        }
        let old = replacingID.flatMap { id in workspaces.first { $0.id == id } } ?? sameName

        var workspace = captured.excluding(excluded, previouslyExcluded: old?.excludedBundleIDs ?? [])
        workspace.name = name
        guard !workspace.includedApps.isEmpty else {
            show("Choose at least one app", isError: true)
            return nil
        }

        if let old {
            workspace.id = old.id
            workspace.createdAt = old.createdAt
            workspace.restoreOnWake = old.restoreOnWake
            workspace.restoreOnDisplayChange = old.restoreOnDisplayChange
            workspace.displayRule = old.displayRule
            workspace.keepUpToDate = old.keepUpToDate
        }
        // A new rule records the monitors and lid exactly as they are now; an edited one is kept.
        if workspace.displayRule == nil, captured.hasExternalDisplay {
            workspace.displayRule = suggestedDisplayRule(for: captured)
        }
        if let restoreOnDisplayChange { workspace.restoreOnDisplayChange = restoreOnDisplayChange }

        if let old, let index = workspaces.firstIndex(where: { $0.id == old.id }) {
            workspaces[index] = workspace
        } else {
            workspaces.append(workspace)
        }
        let released = workspace.restoreOnDisplayChange ? releaseDisplayTrigger(keeping: workspace.id) : []
        persist()
        // Undoing an automatic update now would throw away this save.
        dropAutoUpdateBackup(workspace.id)

        var detail = "\(Workspace.plural(workspace.includedApps.count, "app")), \(Workspace.plural(workspace.windowCount, "window"))"
        if workspace.tabCount > 0 { detail += ", \(Workspace.plural(workspace.tabCount, "tab"))" }
        show("Saved “\(name)”: \(detail)" + (released.isEmpty ? "" : ". " + Self.releasedNote(released)))
        return workspace.id
    }

    /// The display rule a capture gets: its monitors and lid as they are, unless updating a
    /// workspace whose rule was already set.
    func suggestedDisplayRule(for captured: Workspace, existing: Workspace? = nil) -> DisplayRule {
        existing?.displayRule ?? DisplayRule.current(captured.displays, isLaptop: Hardware.isLaptop)
    }

    /// Another workspace whose display trigger fires in exactly the same situation as `rule`.
    func displayTriggerOwner(for rule: DisplayRule, excluding id: UUID?) -> Workspace? {
        workspaces.first { $0.id != id && $0.restoreOnDisplayChange && $0.displayTriggerKey == rule.key }
    }

    /// Two workspaces with identical rules would both claim the same moment, so only one keeps
    /// it. Turns the trigger off for the others and returns their names.
    private func releaseDisplayTrigger(keeping id: UUID) -> [String] {
        guard let key = workspaces.first(where: { $0.id == id })?.displayTriggerKey else { return [] }
        var released: [String] = []
        for index in workspaces.indices
        where workspaces[index].id != id && workspaces[index].restoreOnDisplayChange
            && workspaces[index].displayTriggerKey == key {
            workspaces[index].restoreOnDisplayChange = false
            released.append(workspaces[index].name)
        }
        return released
    }

    /// Changes which monitors and lid state trigger a workspace.
    func setDisplayRule(_ id: UUID, _ rule: DisplayRule) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        if workspaces[index].restoreOnDisplayChange, rule.monitors.isEmpty {
            show("Keep at least one monitor, or turn the rule off", isError: true)
            return
        }
        workspaces[index].displayRule = rule
        workspaces[index].updatedAt = Date()
        let released = workspaces[index].restoreOnDisplayChange ? releaseDisplayTrigger(keeping: id) : []
        persist()
        if !released.isEmpty { show(Self.releasedNote(released)) }
    }

    private static func releasedNote(_ names: [String]) -> String {
        guard !names.isEmpty else { return "" }
        return names.map { "“\($0)”" }.joined(separator: ", ") + " had the same display rule and was turned off"
    }

    /// Captures and saves in one step (deskstate://save links), keeping earlier app exclusions.
    @discardableResult
    func saveWorkspace(named rawName: String) -> Bool {
        guard let captured = captureCurrentLayout() else { return false }
        let excluded = workspace(named: rawName)?.excludedBundleIDs ?? []
        return save(captured, named: rawName, excluding: excluded) != nil
    }

    func rename(_ id: UUID, to rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        if let other = workspace(named: name), other.id != id {
            show("A workspace named “\(name)” already exists", isError: true)
            return
        }
        workspaces[index].name = name
        workspaces[index].updatedAt = Date()
        persist()
    }

    func delete(_ id: UUID) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        workspaces.remove(at: index)
        persist()
        dropAutoUpdateBackup(id)
    }

    func move(_ id: UUID, by offset: Int) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard workspaces.indices.contains(target) else { return }
        workspaces.swapAt(index, target)
        persist()
    }

    func setRestoreOnWake(_ id: UUID, _ on: Bool) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        workspaces[index].restoreOnWake = on
        persist()
    }

    func setRestoreOnDisplayChange(_ id: UUID, _ on: Bool) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        if on, workspaces[index].displayRule?.monitors.isEmpty ?? true {
            // No monitors chosen yet: start from what's connected now.
            let current = DisplayRule.current(Displays.current(), isLaptop: Hardware.isLaptop)
            if !current.monitors.isEmpty {
                workspaces[index].displayRule = current
            } else if workspaces[index].displayRule != nil {
                show("Connect an external monitor to choose it here", isError: true)
                return
            }
            // Otherwise a workspace without a rule matches exactly the displays it was saved with.
        }
        workspaces[index].restoreOnDisplayChange = on
        let released = on ? releaseDisplayTrigger(keeping: id) : []
        persist()
        if !released.isEmpty { show(Self.releasedNote(released)) }
    }

    /// Includes or leaves out one saved app. The last included app can't be switched off.
    func setApp(_ bundleID: String, included: Bool, in id: UUID) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        var workspace = workspaces[index]
        workspace.setIncluded(bundleID, included)
        guard !workspace.includedApps.isEmpty else {
            show("A workspace needs at least one app", isError: true)
            return
        }
        workspace.updatedAt = Date()
        workspaces[index] = workspace
        persist()
    }

    /// Includes every saved app.
    func includeAllApps(in id: UUID) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        for app in workspaces[index].apps {
            workspaces[index].setIncluded(app.bundleID, true)
        }
        workspaces[index].updatedAt = Date()
        persist()
    }

    func copyRestoreLink(_ id: UUID) {
        guard let workspace = workspaces.first(where: { $0.id == id }) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(URLCommand.restoreLink(for: workspace).absoluteString, forType: .string)
        show("Copied restore link for “\(workspace.name)”")
    }

    // MARK: Restoring

    func restore(_ id: UUID, mode: RestoreMode = .full) {
        guard let workspace = workspaces.first(where: { $0.id == id }) else { return }
        run(workspace, mode: mode, takeSnapshot: true)
    }

    func undoLastRestore() {
        guard let snapshot = undoSnapshot else { return }
        undoSnapshot = nil
        canUndo = false
        run(snapshot, mode: .layoutOnly, takeSnapshot: false, message: "Undid last restore")
    }

    private func run(_ workspace: Workspace, mode: RestoreMode, takeSnapshot: Bool, message: String? = nil) {
        guard restoringID == nil, requireTrust() else { return }
        if takeSnapshot {
            undoSnapshot = capture.captureWorkspace(named: "Before \(workspace.name)", includeTabs: false)
            lastRestoredID = workspace.id
        }
        restoringID = workspace.id
        snapshotter.pause()
        Task {
            let report = await engine.restore(workspace, mode: mode)
            restoringID = nil
            snapshotter.resume()
            canUndo = undoSnapshot != nil
            show(message ?? report.summary(for: workspace.name, mode: mode), isError: !report.failedApps.isEmpty)
        }
    }

    private func handleTriggers(_ fired: Set<TriggerMonitor.Trigger>) {
        let displays = Displays.current()
        displayCount = displays.count
        guard restoringID == nil else { return }

        let fingerprint = DisplayInfo.fingerprint(displays)
        var candidates: [Workspace] = []
        if fired.contains(.displaysChanged) {
            // Every workspace whose rule matches, most specific first (more monitors, then lid).
            let matches = workspaces.compactMap { workspace -> (Workspace, Int)? in
                guard workspace.restoreOnDisplayChange, let score = workspace.displayMatch(displays) else { return nil }
                return (workspace, score)
            }
            candidates += matches.enumerated()
                .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
                .map(\.element.0)
        }
        if fired.contains(.wake) {
            let armed = workspaces.filter(\.restoreOnWake)
            candidates += armed.filter { $0.displayFingerprint == fingerprint } + armed
        }
        guard let workspace = candidates.first else { return }
        log.info("Auto-restoring \(workspace.name, privacy: .public) after \(String(describing: fired), privacy: .public)")
        // Automatic restores only move windows; they never launch apps the user may have quit on purpose.
        run(workspace, mode: .layoutOnly, takeSnapshot: true)
    }

    // MARK: Keeping workspaces up to date

    func setKeepUpToDate(_ id: UUID, _ on: Bool) {
        guard let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        workspaces[index].keepUpToDate = on ? true : nil
        persist()
    }

    func setAutoUpdate(_ moment: AutoUpdateMoment, _ on: Bool) {
        if on { autoUpdateMoments.insert(moment) } else { autoUpdateMoments.remove(moment) }
        UserDefaults.standard.set(on, forKey: moment.defaultsKey)
        updateSnapshotter()
    }

    /// Puts back the windows a workspace had before its last automatic update. Its name, triggers
    /// and chosen apps stay as they are now.
    func undoAutoUpdate(_ id: UUID) {
        guard let backup = autoUpdateBackups[id], let index = workspaces.firstIndex(where: { $0.id == id }) else { return }
        workspaces[index].apps = backup.workspace.apps
        workspaces[index].displays = backup.workspace.displays
        workspaces[index].updatedAt = Date()
        persist()
        dropAutoUpdateBackup(id)
        show("Undid the automatic update of “\(workspaces[index].name)”")
    }

    /// Runs the snapshotter only while some workspace is kept up to date.
    private func updateSnapshotter() {
        let kept = workspaces.filter(\.isKeptUpToDate)
        var isDemo = false
        #if DEBUG
        isDemo = self.isDemo
        #endif
        guard !kept.isEmpty, !autoUpdateMoments.isEmpty, !isDemo else {
            snapshotter.stop()
            return
        }
        snapshotter.readsTabs = kept.contains { BrowserBridge.savesTabs($0) }
        snapshotter.start()
    }

    private func autoUpdate(_ reason: AutoUpdate.Reason, before displays: [DisplayInfo]) {
        guard autoUpdateMoments.contains(AutoUpdateMoment(reason)), snapshotter.isRunning, restoringID == nil else { return }
        // Locking and sleep leave windows where they are, so they can be read once more. A display
        // that's gone has already taken its windows with it, and logging out closes apps: use the copy.
        let snapshot = switch reason {
        case .locked, .sleep: snapshotter.freshSnapshot(for: displays)
        case .displayDisconnected, .powerOff: snapshotter.snapshot(for: displays)
        }
        guard let snapshot else {
            log.info("No layout copy to save (\(reason.rawValue, privacy: .public))")
            return
        }
        guard let target = AutoUpdate.target(in: workspaces, for: snapshot.displays, lastRestored: lastRestoredID),
              AutoUpdate.hasContent(snapshot, for: target),
              let index = workspaces.firstIndex(where: { $0.id == target.id })
        else { return }

        let updated = AutoUpdate.merge(snapshot, into: target, includeTabs: BrowserBridge.savesTabs(target))
        guard updated != target else { return }
        workspaces[index] = updated
        persist()
        autoUpdateBackups[target.id] = AutoUpdateBackup(workspace: target, updatedAt: Date(), reason: reason)
        persistBackups()
        log.info("Auto-updated \(target.name, privacy: .public) (\(reason.rawValue, privacy: .public))")
        show("Updated “\(target.name)”, \(reason.label)")
    }

    private func dropAutoUpdateBackup(_ id: UUID) {
        guard autoUpdateBackups.removeValue(forKey: id) != nil else { return }
        persistBackups()
    }

    private func persistBackups() {
        #if DEBUG
        if isDemo { return }
        #endif
        do {
            try store.saveBackups(Array(autoUpdateBackups.values))
        } catch {
            log.error("Could not save auto-update backups: \(error, privacy: .public)")
        }
    }

    // MARK: URL scheme

    func handle(url: URL) {
        guard let command = URLCommand(url: url) else {
            show("Unknown link: \(url.absoluteString)", isError: true)
            return
        }
        switch command {
        case let .restore(target, mode):
            let match = UUID(uuidString: target).flatMap { id in workspaces.first { $0.id == id } }
                ?? workspace(named: target)
            guard let match else {
                show("No workspace named “\(target)”", isError: true)
                return
            }
            run(match, mode: mode, takeSnapshot: true)
        case let .save(name):
            saveWorkspace(named: name)
        case .undo:
            undoLastRestore()
        }
    }

    // MARK: Settings

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            show("Couldn’t change login item: \(error.localizedDescription)", isError: true)
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func revealDataFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
    }

    #if DEBUG
    /// Set by `--demo`: changes stay in memory so sample data never reaches the real file.
    @ObservationIgnored private var isDemo = false

    /// Debug builds only: sample workspaces for looking at the UI. Kept in memory, never saved.
    func loadDemoWorkspaces() {
        let laptop = DisplayInfo(uuid: "DEMO-LAPTOP", name: "Built-in Display",
                                 frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                 visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949), isMain: true, isBuiltIn: true)
        let studio = DisplayInfo(uuid: "DEMO-STUDIO", name: "Studio Display",
                                 frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
                                 visibleFrame: CGRect(x: 1512, y: 25, width: 2560, height: 1415), isMain: false, isBuiltIn: false)
        /// `frames` are fractions of the display.
        func app(_ bundleID: String, _ name: String, on display: DisplayInfo, tabs: Int = 0, _ frames: CGRect...) -> AppState {
            let frames = frames.map { frame in
                CGRect(x: display.frame.minX + frame.minX * display.frame.width, y: display.frame.minY + frame.minY * display.frame.height,
                       width: frame.width * display.frame.width, height: frame.height * display.frame.height)
            }
            return AppState(
                bundleID: bundleID, name: name,
                bundlePath: NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.path,
                windows: frames.map { WindowState(title: name, frame: $0, displayUUID: display.uuid) },
                browserWindows: tabs > 0 ? [BrowserWindow(title: name, frame: frames[0], displayUUID: display.uuid,
                                                          tabs: (0..<tabs).map { "https://example.com/\($0)" }, activeTabIndex: 0)] : nil
            )
        }
        let full = CGRect(x: 0, y: 0.03, width: 1, height: 0.97)
        let left = CGRect(x: 0, y: 0.03, width: 0.5, height: 0.97)
        let right = CGRect(x: 0.5, y: 0.03, width: 0.5, height: 0.97)
        isDemo = true
        workspaces = [
            Workspace(name: "Desk Setup", displays: [laptop, studio],
                      apps: [app("com.apple.TextEdit", "TextEdit", on: studio, left),
                             app("com.apple.Safari", "Safari", on: studio, tabs: 14, CGRect(x: 0.5, y: 0.03, width: 0.5, height: 0.6)),
                             app("com.apple.Terminal", "Terminal", on: studio, CGRect(x: 0.5, y: 0.63, width: 0.25, height: 0.37),
                                 CGRect(x: 0.75, y: 0.63, width: 0.25, height: 0.37)),
                             app("com.apple.mail", "Mail", on: laptop, full), app("com.apple.iCal", "Calendar", on: laptop, full)],
                      restoreOnDisplayChange: true,
                      displayRule: DisplayRule.current([laptop, studio], isLaptop: true)),
            Workspace(name: "Writing", displays: [laptop],
                      apps: [app("com.apple.Notes", "Notes", on: laptop, left), app("com.apple.Safari", "Safari", on: laptop, tabs: 4, right)]),
            Workspace(name: "Meetings", displays: [laptop],
                      apps: [app("com.apple.FaceTime", "FaceTime", on: laptop, CGRect(x: 0, y: 0.03, width: 0.64, height: 0.97)),
                             app("com.apple.Notes", "Notes", on: laptop, CGRect(x: 0.64, y: 0.03, width: 0.36, height: 0.5)),
                             app("com.apple.iCal", "Calendar", on: laptop, CGRect(x: 0.64, y: 0.53, width: 0.36, height: 0.47))],
                      restoreOnWake: true),
        ]
        workspaces[0].keepUpToDate = true
        autoUpdateBackups[workspaces[0].id] = AutoUpdateBackup(
            workspace: workspaces[0], updatedAt: Date().addingTimeInterval(-600), reason: .displayDisconnected)
        registerHotKeys()
        updateSnapshotter()
    }
    #endif

    // MARK: Helpers

    private func persist() {
        updateSnapshotter()
        #if DEBUG
        if isDemo {
            registerHotKeys()
            return
        }
        #endif
        do {
            try store.save(workspaces)
        } catch {
            log.error("Could not save workspaces: \(error, privacy: .public)")
            show("Couldn’t save workspaces: \(error.localizedDescription)", isError: true)
        }
        registerHotKeys()
    }

    private func registerHotKeys() {
        let hotKeys = HotKeyCenter.shared
        hotKeys.unregisterAll()
        for (workspace, keyCode) in zip(workspaces, HotKeyCenter.workspaceKeyCodes) {
            let id = workspace.id
            hotKeys.register(keyCode: keyCode, modifiers: HotKeyCenter.workspaceModifiers) { [weak self] in
                self?.restore(id)
            }
        }
    }

    private func show(_ text: String, isError: Bool = false) {
        let status = Status(text: text, isError: isError)
        self.status = status
        statusTask?.cancel()
        statusTask = Task {
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, self.status?.id == status.id else { return }
            self.status = nil
        }
    }
}
