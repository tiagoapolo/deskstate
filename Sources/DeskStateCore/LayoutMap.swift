import CoreGraphics

/// A drawing of a saved layout: its displays, and where each app's windows go on them.
///
/// Rectangles are in points, measured from the top-left corner of `size`.
public struct LayoutMap: Equatable, Sendable {
    public struct Screen: Equatable, Sendable, Identifiable {
        public let id: String
        public let rect: CGRect
    }

    /// One spot on a display. Windows in practically the same place share a pane, so a stack of
    /// maximized apps shows every app instead of only the one on top.
    public struct Pane: Equatable, Sendable {
        public let rect: CGRect
        public let screenID: String
        public fileprivate(set) var bundleIDs: [String]
    }

    /// The displays together, the gaps between them included.
    public let size: CGSize
    public let screens: [Screen]
    /// Largest first, so that small windows are drawn on top of big ones.
    public let panes: [Pane]

    /// Minimized windows, windows of hidden apps and windows outside every display aren't drawn.
    public init(displays: [DisplayInfo], apps: [AppState]) {
        let displays = displays.filter { $0.frame.area > 0 }
        let bounds = displays.reduce(CGRect.null) { $0.union($1.frame) }
        guard !bounds.isNull else {
            size = .zero
            screens = []
            panes = []
            return
        }

        var panes: [Pane] = []
        for app in apps where !app.isHidden {
            for window in app.windows where !window.isMinimized {
                let saved = window.displayUUID.flatMap { uuid in displays.first { $0.uuid == uuid } }
                guard let display = saved ?? DisplayInfo.bestMatch(for: window.frame, in: displays) else { continue }
                let visible = window.frame.intersection(display.frame)
                guard visible.area > 0 else { continue }

                let rect = visible.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                let tolerance = display.frame.width * 0.05
                if let index = panes.firstIndex(where: { $0.screenID == display.uuid && $0.rect.isClose(to: rect, within: tolerance) }) {
                    if !panes[index].bundleIDs.contains(app.bundleID) { panes[index].bundleIDs.append(app.bundleID) }
                } else {
                    panes.append(Pane(rect: rect, screenID: display.uuid, bundleIDs: [app.bundleID]))
                }
            }
        }

        size = bounds.size
        screens = displays.map { Screen(id: $0.uuid, rect: $0.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)) }
        self.panes = panes.enumerated()
            .sorted { ($0.element.rect.area, $1.offset) > ($1.element.rect.area, $0.offset) }
            .map(\.element)
    }

    /// How much to scale the map to fit inside `available`.
    public func scale(fitting available: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 0 }
        return max(0, min(available.width / size.width, available.height / size.height))
    }
}

extension Workspace {
    public var layoutMap: LayoutMap { LayoutMap(displays: displays, apps: includedApps) }
}

private extension CGRect {
    func isClose(to other: CGRect, within tolerance: CGFloat) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(maxX - other.maxX) <= tolerance
            && abs(minY - other.minY) <= tolerance && abs(maxY - other.maxY) <= tolerance
    }
}
