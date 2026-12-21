import Foundation

public enum DiffMode: String, CaseIterable, Identifiable, Sendable {
    case split, unified
    public var id: String { rawValue }
}

/// One row of the diff table.
public enum DisplayRow: Equatable, Sendable {
    case fileHeader
    case unified(Int)                     // index into diff.lines
    case split(left: Int?, right: Int?)   // indices into diff.lines
    case collapsed(Range<Int>, count: Int) // range in the mode's row space (line indices / split-pair indices)
    case comment(UUID)
    case editor
}

/// A commentable selection: a side ("old"/"new" column in split; nil in unified) and line indices.
public struct DraftTarget: Equatable, Sendable {
    public let path: String
    public let target: AnnotationTarget
    public let anchor: [String]
    public var editing: UUID?
    public var text: String

    public init(path: String, target: AnnotationTarget, anchor: [String], editing: UUID? = nil, text: String = "") {
        self.path = path
        self.target = target
        self.anchor = anchor
        self.editing = editing
        self.text = text
    }
}

public enum AnchorBuilder {
    /// side-line texts covered by a target, used as the relocation anchor
    public static func anchor(for target: AnnotationTarget, in diff: FileDiff) -> [String] {
        guard case let .lines(side, start, end, _) = target else { return [] }
        return diff.lines.compactMap { l -> String? in
            let n = side == .new ? (l.kind == .removed ? nil : l.newNumber) : (l.kind == .added ? nil : l.oldNumber)
            guard let n, n >= start, n <= end else { return nil }
            return l.text
        }
    }
}

public enum RowBuilder {
    public struct Pair: Equatable, Sendable { public var left: Int?; public var right: Int? }

    public static func pairs(_ lines: [DiffLine]) -> [Pair] {
        var out: [Pair] = []
        var removed: [Int] = [], added: [Int] = []
        func flush() {
            for i in 0..<max(removed.count, added.count) {
                out.append(Pair(left: i < removed.count ? removed[i] : nil, right: i < added.count ? added[i] : nil))
            }
            removed.removeAll(); added.removeAll()
        }
        for (i, l) in lines.enumerated() {
            switch l.kind {
            case .context: flush(); out.append(Pair(left: i, right: i))
            case .removed: if !added.isEmpty { flush() }; removed.append(i)
            case .added: added.append(i)
            }
        }
        flush()
        return out
    }

    /// line index → index of the line it is paired with (for intra-line highlighting)
    public static func partners(_ lines: [DiffLine]) -> [Int: Int] {
        var m: [Int: Int] = [:]
        for p in pairs(lines) {
            if let l = p.left, let r = p.right, l != r { m[l] = r; m[r] = l }
        }
        return m
    }

    /// does the annotation target this line (its last line)?
    public static func lineIndex(for target: AnnotationTarget, in lines: [DiffLine], end: Bool = true) -> Int? {
        guard case let .lines(side, start, endN, _) = target else { return nil }
        let n = end ? endN : start
        return lines.firstIndex { side == .new ? ($0.newNumber == n && $0.kind != .removed) : ($0.oldNumber == n && $0.kind != .added) }
            ?? lines.firstIndex { side == .new ? $0.newNumber == n : $0.oldNumber == n }
    }

    public static func build(diff: FileDiff, mode: DiffMode, annotations: [Annotation], draft: DraftTarget?,
                      expanded: Set<Int>, collapseThreshold: Int) -> [DisplayRow] {
        let lines = diff.lines
        var rows: [DisplayRow] = [.fileHeader]

        // comments to place after a given line index
        var after: [Int: [UUID]] = [:]
        var fileLevel: [UUID] = []
        var orphan: [UUID] = []
        for a in annotations {
            if a.id == draft?.editing { continue }
            if case .file = a.target { fileLevel.append(a.id); continue }
            if let i = lineIndex(for: a.target, in: lines) { after[i, default: []].append(a.id) } else { orphan.append(a.id) }
        }
        var draftAfter: Int?
        if let d = draft {
            if case .file = d.target {} else { draftAfter = lineIndex(for: d.target, in: lines) }
        }
        let draftIsFile: Bool = { if let d = draft, case .file = d.target { return true }; return false }()

        rows += fileLevel.map { .comment($0) }
        if draftIsFile { rows.append(.editor) }
        rows += orphan.map { .comment($0) }   // stale comments whose line vanished: show at top

        let pinned = Set(after.keys).union(draftAfter.map { [$0] } ?? [])

        func appendExtras(for lineIdx: Int?) {
            guard let i = lineIdx else { return }
            rows += (after[i] ?? []).map { .comment($0) }
            if draftAfter == i { rows.append(.editor) }
        }

        switch mode {
        case .unified:
            let kinds = lines.indices.map { pinned.contains($0) ? LineKind.added : lines[$0].kind }
            for item in Collapser.items(kinds: kinds, minRun: collapseThreshold, expanded: expanded) {
                switch item {
                case .line(let i):
                    rows.append(.unified(i))
                    appendExtras(for: i)
                case .collapsed(let r):
                    rows.append(.collapsed(r, count: r.count))
                }
            }
        case .split:
            let ps = pairs(lines)
            let kinds: [LineKind] = ps.map { p in
                let ids = [p.left, p.right].compactMap { $0 }
                if ids.contains(where: { pinned.contains($0) }) { return .added }
                return (p.left != nil && p.left == p.right) ? .context : .added
            }
            for item in Collapser.items(kinds: kinds, minRun: collapseThreshold, expanded: expanded) {
                switch item {
                case .line(let i):
                    let p = ps[i]
                    rows.append(.split(left: p.left, right: p.right))
                    appendExtras(for: p.left)
                    if p.right != p.left { appendExtras(for: p.right) }
                case .collapsed(let r):
                    rows.append(.collapsed(r, count: r.count))
                }
            }
        }
        return rows
    }
}


extension RowBuilder {
    /// Lower bound of the folded run that hides diff line `line`, or nil if the line is visible.
    /// (Folds are ranges of line indices in unified mode and of split-pair indices in split mode.)
    public static func collapsedRun(hiding line: Int, rows: [DisplayRow], lines: [DiffLine], mode: DiffMode) -> Int? {
        let position: Int?
        switch mode {
        case .unified: position = line
        case .split: position = pairs(lines).firstIndex { $0.left == line || $0.right == line }
        }
        guard let position else { return nil }
        for r in rows {
            if case let .collapsed(range, _) = r, range.contains(position) { return range.lowerBound }
        }
        return nil
    }
}
