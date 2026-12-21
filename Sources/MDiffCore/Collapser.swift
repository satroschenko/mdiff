import Foundation

public enum DisplayItem: Equatable, Sendable {
    case line(index: Int)
    case collapsed(range: Range<Int>)
}

public enum Collapser {
    /// Collapses long runs of unchanged lines, keeping `context` lines next to changes.
    /// `expanded` holds lowerBounds of collapsed ranges the user opened.
    public static func items(kinds: [LineKind], context: Int = 3, minRun: Int = 8, expanded: Set<Int> = []) -> [DisplayItem] {
        guard kinds.contains(where: { $0 != .context }) else { return kinds.indices.map { .line(index: $0) } }
        var items: [DisplayItem] = []
        var i = 0
        while i < kinds.count {
            guard kinds[i] == .context else { items.append(.line(index: i)); i += 1; continue }
            var j = i
            while j < kinds.count && kinds[j] == .context { j += 1 }
            // run is i..<j
            let keepHead = i == 0 ? 0 : context
            let keepTail = j == kinds.count ? 0 : context
            let lo = i + keepHead, hi = j - keepTail
            if j - i >= minRun, lo < hi, !expanded.contains(lo) {
                let hidden = lo..<hi
                items += (i..<hidden.lowerBound).map { .line(index: $0) }
                items.append(.collapsed(range: hidden))
                items += (hidden.upperBound..<j).map { .line(index: $0) }
            } else {
                items += (i..<j).map { .line(index: $0) }
            }
            i = j
        }
        return items
    }
}
