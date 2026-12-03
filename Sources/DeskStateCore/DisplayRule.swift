import Foundation

/// When a workspace restores itself as displays change: a set of external monitors that must all
/// be connected, and, on laptops, the state of the lid. Monitors not in the rule are ignored.
public struct DisplayRule: Codable, Hashable, Sendable {
    public struct Monitor: Codable, Hashable, Sendable {
        public var uuid: String
        public var name: String

        public init(uuid: String, name: String) {
            self.uuid = uuid
            self.name = name
        }
    }

    public enum Lid: String, Codable, Sendable, CaseIterable {
        case open, closed, either
    }

    public var monitors: [Monitor]
    /// `nil` on Macs without a lid.
    public var lid: Lid?

    public init(monitors: [Monitor], lid: Lid?) {
        self.monitors = monitors
        self.lid = lid
    }

    /// The rule for exactly what is connected now: every external monitor and the lid as it is.
    /// With the lid closed, the built-in screen is not among `displays` at all.
    public static func current(_ displays: [DisplayInfo], isLaptop: Bool) -> DisplayRule {
        DisplayRule(
            monitors: displays.filter { $0.isBuiltIn != true }.map { Monitor(uuid: $0.uuid, name: $0.name) },
            lid: isLaptop ? (displays.contains { $0.isBuiltIn == true } ? .open : .closed) : nil
        )
    }

    /// All of the rule's monitors are connected and the lid is as required.
    public func matches(_ displays: [DisplayInfo]) -> Bool {
        guard !monitors.isEmpty else { return false }
        let connected = Set(displays.filter { $0.isBuiltIn != true }.map(\.uuid))
        guard Set(monitors.map(\.uuid)).isSubset(of: connected) else { return false }
        let lidOpen = displays.contains { $0.isBuiltIn == true }
        switch lid {
        case nil, .either: return true
        case .open: return lidOpen
        case .closed: return !lidOpen
        }
    }

    /// Ranks rules that match at the same time: more monitors first, then a specific lid state.
    public var specificity: Int {
        monitors.count * 2 + (lid == .open || lid == .closed ? 1 : 0)
    }

    /// Two rules with the same key fire in exactly the same situations.
    public var key: String {
        monitors.map(\.uuid).sorted().joined(separator: "+") + "|" + (lid?.rawValue ?? "-")
    }

    public func contains(_ uuid: String) -> Bool { monitors.contains { $0.uuid == uuid } }

    /// "Studio Display + DELL U2723QE · MacBook open". The lid is always the MacBook's own.
    public var summary: String {
        var text = monitors.isEmpty ? "No monitors chosen" : monitors.map(\.name).joined(separator: " + ")
        switch lid {
        case .open: text += " · MacBook open"
        case .closed: text += " · MacBook closed"
        case .either, nil: break
        }
        return text
    }
}
