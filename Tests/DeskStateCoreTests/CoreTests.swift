import CoreGraphics
@testable import DeskStateCore
import Foundation
import Testing

@Suite struct WindowMatcherTests {
    typealias Pair = WindowMatcher.Pair

    @Test func exactTitlesWinOverOrder() {
        let pairs = WindowMatcher.match(saved: ["Notes", "Inbox"], current: ["Inbox", "Notes"])
        #expect(pairs == [Pair(saved: 0, current: 1), Pair(saved: 1, current: 0)])
    }

    @Test func containedTitlesMatch() {
        let pairs = WindowMatcher.match(saved: ["main.swift — DeskState"], current: ["Untitled", "main.swift — DeskState — Edited"])
        #expect(pairs == [Pair(saved: 0, current: 1)])
    }

    @Test func leftoversPairInOrder() {
        let pairs = WindowMatcher.match(saved: ["A", "B", "C"], current: ["X", "B"])
        #expect(pairs == [Pair(saved: 0, current: 0), Pair(saved: 1, current: 1)])
    }

    @Test func emptyTitlesDoNotMatchByContainment() {
        let pairs = WindowMatcher.match(saved: ["", "Mail"], current: ["Mail", ""])
        #expect(pairs == [Pair(saved: 0, current: 1), Pair(saved: 1, current: 0)])
    }

    @Test func urlOverlap() {
        #expect(WindowMatcher.urlOverlap(saved: ["a", "b", "c", "d"], current: ["a", "b", "z"]) == 0.5)
        #expect(WindowMatcher.urlOverlap(saved: [], current: ["a"]) == 0)
    }
}

@Suite struct URLCommandTests {
    @Test func restoreByName() {
        #expect(URLCommand(url: URL(string: "deskstate://restore/Work")!) == .restore(target: "Work", mode: .full))
        #expect(URLCommand(url: URL(string: "deskstate://restore/Deep%20Work?mode=layout")!)
            == .restore(target: "Deep Work", mode: .layoutOnly))
        #expect(URLCommand(url: URL(string: "DESKSTATE://restore/Work?mode=apps")!) == .restore(target: "Work", mode: .appsOnly))
    }

    @Test func saveAndUndo() {
        #expect(URLCommand(url: URL(string: "deskstate://save/Home")!) == .save(name: "Home"))
        #expect(URLCommand(url: URL(string: "deskstate://undo")!) == .undo)
    }

    @Test func rejectsBadLinks() {
        #expect(URLCommand(url: URL(string: "deskstate://restore")!) == nil)
        #expect(URLCommand(url: URL(string: "deskstate://explode/now")!) == nil)
        #expect(URLCommand(url: URL(string: "https://restore/Work")!) == nil)
    }

    @Test func restoreLinkRoundTrips() {
        let workspace = Workspace(name: "Work", displays: [], apps: [])
        let command = URLCommand(url: URLCommand.restoreLink(for: workspace))
        #expect(command == .restore(target: workspace.id.uuidString, mode: .full))
    }
}

@Suite struct WorkspaceExclusionTests {
    private func workspace(_ bundleIDs: [String]) -> Workspace {
        Workspace(name: "W", displays: [], apps: bundleIDs.map {
            AppState(bundleID: $0, name: $0, bundlePath: nil, windows: [])
        })
    }

    @Test func excludedAppsAreKeptButNotRestored() {
        let result = workspace(["a", "b", "c"]).excluding(["b"])
        #expect(result.apps.map(\.bundleID) == ["a", "b", "c"])
        #expect(result.includedApps.map(\.bundleID) == ["a", "c"])
        #expect(result.excludedBundleIDs == ["b"])
    }

    @Test func keepsEarlierExclusionsOfAppsNotRunningNow() {
        // "old" was excluded before and isn't running; "a" was excluded before but is now included again.
        let result = workspace(["a", "b"]).excluding([], previouslyExcluded: ["old", "a"])
        #expect(result.includedApps.map(\.bundleID) == ["a", "b"])
        #expect(result.excludedBundleIDs == ["old"])
    }

    @Test func togglingAnAppBackOn() {
        var result = workspace(["a", "b"])
        result.setIncluded("b", false)
        #expect(result.includedApps.map(\.bundleID) == ["a"])
        result.setIncluded("b", true)
        #expect(result.includedApps.map(\.bundleID) == ["a", "b"])
        #expect(result.excludedBundleIDs == nil)
    }

    @Test func noExclusionsMeansNil() {
        #expect(workspace(["a"]).excluding([]).excludedBundleIDs == nil)
    }
}

@Suite struct DisplayInfoTests {
    @Test func decodesFilesWrittenBeforeIsBuiltInExisted() throws {
        let json = #"{"uuid":"A","name":"Built-in","frame":[[0,0],[10,10]],"visibleFrame":[[0,1],[10,9]],"isMain":true}"#
        let display = try JSONDecoder().decode(DisplayInfo.self, from: Data(json.utf8))
        #expect(display.isBuiltIn == nil)
    }

    @Test func externalDisplays() {
        let builtIn = DisplayInfo(uuid: "A", name: "Built-in", frame: .zero, visibleFrame: .zero, isMain: true, isBuiltIn: true)
        let studio = DisplayInfo(uuid: "B", name: "Studio Display", frame: .zero, visibleFrame: .zero, isMain: false, isBuiltIn: false)
        #expect(!Workspace(name: "Laptop", displays: [builtIn], apps: []).hasExternalDisplay)
        let desk = Workspace(name: "Desk", displays: [builtIn, studio], apps: [])
        #expect(desk.hasExternalDisplay)
        #expect(desk.externalDisplayNames == "Studio Display")
    }
}

@Suite struct WorkspaceStoreTests {
    @Test func roundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WorkspaceStore(directory: directory)

        #expect(try store.load().isEmpty)

        let workspace = Workspace(
            name: "Work",
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            displays: [DisplayInfo(uuid: "D", name: "Built-in", frame: CGRect(x: 0, y: 0, width: 100, height: 100),
                                   visibleFrame: CGRect(x: 0, y: 10, width: 100, height: 90), isMain: true)],
            apps: [AppState(
                bundleID: "com.apple.Safari", name: "Safari", bundlePath: "/Applications/Safari.app",
                windows: [WindowState(title: "Home", frame: CGRect(x: 1, y: 2, width: 3, height: 4), displayUUID: "D")],
                browserWindows: [BrowserWindow(title: "Home", frame: .zero, displayUUID: "D", tabs: ["https://example.com"], activeTabIndex: 0)]
            )],
            restoreOnWake: true
        )
        try store.save([workspace])
        #expect(try store.load() == [workspace])
    }
}

@Suite struct WithoutTabsTests {
    @Test func dropsTabsButKeepsWindows() {
        let window = WindowState(title: "Safari", frame: .zero, displayUUID: nil)
        let browser = AppState(bundleID: "com.apple.Safari", name: "Safari", bundlePath: nil, windows: [window],
                               browserWindows: [BrowserWindow(title: "Safari", frame: .zero, displayUUID: nil,
                                                              tabs: ["https://a", "https://b"], activeTabIndex: 0)])
        let workspace = Workspace(name: "Work", displays: [], apps: [browser])
        #expect(workspace.tabCount == 2)

        let stripped = workspace.withoutTabs()
        #expect(stripped.tabCount == 0)
        #expect(stripped.apps[0].browserWindows == nil)
        #expect(stripped.windowCount == 1)
    }
}
