import Foundation
import Testing
@testable import MDiffCore

func c(_ o: Int, _ n: Int, _ t: String = "") -> DiffLine { DiffLine(kind: .context, oldNumber: o, newNumber: n, text: t) }
func r(_ o: Int, _ t: String = "") -> DiffLine { DiffLine(kind: .removed, oldNumber: o, newNumber: nil, text: t) }
func a(_ n: Int, _ t: String = "") -> DiffLine { DiffLine(kind: .added, oldNumber: nil, newNumber: n, text: t) }

@Suite struct SplitAlignerTests {
    @Test func alignsPairs() {
        #expect(SplitAligner.rows([r(1), r(2), a(1)]) == [SplitRow(left: r(1), right: a(1)), SplitRow(left: r(2), right: nil)])
    }

    @Test func contextBothSides() {
        #expect(SplitAligner.rows([c(1, 1)]) == [SplitRow(left: c(1, 1), right: c(1, 1))])
    }

    @Test func extraAddedGetNilLeft() {
        #expect(SplitAligner.rows([c(1, 1), r(2), a(2), a(3), c(3, 4)]) == [
            SplitRow(left: c(1, 1), right: c(1, 1)),
            SplitRow(left: r(2), right: a(2)),
            SplitRow(left: nil, right: a(3)),
            SplitRow(left: c(3, 4), right: c(3, 4)),
        ])
    }

    @Test func addedWithoutRemoved() {
        #expect(SplitAligner.rows([a(1)]) == [SplitRow(left: nil, right: a(1))])
    }
}

@Suite struct CollapserTests {
    let ctx20: [LineKind] = Array(repeating: .context, count: 20)

    @Test func collapsesLongContextRun() {
        // 20 context lines then a change: keep 3 before the change, collapse the head (file edge needs no context)
        let kinds = ctx20 + [.added]
        #expect(Collapser.items(kinds: kinds) == [.collapsed(range: 0..<17)] + (17...20).map { .line(index: $0) })
    }

    @Test func middleRunKeepsContextBothSides() {
        let kinds: [LineKind] = [.added] + ctx20 + [.removed]
        let expected: [DisplayItem] = (0...3).map { .line(index: $0) } + [.collapsed(range: 4..<18)] + (18...21).map { .line(index: $0) }
        #expect(Collapser.items(kinds: kinds) == expected)
    }

    @Test func shortRunNotCollapsed() {
        let kinds: [LineKind] = [.added] + Array(repeating: .context, count: 6) + [.added]
        #expect(Collapser.items(kinds: kinds) == (0..<8).map { .line(index: $0) })
    }

    @Test func expandedRunShown() {
        let kinds = ctx20 + [.added]
        #expect(Collapser.items(kinds: kinds, expanded: [0]) == (0...20).map { .line(index: $0) })
    }

    @Test func veryShortMiddleRunDoesNotCrash() {
        let kinds: [LineKind] = [.added, .context, .context, .added]
        #expect(Collapser.items(kinds: kinds) == (0..<4).map { .line(index: $0) })
    }

    @Test func contextOnlyFileNotCollapsed() {
        #expect(Collapser.items(kinds: ctx20) == (0..<20).map { .line(index: $0) })
    }
}

@Suite struct IntraLineDiffTests {
    @Test func intraLineWordChange() {
        let res = IntraLineDiff.changes(old: "let x = old()", new: "let x = new()")
        #expect(res.old == [NSRange(location: 8, length: 3)])
        #expect(res.new == [NSRange(location: 8, length: 3)])
    }

    @Test func intraLineTotalRewriteEmpty() {
        let res = IntraLineDiff.changes(old: "alpha beta", new: "gamma delta")
        #expect(res.old.isEmpty)
        #expect(res.new.isEmpty)
    }

    @Test func intraLineUnicodeUTF16() {
        let res = IntraLineDiff.changes(old: "😀 a = one", new: "😀 a = two")
        // 😀 is 2 UTF-16 units: "😀 a = " → 2+5 = 7
        #expect(res.old == [NSRange(location: 7, length: 3)])
        #expect(res.new == [NSRange(location: 7, length: 3)])
    }

    @Test func adjacentTokensMerged() {
        let res = IntraLineDiff.changes(old: "call(a, b) + rest of line", new: "call(x.y, b) + rest of line")
        #expect(res.old == [NSRange(location: 5, length: 1)])
        #expect(res.new == [NSRange(location: 5, length: 3)])
    }
}
