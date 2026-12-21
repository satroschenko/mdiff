import Foundation
import Testing
@testable import MDiffCore

@Suite struct RowBuilderTests {
    let change = FileChange(path: "f.go", status: .modified)

    /// 20 context lines, then removed "old"/added "new" at old 21/new 21, then 20 context lines
    func bigDiff() -> FileDiff {
        var lines: [DiffLine] = (1...20).map { (i: Int) in DiffLine(kind: .context, oldNumber: i, newNumber: i, text: "c\(i)") }
        lines.append(DiffLine(kind: .removed, oldNumber: 21, newNumber: nil, text: "old"))
        lines.append(DiffLine(kind: .added, oldNumber: nil, newNumber: 21, text: "new"))
        lines += (22...41).map { (i: Int) in DiffLine(kind: .context, oldNumber: i, newNumber: i, text: "c\(i)") }
        return FileDiff(change: change, lines: lines)
    }

    func build(_ d: FileDiff, mode: DiffMode = .unified, ann: [Annotation] = [], draft: DraftTarget? = nil) -> [DisplayRow] {
        RowBuilder.build(diff: d, mode: mode, annotations: ann, draft: draft, expanded: [], collapseThreshold: 8)
    }

    @Test func unifiedCollapsesFarContext() {
        let rows = build(bigDiff())
        #expect(rows.first == .fileHeader)
        #expect(rows[1] == .collapsed(0..<17, count: 17))
        #expect(rows.contains(.unified(20)))   // removed line
        #expect(rows.contains(.unified(21)))   // added line
        #expect(rows.last == .collapsed(25..<42, count: 17))
    }

    @Test func splitPairsRemovedWithAdded() {
        let rows = build(bigDiff(), mode: .split)
        #expect(rows.contains(.split(left: 20, right: 21)))
        #expect(rows.contains(.split(left: 22, right: 22)))   // context line shown on both sides
    }

    @Test func commentPlacedAfterItsLastLine() {
        let a = Annotation(path: "f.go", target: .lines(side: .new, start: 21, end: 21, marker: .added), text: "x")
        let rows = build(bigDiff(), ann: [a])
        let i = rows.firstIndex(of: .unified(21))!
        #expect(rows[i + 1] == .comment(a.id))
    }

    @Test func commentedContextLineIsNotCollapsed() {
        let a = Annotation(path: "f.go", target: .lines(side: .new, start: 5, end: 5, marker: .context), text: "x")
        let rows = build(bigDiff(), ann: [a])
        #expect(rows.contains(.unified(4)))   // line index 4 = new line 5
        #expect(rows.contains(.comment(a.id)))
    }

    @Test func oldSideCommentGoesAfterRemovedLine() {
        let a = Annotation(path: "f.go", target: .lines(side: .old, start: 21, end: 21, marker: .removed), text: "x")
        let rows = build(bigDiff(), mode: .split, ann: [a])
        let i = rows.firstIndex(of: .split(left: 20, right: 21))!
        #expect(rows[i + 1] == .comment(a.id))
    }

    @Test func fileCommentsAndFileDraftAtTop() {
        let a = Annotation(path: "f.go", target: .file, text: "x")
        let rows = build(bigDiff(), ann: [a], draft: DraftTarget(path: "f.go", target: .file, anchor: []))
        #expect(Array(rows.prefix(3)) == [.fileHeader, .comment(a.id), .editor])
    }

    @Test func editingHidesTheCardAndShowsEditorInPlace() {
        let a = Annotation(path: "f.go", target: .lines(side: .new, start: 21, end: 21, marker: .added), text: "x")
        let d = DraftTarget(path: "f.go", target: a.target, anchor: ["new"], editing: a.id, text: "x")
        let rows = build(bigDiff(), ann: [a], draft: d)
        #expect(!rows.contains(.comment(a.id)))
        let i = rows.firstIndex(of: .unified(21))!
        #expect(rows[i + 1] == .editor)
    }

    @Test func staleCommentWithoutLineShownAtTop() {
        let a = Annotation(path: "f.go", target: .lines(side: .new, start: 999, end: 999, marker: .added), text: "x", stale: true)
        let rows = build(bigDiff(), ann: [a])
        #expect(rows[1] == .comment(a.id))
    }

    @Test func emptyBinaryDiffHasOnlyHeader() {
        #expect(build(FileDiff(change: change, lines: [], isBinary: true)) == [.fileHeader])
    }

    @Test func anchorCollectsSideLinesInRange() {
        let d = bigDiff()
        #expect(AnchorBuilder.anchor(for: .lines(side: .new, start: 20, end: 22, marker: .added), in: d) == ["c20", "new", "c22"])
        #expect(AnchorBuilder.anchor(for: .lines(side: .old, start: 21, end: 21, marker: .removed), in: d) == ["old"])
        #expect(AnchorBuilder.anchor(for: .file, in: d).isEmpty)
    }
}

@Suite struct CollapsedSearchTests {
    let change = FileChange(path: "f.go", status: .modified)
    func bigDiff() -> FileDiff {
        var lines: [DiffLine] = (1...20).map { (i: Int) in DiffLine(kind: .context, oldNumber: i, newNumber: i, text: "c\(i)") }
        lines.append(DiffLine(kind: .removed, oldNumber: 21, newNumber: nil, text: "old"))
        lines.append(DiffLine(kind: .added, oldNumber: nil, newNumber: 21, text: "new"))
        lines += (22...41).map { (i: Int) in DiffLine(kind: .context, oldNumber: i, newNumber: i, text: "c\(i)") }
        return FileDiff(change: change, lines: lines)
    }

    @Test func findsTheFoldThatHidesALine() {
        let d = bigDiff()
        for mode in [DiffMode.unified, .split] {
            let rows = RowBuilder.build(diff: d, mode: mode, annotations: [], draft: nil, expanded: [], collapseThreshold: 8)
            let lb = RowBuilder.collapsedRun(hiding: 3, rows: rows, lines: d.lines, mode: mode)
            #expect(lb != nil, "\(mode)")
            // expanding it makes the line visible
            let open = RowBuilder.build(diff: d, mode: mode, annotations: [], draft: nil, expanded: [lb!], collapseThreshold: 8)
            #expect(RowBuilder.collapsedRun(hiding: 3, rows: open, lines: d.lines, mode: mode) == nil)
            // a visible line is not hidden
            #expect(RowBuilder.collapsedRun(hiding: 20, rows: rows, lines: d.lines, mode: mode) == nil)
        }
    }
}
