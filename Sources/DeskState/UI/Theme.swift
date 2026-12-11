import AppKit
import SwiftUI

/// The panel's design values. Pages use these instead of literal sizes and colours.
enum Theme {
    /// Every page, in the menu bar and in the window.
    static let panelSize = CGSize(width: 360, height: 520)

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let card: CGFloat = 16
        static let row: CGFloat = 12
        static let field: CGFloat = 8
    }

    /// Nothing is smaller than 11 pt, and whole sentences are 12 pt.
    enum Text {
        static let title = Font.system(size: 22, weight: .bold)
        static let heading = Font.system(size: 15, weight: .semibold)
        static let row = Font.system(size: 13, weight: .medium)
        static let button = Font.system(size: 13, weight: .semibold)
        static let support = Font.system(size: 12)
        static let detail = Font.system(size: 11)
    }

    // MARK: Colours

    /// Explanations and details. Darker than `.secondary`, which is under 4.5:1 at these sizes.
    static let support = dynamic(light: NSColor(white: 0, alpha: 0.68), dark: NSColor(white: 1, alpha: 0.78))
    static let card = dynamic(light: NSColor(white: 1, alpha: 0.6), dark: NSColor(white: 1, alpha: 0.06))
    static let cardEdge = dynamic(light: NSColor(white: 0, alpha: 0.06), dark: NSColor(white: 1, alpha: 0.09))

    // State, and only state. Readable as text on a card in both appearances.
    static let danger = dynamic(light: NSColor(srgbRed: 0.78, green: 0.11, blue: 0.14, alpha: 1), dark: NSColor(srgbRed: 1, green: 0.46, blue: 0.44, alpha: 1))
    static let warning = dynamic(light: NSColor(srgbRed: 0.69, green: 0.35, blue: 0, alpha: 1), dark: NSColor(srgbRed: 1, green: 0.66, blue: 0.24, alpha: 1))
    static let good = dynamic(light: NSColor(srgbRed: 0.08, green: 0.50, blue: 0.22, alpha: 1), dark: NSColor(srgbRed: 0.35, green: 0.83, blue: 0.47, alpha: 1))

    // The layout map: the app icon's graphite for displays, paper for windows.
    static let screenTop = Color(red: 0.44, green: 0.45, blue: 0.49)
    static let screenBottom = Color(red: 0.28, green: 0.29, blue: 0.33)
    static let screenEdge = dynamic(light: NSColor(white: 0, alpha: 0.25), dark: NSColor(white: 1, alpha: 0.22))
    static let pane = dynamic(light: NSColor(white: 0.96, alpha: 1), dark: NSColor(white: 0.80, alpha: 1))
    static let paneEdge = Color.black.opacity(0.22)

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }
}
