import Foundation

public struct SplitRow: Equatable, Sendable {
    public var left: DiffLine?
    public var right: DiffLine?
    public init(left: DiffLine?, right: DiffLine?) { self.left = left; self.right = right }
}

public enum SplitAligner {
    /// Context lines go to both sides; a block of removed lines followed by added lines is paired by position.
    public static func rows(_ lines: [DiffLine]) -> [SplitRow] {
        var rows: [SplitRow] = []
        var removed: [DiffLine] = [], added: [DiffLine] = []

        func flush() {
            for i in 0..<max(removed.count, added.count) {
                rows.append(SplitRow(left: i < removed.count ? removed[i] : nil, right: i < added.count ? added[i] : nil))
            }
            removed.removeAll(); added.removeAll()
        }

        for line in lines {
            switch line.kind {
            case .context:
                flush()
                rows.append(SplitRow(left: line, right: line))
            case .removed:
                if !added.isEmpty { flush() }
                removed.append(line)
            case .added:
                added.append(line)
            }
        }
        flush()
        return rows
    }
}
