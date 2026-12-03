import AppKit

/// The menu bar glyph: the app icon's line-drawn desk.
/// A template image, so macOS draws it white on dark menu bars and black on light ones.
enum MenuBarIcon {
    static let image: NSImage = make(restoring: false)
    /// While a restore runs, the desk top is filled in.
    static let restoringImage: NSImage = make(restoring: true)

    private static func make(restoring: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            draw(restoring: restoring)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "DeskState"
        return image
    }

    /// Draws in an 18 × 18 pt space with y pointing down. Line centres sit on quarter points,
    /// so the 1.5 pt strokes land on whole pixels on Retina displays.
    static func draw(restoring: Bool) {
        NSColor.black.set()

        let top = NSRect(x: 1.75, y: 4.25, width: 14.5, height: 3)
        let topPath = NSBezierPath(roundedRect: top, xRadius: 1.1, yRadius: 1.1)
        if restoring { topPath.fill() }

        let desk = NSBezierPath()
        desk.append(topPath)
        // Leg on the left.
        desk.move(to: NSPoint(x: 3.75, y: top.maxY))
        desk.line(to: NSPoint(x: 3.75, y: 14.25))
        // Two-drawer cabinet on the right.
        let cabinet = NSRect(x: 10.25, y: top.maxY, width: 5, height: 6.5)
        desk.appendRect(cabinet)
        desk.move(to: NSPoint(x: cabinet.minX, y: 10.75))
        desk.line(to: NSPoint(x: cabinet.maxX, y: 10.75))

        desk.lineWidth = 1.5
        desk.lineCapStyle = .round
        desk.lineJoinStyle = .round
        desk.stroke()
    }
}
