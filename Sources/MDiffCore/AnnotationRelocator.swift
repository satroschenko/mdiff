import Foundation

public enum AnnotationRelocator {
    /// Moves line annotations to where their anchor text is in `newDiff`; unmatched ones keep numbers and become stale.
    /// `oldDiff` (the diff the comments were made on) lets an edited single line follow its unchanged neighbours.
    public static func relocate(_ annotations: [Annotation], from oldDiff: FileDiff? = nil, in newDiff: FileDiff) -> [Annotation] {
        annotations.map { relocateOne($0, from: oldDiff, in: newDiff) }
    }

    private static func numbered(_ diff: FileDiff, _ side: Side) -> [(number: Int, line: DiffLine)] {
        diff.lines.compactMap { l in
            let n = side == .new ? (l.kind == .removed ? nil : l.newNumber) : (l.kind == .added ? nil : l.oldNumber)
            return n.map { ($0, l) }
        }
    }

    private static func relocateOne(_ a: Annotation, from oldDiff: FileDiff?, in diff: FileDiff) -> Annotation {
        guard case let .lines(side, start, _, _) = a.target, !a.anchor.isEmpty else { return a }
        let sideLines: [(number: Int, line: DiffLine)] = diff.lines.compactMap { l in
            let n = side == .new ? l.newNumber : l.oldNumber
            return n.map { ($0, l) }
        }
        var out = a

        func apply(_ from: Int, _ to: Int) {
            let covered = sideLines[from...to].map(\.line)
            let marker: LineMarker
            switch side {
            case .new: marker = covered.contains { $0.kind == .added } ? .added : .context
            case .old: marker = covered.contains { $0.kind == .removed } ? .removed : .context
            }
            out.target = .lines(side: side, start: sideLines[from].number, end: sideLines[to].number, marker: marker)
            out.stale = false
        }

        // 1. exact sequence match, nearest to the old start
        let n = a.anchor.count
        if sideLines.count >= n {
            let candidates = (0...(sideLines.count - n)).filter { i in
                (0..<n).allSatisfy { sideLines[i + $0].line.text == a.anchor[$0] }
            }
            if let best = candidates.min(by: { abs(sideLines[$0].number - start) < abs(sideLines[$1].number - start) }) {
                apply(best, best + n - 1)
                return out
            }
        }

        // 2. ranges: match first and last anchor lines separately
        if n >= 2, let first = a.anchor.first, let last = a.anchor.last {
            let firsts = sideLines.indices.filter { sideLines[$0].line.text == first }
            if let f = firsts.min(by: { abs(sideLines[$0].number - start) < abs(sideLines[$1].number - start) }) {
                let want = f + n - 1
                let lasts = sideLines.indices.filter { $0 > f && sideLines[$0].line.text == last }
                if let l = lasts.min(by: { abs($0 - want) < abs($1 - want) }) {
                    apply(f, l)
                    return out
                }
            }
        }

        // 3. one edited line: the unchanged lines around it (taken from the old diff) still pin it down
        if n == 1, let oldDiff {
            let old = numbered(oldDiff, side)
            if let k = old.firstIndex(where: { $0.number == start }) {
                let before = k > 0 ? old[k - 1].line.text : nil
                let after = k + 1 < old.count ? old[k + 1].line.text : nil
                if before != nil || after != nil {
                    let hits = sideLines.indices.filter { i in
                        let okBefore = before.map { b in i > 0 && sideLines[i - 1].line.text == b } ?? (i == 0)
                        let okAfter = after.map { t in i + 1 < sideLines.count && sideLines[i + 1].line.text == t } ?? (i == sideLines.count - 1)
                        return okBefore && okAfter
                    }
                    if let best = hits.min(by: { abs(sideLines[$0].number - start) < abs(sideLines[$1].number - start) }) {
                        apply(best, best)
                        return out
                    }
                }
            }
        }

        // 4. not found
        out.stale = true
        return out
    }
}
