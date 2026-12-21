import Foundation
import Testing
@testable import MDiffCore

@Suite struct AnnotationRelocatorTests {
    let change = FileChange(path: "f.go", status: .modified)

    /// builds a diff where all lines are added (new file), numbered from 1
    func added(_ texts: [String]) -> FileDiff {
        FileDiff(change: change, lines: texts.enumerated().map { DiffLine(kind: .added, oldNumber: nil, newNumber: $0 + 1, text: $1) })
    }

    func lineAnn(_ start: Int, _ end: Int, anchor: [String], side: Side = .new, marker: LineMarker = .added) -> Annotation {
        Annotation(path: "f.go", target: .lines(side: side, start: start, end: end, marker: marker), text: "c", anchor: anchor)
    }

    @Test func shiftsDownWhenLinesInsertedAbove() {
        let texts = (1...20).map { "l\($0)" }
        var newTexts = texts
        newTexts.insert(contentsOf: ["x", "y", "z"], at: 0)
        let out = AnnotationRelocator.relocate([lineAnn(10, 10, anchor: ["l10"])], in: added(newTexts))
        #expect(out[0].target == .lines(side: .new, start: 13, end: 13, marker: .added))
        #expect(!out[0].stale)
    }

    @Test func picksNearestDuplicate() {
        let texts = ["}", "a", "b", "}", "c", "d", "e", "f", "}"]
        let out = AnnotationRelocator.relocate([lineAnn(5, 5, anchor: ["}"])], in: added(texts))
        #expect(out[0].target == .lines(side: .new, start: 4, end: 4, marker: .added))
    }

    @Test func rangeRelocated() {
        let out = AnnotationRelocator.relocate([lineAnn(1, 2, anchor: ["b", "c"])], in: added(["new", "a", "b", "c"]))
        #expect(out[0].target == .lines(side: .new, start: 3, end: 4, marker: .added))
    }

    @Test func rangeRelocatedByEndsWhenMiddleChanged() {
        let out = AnnotationRelocator.relocate([lineAnn(1, 3, anchor: ["b", "c", "d"])], in: added(["new", "b", "CHANGED", "d"]))
        #expect(out[0].target == .lines(side: .new, start: 2, end: 4, marker: .added))
        #expect(!out[0].stale)
    }

    @Test func missingLineBecomesStale() {
        let out = AnnotationRelocator.relocate([lineAnn(7, 7, anchor: ["gone"])], in: added(["a", "b"]))
        #expect(out[0].target == .lines(side: .new, start: 7, end: 7, marker: .added))
        #expect(out[0].stale)
    }

    @Test func fileLevelUntouched() {
        let a = Annotation(path: "f.go", target: .file, text: "x")
        #expect(AnnotationRelocator.relocate([a], in: added(["a"])) == [a])
    }

    @Test func markerRecomputed() {
        let diff = FileDiff(change: change, lines: [DiffLine(kind: .context, oldNumber: 1, newNumber: 1, text: "foo")])
        let out = AnnotationRelocator.relocate([lineAnn(1, 1, anchor: ["foo"])], in: diff)
        #expect(out[0].target == .lines(side: .new, start: 1, end: 1, marker: .context))
    }

    @Test func oldSideMatchesOnlyOldNumberedLines() {
        let diff = FileDiff(change: change, lines: [
            DiffLine(kind: .added, oldNumber: nil, newNumber: 1, text: "dup"),
            DiffLine(kind: .context, oldNumber: 1, newNumber: 2, text: "x"),
            DiffLine(kind: .removed, oldNumber: 2, newNumber: nil, text: "dup"),
        ])
        let out = AnnotationRelocator.relocate([lineAnn(1, 1, anchor: ["dup"], side: .old, marker: .removed)], in: diff)
        #expect(out[0].target == .lines(side: .old, start: 2, end: 2, marker: .removed))
    }

    @Test func staleBecomesFreshWhenFound() {
        var a = lineAnn(1, 1, anchor: ["b"])
        a.stale = true
        let out = AnnotationRelocator.relocate([a], in: added(["a", "b"]))
        #expect(!out[0].stale)
        #expect(out[0].target == .lines(side: .new, start: 2, end: 2, marker: .added))
    }
}

@Suite struct RelocatorNeighbourTests {
    let change = FileChange(path: "f.go", status: .modified)
    func added(_ texts: [String]) -> FileDiff {
        FileDiff(change: change, lines: texts.enumerated().map { DiffLine(kind: .added, oldNumber: nil, newNumber: $0 + 1, text: $1) })
    }

    @Test func editedSingleLineFollowsItsNeighbours() {
        let old = added(["a", "b", "target", "c", "d"])
        let new = added(["new1", "new2", "a", "b", "target EDITED", "c", "d"])
        let ann = Annotation(path: "f.go", target: .lines(side: .new, start: 3, end: 3, marker: .added), text: "x", anchor: ["target"])
        let out = AnnotationRelocator.relocate([ann], from: old, in: new)
        #expect(out[0].target == .lines(side: .new, start: 5, end: 5, marker: .added))
        #expect(!out[0].stale)
    }

    @Test func withoutMatchingNeighboursItStaysStale() {
        let old = added(["a", "target", "c"])
        let new = added(["x", "target EDITED", "y"])
        let ann = Annotation(path: "f.go", target: .lines(side: .new, start: 2, end: 2, marker: .added), text: "x", anchor: ["target"])
        #expect(AnnotationRelocator.relocate([ann], from: old, in: new)[0].stale)
    }

    @Test func reconcilePassesOldDiffs() {
        let old = added(["a", "t", "c"])
        let new = added(["z", "a", "t2", "c"])
        let ann = Annotation(path: "f.go", target: .lines(side: .new, start: 2, end: 2, marker: .added), text: "x", anchor: ["t"])
        let out = ReloadPlanner.reconcile([ann], oldDiffs: ["f.go": old], newDiffs: ["f.go": new], presentPaths: ["f.go"])
        #expect(out[0].target == .lines(side: .new, start: 3, end: 3, marker: .added))
    }
}
