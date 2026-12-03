import Foundation

/// Decides which open window a saved window corresponds to.
public enum WindowMatcher {
    public struct Pair: Equatable, Sendable {
        public let saved: Int
        public let current: Int

        public init(saved: Int, current: Int) {
            self.saved = saved
            self.current = current
        }
    }

    /// Pairs saved windows with current windows by title.
    ///
    /// Three passes: identical titles, then titles where one contains the other (an editor
    /// whose title gained a "— Edited" suffix), then whatever is left in window order.
    /// Each window is used at most once. Pairs are returned in saved order.
    public static func match(saved: [String], current: [String]) -> [Pair] {
        var pairs: [Pair] = []
        var freeSaved = Array(saved.indices)
        var freeCurrent = Array(current.indices)

        func pass(_ isMatch: (String, String) -> Bool) {
            for s in freeSaved {
                guard let index = freeCurrent.firstIndex(where: { isMatch(saved[s], current[$0]) }) else { continue }
                pairs.append(Pair(saved: s, current: freeCurrent.remove(at: index)))
                freeSaved.removeAll { $0 == s }
            }
        }

        pass { !$0.isEmpty && $0 == $1 }
        pass { a, b in
            let a = a.lowercased(), b = b.lowercased()
            return !a.isEmpty && !b.isEmpty && (a.contains(b) || b.contains(a))
        }
        pass { _, _ in true }

        return pairs.sorted { $0.saved < $1.saved }
    }

    /// Share of `saved` tab URLs that are open in `current`, from 0 to 1.
    public static func urlOverlap(saved: [String], current: [String]) -> Double {
        guard !saved.isEmpty else { return 0 }
        let open = Set(current)
        return Double(saved.filter(open.contains).count) / Double(saved.count)
    }
}
