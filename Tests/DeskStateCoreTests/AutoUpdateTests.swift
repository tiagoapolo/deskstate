import CoreGraphics
@testable import DeskStateCore
import Foundation
import Testing

@Suite struct AutoUpdateTests {
    private let laptop = DisplayInfo(uuid: "LAPTOP", name: "Built-in", frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                     visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949), isMain: true, isBuiltIn: true)
    private let studio = DisplayInfo(uuid: "STUDIO", name: "Studio Display", frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
                                     visibleFrame: CGRect(x: 1512, y: 25, width: 2560, height: 1415), isMain: false, isBuiltIn: false)

    private func app(_ id: String, _ titles: [String], x: CGFloat = 0, tabs: [String]? = nil) -> AppState {
        AppState(
            bundleID: id, name: id, bundlePath: nil,
            windows: titles.map { WindowState(title: $0, frame: CGRect(x: x, y: 0, width: 100, height: 100), displayUUID: "LAPTOP") },
            browserWindows: tabs.map { [BrowserWindow(title: titles.first ?? "", frame: .zero, displayUUID: nil, tabs: $0, activeTabIndex: 0)] }
        )
    }

    private func desk(kept: Bool = true) -> Workspace {
        Workspace(name: "Desk", displays: [laptop, studio], apps: [app("xcode", ["Main"])],
                  displayRule: DisplayRule.current([laptop, studio], isLaptop: true), keepUpToDate: kept ? true : nil)
    }

    private func laptopOnly() -> Workspace {
        Workspace(name: "Laptop", displays: [laptop], apps: [app("notes", ["Notes"])], keepUpToDate: true)
    }

    // MARK: Target

    @Test func picksTheWorkspaceMadeForTheseDisplays() {
        let workspaces = [laptopOnly(), desk()]
        #expect(AutoUpdate.target(in: workspaces, for: [laptop, studio], lastRestored: nil)?.name == "Desk")
        #expect(AutoUpdate.target(in: workspaces, for: [laptop], lastRestored: nil)?.name == "Laptop")
    }

    @Test func ignoresWorkspacesNotKeptUpToDate() {
        #expect(AutoUpdate.target(in: [desk(kept: false)], for: [laptop, studio], lastRestored: nil) == nil)
    }

    @Test func neverSavesIntoAWorkspaceForOtherDisplays() {
        #expect(AutoUpdate.target(in: [desk()], for: [laptop], lastRestored: nil) == nil)
    }

    @Test func prefersTheWorkspaceRestoredLast() {
        var other = desk()
        other.id = UUID()
        other.name = "Desk 2"
        let workspaces = [desk(), other]
        #expect(AutoUpdate.target(in: workspaces, for: [laptop, studio], lastRestored: nil)?.name == "Desk")
        #expect(AutoUpdate.target(in: workspaces, for: [laptop, studio], lastRestored: other.id)?.name == "Desk 2")
    }

    // MARK: Content

    @Test func anEmptyScreenIsNotWorthSaving() {
        let saved = desk()
        let empty = Workspace(name: "", displays: [laptop, studio], apps: [app("xcode", [])])
        #expect(!AutoUpdate.hasContent(empty, for: saved))

        var excludedOnly = saved
        excludedOnly.setIncluded("slack", false)
        let slack = Workspace(name: "", displays: [laptop, studio], apps: [app("slack", ["General"])])
        #expect(!AutoUpdate.hasContent(slack, for: excludedOnly))
        #expect(AutoUpdate.hasContent(Workspace(name: "", displays: [], apps: [app("xcode", ["Main"])]), for: saved))
    }

    // MARK: Merge

    @Test func updatesRunningAppsAndKeepsClosedOnes() {
        let saved = Workspace(name: "Desk", displays: [laptop], apps: [app("xcode", ["Main"]), app("slack", ["General"])],
                              restoreOnWake: true, keepUpToDate: true)
        let snapshot = Workspace(name: "", displays: [laptop], apps: [app("xcode", ["Main"], x: 500), app("mail", ["Inbox"]), app("music", [])])

        let merged = AutoUpdate.merge(snapshot, into: saved, includeTabs: true)
        #expect(merged.apps.map(\.bundleID) == ["xcode", "slack", "mail"])
        #expect(merged.apps[0].windows[0].frame.minX == 500)
        #expect(merged.apps[1] == saved.apps[1])
        #expect(merged.name == "Desk" && merged.restoreOnWake && merged.isKeptUpToDate)
    }

    @Test func appsWithNoWindowsKeepTheirSavedOnes() {
        let saved = Workspace(name: "Desk", displays: [laptop], apps: [app("xcode", ["Main"])])
        let snapshot = Workspace(name: "", displays: [laptop], apps: [app("xcode", [])])
        #expect(AutoUpdate.merge(snapshot, into: saved, includeTabs: true).apps == saved.apps)
    }

    @Test func keepsSavedTabsWhenTheyCouldNotBeRead() {
        let saved = Workspace(name: "Desk", displays: [laptop], apps: [app("safari", ["Docs"], tabs: ["https://a"])])
        let unread = Workspace(name: "", displays: [laptop], apps: [app("safari", ["Docs"], x: 300)])
        let merged = AutoUpdate.merge(unread, into: saved, includeTabs: true)
        #expect(merged.apps[0].browserWindows?.first?.tabs == ["https://a"])
        #expect(merged.apps[0].windows[0].frame.minX == 300)

        let read = Workspace(name: "", displays: [laptop], apps: [app("safari", ["Docs"], tabs: ["https://b"])])
        #expect(AutoUpdate.merge(read, into: saved, includeTabs: true).apps[0].browserWindows?.first?.tabs == ["https://b"])
        #expect(AutoUpdate.merge(read, into: saved, includeTabs: false).apps[0].browserWindows == nil)
    }

    @Test func keepsDisplaysOldWindowsPointTo() {
        let saved = Workspace(name: "Desk", displays: [laptop, studio], apps: [app("xcode", ["Main"])])
        var moved = laptop
        moved.frame.origin.x = 10
        let snapshot = Workspace(name: "", displays: [moved], apps: [app("xcode", ["Main"])])
        let merged = AutoUpdate.merge(snapshot, into: saved, includeTabs: true)
        #expect(merged.displays.map(\.uuid) == ["LAPTOP", "STUDIO"])
        #expect(merged.displays[0].frame.minX == 10)
    }

    @Test func nothingNewLeavesTheWorkspaceUnchanged() {
        let saved = desk()
        let snapshot = Workspace(name: "", displays: saved.displays, apps: saved.apps)
        #expect(AutoUpdate.merge(snapshot, into: saved, includeTabs: true) == saved)
    }

    @Test func carriedTabsFollowTheirWindows() {
        let tabs = [BrowserWindow(title: "Docs", frame: .zero, displayUUID: nil, tabs: ["https://a"], activeTabIndex: 0)]
        let windows = [WindowState(title: "Other", frame: CGRect(x: 1, y: 1, width: 1, height: 1), displayUUID: "A"),
                       WindowState(title: "Docs", frame: CGRect(x: 9, y: 9, width: 9, height: 9), displayUUID: "B")]
        let carried = AutoUpdate.carryTabs(tabs, to: windows)
        #expect(carried[0].frame == windows[1].frame)
        #expect(carried[0].displayUUID == "B")
        #expect(carried[0].tabs == ["https://a"])
    }

    // MARK: Storage

    @Test func decodesWorkspacesSavedBeforeKeepUpToDateExisted() throws {
        let saved = Workspace(name: "Old", displays: [], apps: [])
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as! [String: Any]
        json.removeValue(forKey: "keepUpToDate")
        let decoded = try JSONDecoder().decode(Workspace.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(!decoded.isKeptUpToDate)
    }

    @Test func backupsRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WorkspaceStore(directory: directory)
        #expect(try store.loadBackups().isEmpty)

        var workspace = desk()
        // The file keeps whole seconds.
        workspace.createdAt = Date(timeIntervalSince1970: 999_000)
        workspace.updatedAt = workspace.createdAt
        let backup = AutoUpdateBackup(workspace: workspace, updatedAt: Date(timeIntervalSince1970: 1_000_000), reason: .displayDisconnected)
        try store.saveBackups([backup])
        #expect(try store.loadBackups() == [backup])
    }
}
