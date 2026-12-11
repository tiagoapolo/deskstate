import DeskStateCore
import SwiftUI

/// Draws a layout: the displays where they stand, and each app's icon where its windows go.
struct LayoutMapView: View {
    let map: LayoutMap
    /// Where the icons come from.
    let apps: [AppState]
    private var isBare = false

    init(_ workspace: Workspace) {
        map = workspace.layoutMap
        apps = workspace.includedApps
    }

    /// Displays with nothing on them yet: outlines show where windows would go.
    init(displays: [DisplayInfo]) {
        map = LayoutMap(displays: displays, apps: [])
        apps = []
        isBare = true
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = map.scale(fitting: geometry.size)
            let inset = CGSize(
                width: (geometry.size.width - map.size.width * scale) / 2,
                height: (geometry.size.height - map.size.height * scale) / 2
            )
            let place: (CGRect) -> CGRect = { rect in
                CGRect(x: rect.minX * scale + inset.width, y: rect.minY * scale + inset.height,
                       width: rect.width * scale, height: rect.height * scale)
            }

            ZStack(alignment: .topLeading) {
                ForEach(map.screens) { screen in
                    ScreenShape(size: place(screen.rect).size)
                        .overlay { if isBare { WindowOutlines() } }
                        .at(place(screen.rect).insetBy(dx: 0.75, dy: 0.75))
                }
                ForEach(Array(map.panes.enumerated()), id: \.offset) { _, pane in
                    PaneShape(size: place(pane.rect).size)
                        .at(place(pane.rect).insetBy(dx: 2, dy: 2))
                }
                // Above every pane, so a big window's icon isn't covered by a small window.
                ForEach(Array(map.panes.enumerated()), id: \.offset) { _, pane in
                    PaneIcons(apps: pane.bundleIDs.compactMap { id in apps.first { $0.bundleID == id } },
                              size: place(pane.rect).insetBy(dx: 2, dy: 2).size)
                        .at(place(pane.rect).insetBy(dx: 2, dy: 2))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ScreenShape: View {
    let size: CGSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: max(3, min(size.width, size.height) * 0.07), style: .continuous)
        shape
            .fill(LinearGradient(colors: [Theme.screenTop, Theme.screenBottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(Theme.screenEdge, lineWidth: 0.5))
    }
}

/// Two windows side by side, dashed.
private struct WindowOutlines: View {
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<2, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
        }
        .padding(8)
    }
}

private struct PaneShape: View {
    let size: CGSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: max(1.5, min(size.width, size.height) * 0.06), style: .continuous)
        shape
            .fill(Theme.pane)
            .overlay(shape.strokeBorder(Theme.paneEdge, lineWidth: 0.5))
    }
}

/// The icons of the apps in one pane, side by side, as many as fit.
private struct PaneIcons: View {
    let apps: [AppState]
    let size: CGSize

    private static let gap: CGFloat = 2

    var body: some View {
        let side = min(28, max(7, min(size.height * 0.62, size.width * 0.86 / CGFloat(max(apps.count, 1)) - Self.gap)))
        let fits = max(0, Int((size.width + Self.gap) / (side + Self.gap)))
        HStack(spacing: Self.gap) {
            ForEach(apps.prefix(fits)) { app in
                AppIcon(app: app, size: side)
            }
        }
        .opacity(size.height >= 7 ? 1 : 0)
    }
}

private extension View {
    func at(_ rect: CGRect) -> some View {
        frame(width: max(0, rect.width), height: max(0, rect.height))
            .offset(x: rect.minX, y: rect.minY)
    }
}
