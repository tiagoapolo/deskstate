import CoreGraphics

/// Maps window frames saved under one display arrangement onto the displays connected now.
///
/// Saved displays are paired with current ones by UUID first. Any saved display left over is
/// paired, left to right, with a current display left over; anything still unpaired falls back
/// to the main display. A frame moving between displays of different sizes is scaled in
/// proportion to the visible area, so a window filling the left half stays on the left half.
public struct DisplayMapper: Sendable {
    public let saved: [DisplayInfo]
    public let current: [DisplayInfo]
    private let assignment: [String: DisplayInfo]

    public init(saved: [DisplayInfo], current: [DisplayInfo]) {
        self.saved = saved
        self.current = current

        var assignment: [String: DisplayInfo] = [:]
        var unused = current
        for display in saved {
            if let index = unused.firstIndex(where: { $0.uuid == display.uuid }) {
                assignment[display.uuid] = unused.remove(at: index)
            }
        }

        let leftover = saved.filter { assignment[$0.uuid] == nil }.sorted(by: Self.spatialOrder)
        unused.sort(by: Self.spatialOrder)
        for (savedDisplay, currentDisplay) in zip(leftover, unused) {
            assignment[savedDisplay.uuid] = currentDisplay
        }

        if let fallback = current.first(where: \.isMain) ?? current.first {
            for display in saved where assignment[display.uuid] == nil {
                assignment[display.uuid] = fallback
            }
        }
        self.assignment = assignment
    }

    /// The current display a window saved on `uuid` should go to.
    public func targetDisplay(forSaved uuid: String?) -> DisplayInfo? {
        if let uuid, let display = assignment[uuid] { return display }
        return current.first(where: \.isMain) ?? current.first
    }

    /// Where a window saved at `frame` on display `uuid` should be placed now.
    public func map(_ frame: CGRect, from uuid: String?) -> CGRect {
        guard let target = targetDisplay(forSaved: uuid) else { return frame }
        let source = saved.first { $0.uuid == uuid } ?? DisplayInfo.bestMatch(for: frame, in: saved)

        var result = frame
        if let source, source.visibleFrame != target.visibleFrame,
           source.visibleFrame.width > 0, source.visibleFrame.height > 0 {
            let s = source.visibleFrame
            let t = target.visibleFrame
            let scaleX = t.width / s.width
            let scaleY = t.height / s.height
            result = CGRect(
                x: t.minX + (frame.minX - s.minX) * scaleX,
                y: t.minY + (frame.minY - s.minY) * scaleY,
                width: frame.width * scaleX,
                height: frame.height * scaleY
            )
        }
        return Self.clamp(result, to: target.visibleFrame).integral
    }

    /// Shrinks and shifts `rect` so it lies fully inside `bounds`.
    public static func clamp(_ rect: CGRect, to bounds: CGRect) -> CGRect {
        let width = min(rect.width, bounds.width)
        let height = min(rect.height, bounds.height)
        let x = min(max(rect.minX, bounds.minX), bounds.maxX - width)
        let y = min(max(rect.minY, bounds.minY), bounds.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private static func spatialOrder(_ a: DisplayInfo, _ b: DisplayInfo) -> Bool {
        a.frame.minX != b.frame.minX ? a.frame.minX < b.frame.minX : a.frame.minY < b.frame.minY
    }
}
