import CoreGraphics
import DeskStateCore
import Testing

@Suite struct LayoutMapTests {
    /// The external display sits left of the laptop, so its coordinates are negative.
    private let laptop = DisplayInfo(uuid: "L", name: "Laptop", frame: CGRect(x: 0, y: 0, width: 1500, height: 1000),
                                     visibleFrame: .zero, isMain: true, isBuiltIn: true)
    private let external = DisplayInfo(uuid: "E", name: "External", frame: CGRect(x: -2000, y: -100, width: 2000, height: 1100),
                                       visibleFrame: .zero, isMain: false, isBuiltIn: false)

    private func app(_ id: String, hidden: Bool = false, _ windows: WindowState...) -> AppState {
        AppState(bundleID: id, name: id, bundlePath: nil, isHidden: hidden, windows: windows)
    }

    private func window(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, on uuid: String?, minimized: Bool = false) -> WindowState {
        WindowState(title: "", frame: CGRect(x: x, y: y, width: width, height: height), displayUUID: uuid, isMinimized: minimized)
    }

    @Test func movesDisplaysToTheTopLeft() {
        let map = LayoutMap(displays: [laptop, external], apps: [app("a", window(-2000, 0, 500, 500, on: "E"))])
        #expect(map.size == CGSize(width: 3500, height: 1100))
        #expect(map.screens.first { $0.id == "E" }?.rect.origin == .zero)
        #expect(map.screens.first { $0.id == "L" }?.rect.origin == CGPoint(x: 2000, y: 100))
        #expect(map.panes.map(\.rect) == [CGRect(x: 0, y: 100, width: 500, height: 500)])
    }

    @Test func clipsWindowsToTheirDisplay() {
        let map = LayoutMap(displays: [laptop], apps: [app("a", window(1400, 900, 500, 500, on: "L"))])
        #expect(map.panes.map(\.rect) == [CGRect(x: 1400, y: 900, width: 100, height: 100)])
    }

    @Test func stackedWindowsShareAPane() {
        let map = LayoutMap(displays: [laptop], apps: [
            app("a", window(0, 0, 1500, 1000, on: "L"), window(0, 10, 1500, 990, on: "L")),
            app("b", window(5, 0, 1490, 1000, on: "L")),
        ])
        #expect(map.panes.count == 1)
        #expect(map.panes.first?.bundleIDs == ["a", "b"])
    }

    @Test func smallWindowsGoOnTop() {
        let map = LayoutMap(displays: [laptop], apps: [
            app("small", window(100, 100, 200, 200, on: "L")),
            app("big", window(0, 0, 1500, 1000, on: "L")),
        ])
        #expect(map.panes.map(\.bundleIDs) == [["big"], ["small"]])
    }

    @Test func skipsWhatIsNotOnScreen() {
        let map = LayoutMap(displays: [laptop], apps: [
            app("minimized", window(0, 0, 500, 500, on: "L", minimized: true)),
            app("hidden", hidden: true, window(0, 0, 500, 500, on: "L")),
            app("away", window(9000, 9000, 500, 500, on: nil)),
        ])
        #expect(map.panes.isEmpty)
        #expect(map.screens.count == 1)
    }

    @Test func leavesOutExcludedApps() {
        var workspace = Workspace(name: "Work", displays: [laptop], apps: [
            app("a", window(0, 0, 500, 500, on: "L")), app("b", window(700, 0, 500, 500, on: "L")),
        ])
        workspace.setIncluded("b", false)
        #expect(workspace.layoutMap.panes.map(\.bundleIDs) == [["a"]])
    }

    @Test func fitsTheSpaceItIsGiven() {
        let map = LayoutMap(displays: [laptop], apps: [])
        #expect(map.scale(fitting: CGSize(width: 150, height: 1000)) == 0.1)
        #expect(map.scale(fitting: CGSize(width: 1500, height: 50)) == 0.05)
        #expect(LayoutMap(displays: [], apps: []).scale(fitting: CGSize(width: 10, height: 10)) == 0)
    }
}
