import Foundation

public enum ReviewNavigation {
    /// Next/previous comment in output order (path, then file-level, then line), wrapping around.
    public static func nextComment(after current: UUID?, in annotations: [Annotation], forward: Bool) -> Annotation? {
        let sorted = annotations.sorted { l, r in
            l.path != r.path ? l.path < r.path : l.sortLine < r.sortLine
        }
        guard !sorted.isEmpty else { return nil }
        guard let current, let i = sorted.firstIndex(where: { $0.id == current }) else {
            return forward ? sorted.first : sorted.last
        }
        let n = sorted.count
        return sorted[((forward ? i + 1 : i - 1) % n + n) % n]
    }

    /// Row index of the next/previous hunk start (a changed row whose previous row is unchanged).
    public static func nextChangeRow(rows: [DisplayRow], lines: [DiffLine], from row: Int, forward: Bool) -> Int? {
        func changed(_ r: Int) -> Bool {
            guard r >= 0, r < rows.count else { return false }
            switch rows[r] {
            case .unified(let i): return lines[i].kind != .context
            case let .split(l, rr): return [l, rr].compactMap { $0 }.contains { lines[$0].kind != .context }
            default: return false
            }
        }
        func isStart(_ r: Int) -> Bool { changed(r) && !changed(r - 1) }
        let range: [Int] = forward ? Array(stride(from: row + 1, to: rows.count, by: 1)) : Array(stride(from: row - 1, through: 0, by: -1))
        return range.first(where: isStart)
    }
}
