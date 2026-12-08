import CoreGraphics
@testable import DeskStateCore
import Foundation
import Testing

@Suite struct SplitViewTests {
    @Test func windowsSharingAFullScreenSpaceAreGrouped() {
        // Two windows in Space 7, one alone in Space 9, one not full screen.
        let groups = SplitView.groups([[7], nil, [9], [7]])
        #expect(groups == [7, nil, nil, 7])
    }

    @Test func windowsOnSeveralSpacesAreNotGrouped() {
        #expect(SplitView.groups([[7, 8], [7]]) == [nil, nil])
        #expect(SplitView.groups([[], []]) == [nil, nil])
    }

    @Test func membersComeFromIncludedAppsOnly() {
        func app(_ id: String, group: Int?) -> AppState {
            AppState(bundleID: id, name: id, bundlePath: nil,
                     windows: [WindowState(title: id, frame: .zero, displayUUID: nil, isFullScreen: group != nil, splitViewGroup: group)])
        }
        var workspace = Workspace(name: "Split", displays: [], apps: [
            app("notes", group: 7), app("safari", group: 7), app("mail", group: 3), app("music", group: 3), app("xcode", group: nil),
        ])
        workspace.setIncluded("music", false)
        // Group 3 lost its partner to the exclusion, so it no longer counts as a split.
        #expect(SplitView.members(of: workspace) == [7: ["notes", "safari"]])
    }

    @Test func aSpaceHoldsTheGroupWhenEveryWindowIsThere() {
        #expect(SplitView.holds(["notes", "safari"], members: ["notes", "safari"]))
        #expect(SplitView.holds(["safari", "notes", "notes"], members: ["notes", "safari"]))
        #expect(!SplitView.holds(["notes"], members: ["notes", "safari"]))
        // Two windows of one app need two windows on the Space.
        #expect(!SplitView.holds(["notes"], members: ["notes", "notes"]))
        #expect(SplitView.holds(["notes", "notes"], members: ["notes", "notes"]))
    }

    @Test func decodesWindowsSavedBeforeSplitViewGroupsExisted() throws {
        let json = #"{"title":"A","frame":[[0,0],[10,10]],"isMinimized":false,"isFullScreen":true}"#
        let window = try JSONDecoder().decode(WindowState.self, from: Data(json.utf8))
        #expect(window.splitViewGroup == nil)
        #expect(window.isFullScreen)
    }
}
