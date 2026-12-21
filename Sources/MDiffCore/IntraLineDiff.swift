import Foundation

public enum IntraLineDiff {
    /// UTF-16 ranges of changed tokens in each line. Empty when the lines are mostly rewritten.
    public static func changes(old: String, new: String, maxChangedRatio: Double = 0.6, maxLength: Int = 1000) -> (old: [NSRange], new: [NSRange]) {
        // token diff is quadratic-ish: skip very long (minified) lines
        guard old.utf16.count <= maxLength, new.utf16.count <= maxLength else { return ([], []) }
        let o = tokenize(old), n = tokenize(new)
        let diff = n.map(\.text).difference(from: o.map(\.text))
        var removedIdx: [Int] = [], insertedIdx: [Int] = []
        for change in diff {
            switch change {
            case .remove(let offset, _, _): removedIdx.append(offset)
            case .insert(let offset, _, _): insertedIdx.append(offset)
            }
        }
        let oldRanges = merge(removedIdx.sorted().map { o[$0].range })
        let newRanges = merge(insertedIdx.sorted().map { n[$0].range })
        func ratio(_ r: [NSRange], _ s: String) -> Double {
            let total = (s as NSString).length
            return total == 0 ? 0 : Double(r.reduce(0) { $0 + $1.length }) / Double(total)
        }
        if ratio(oldRanges, old) > maxChangedRatio || ratio(newRanges, new) > maxChangedRatio { return ([], []) }
        return (oldRanges, newRanges)
    }

    struct Token { let text: String; let range: NSRange }

    static func tokenize(_ s: String) -> [Token] {
        enum Class { case word, space, other }
        func cls(_ ch: Character) -> Class {
            if ch.isLetter || ch.isNumber || ch == "_" { return .word }
            if ch.isWhitespace { return .space }
            return .other
        }
        var tokens: [Token] = []
        var offset = 0
        var current = ""
        var currentClass: Class?
        func flush() {
            guard !current.isEmpty else { return }
            let len = current.utf16.count
            tokens.append(Token(text: current, range: NSRange(location: offset, length: len)))
            offset += len
            current = ""
        }
        for ch in s {
            let c = cls(ch)
            if c == .other || c != currentClass { flush() }
            current.append(ch)
            currentClass = c
        }
        flush()
        return tokens
    }

    static func merge(_ ranges: [NSRange]) -> [NSRange] {
        var out: [NSRange] = []
        for r in ranges {
            if let last = out.last, NSMaxRange(last) == r.location {
                out[out.count - 1] = NSRange(location: last.location, length: last.length + r.length)
            } else {
                out.append(r)
            }
        }
        return out
    }
}
