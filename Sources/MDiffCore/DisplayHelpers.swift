import Foundation

public enum DisplayText {
    public static let maxChars = 2000

    /// Tab-expanded text for drawing; very long lines are cut so drawing/typesetting stays cheap.
    public static func make(_ text: String) -> String {
        let expanded = text.replacingOccurrences(of: "\t", with: "    ")
        let ns = expanded as NSString
        guard ns.length > maxChars else { return expanded }
        return ns.substring(to: maxChars) + "… (\(ns.length - maxChars) more characters)"
    }
}

public enum AttributedLines {
    /// Splits on "\n" only — the same rule the diff parser uses — so highlighted lines stay aligned
    /// even when the text contains U+2028, U+0085 or a lone "\r".
    public static func split(_ s: NSAttributedString) -> [NSAttributedString] {
        let ns = s.string as NSString
        var out: [NSAttributedString] = []
        var start = 0
        while start <= ns.length {
            let r = ns.range(of: "\n", options: .literal, range: NSRange(location: start, length: ns.length - start))
            if r.location == NSNotFound {
                if start < ns.length { out.append(s.attributedSubstring(from: NSRange(location: start, length: ns.length - start))) }
                break
            }
            out.append(s.attributedSubstring(from: NSRange(location: start, length: r.location - start)))
            start = r.location + 1
        }
        return out
    }
}

public enum DraftCommit {
    /// The annotation a pending draft turns into when it is saved (explicitly or by clicking elsewhere); nil if empty.
    public static func annotation(from d: DraftTarget, text: String, existing: [Annotation]) -> Annotation? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let id = d.editing, var a = existing.first(where: { $0.id == id }) {
            a.text = trimmed
            return a
        }
        return Annotation(path: d.path, target: d.target, text: trimmed, anchor: d.anchor)
    }
}

extension RangeRules {
    /// Shift-click: extends a line target to include diff line `index`, staying on the target's side.
    public static func extend(_ target: AnnotationTarget, toLine index: Int, in diff: FileDiff) -> AnnotationTarget? {
        guard case let .lines(side, start, end, _) = target, diff.lines.indices.contains(index) else { return nil }
        func num(_ l: DiffLine) -> Int? { side == .new ? (l.kind == .removed ? nil : l.newNumber) : (l.kind == .added ? nil : l.oldNumber) }
        guard let n = num(diff.lines[index]) else { return target }
        let lo = min(start, n), hi = max(end, n)
        let covered = diff.lines.filter { l in num(l).map { $0 >= lo && $0 <= hi } ?? false }
        let marker: LineMarker
        switch side {
        case .new: marker = covered.contains { $0.kind == .added } ? .added : .context
        case .old: marker = covered.contains { $0.kind == .removed } ? .removed : .context
        }
        return .lines(side: side, start: lo, end: hi, marker: marker)
    }
}
