import Foundation
import Testing
@testable import MDiffCore

@Suite struct ReloadTests {
    func diff(_ path: String, _ texts: [String]) -> FileDiff {
        FileDiff(change: FileChange(path: path, status: .modified),
                 lines: texts.enumerated().map { DiffLine(kind: .added, oldNumber: nil, newNumber: $0 + 1, text: $1) })
    }

    @Test func relocatesPerFileAndMarksVanishedFilesStale() {
        let a = Annotation(path: "a.go", target: .lines(side: .new, start: 1, end: 1, marker: .added), text: "x", anchor: ["foo"])
        let b = Annotation(path: "gone.go", target: .lines(side: .new, start: 3, end: 3, marker: .added), text: "y", anchor: ["bar"])
        let f = Annotation(path: "gone.go", target: .file, text: "z")
        let out = ReloadPlanner.reconcile([a, b, f], newDiffs: ["a.go": diff("a.go", ["new", "foo"])], presentPaths: ["a.go"])
        #expect(out[0].target == .lines(side: .new, start: 2, end: 2, marker: .added))
        #expect(out[1].stale)
        #expect(out[1].target == b.target)
        #expect(out[2] == f)   // file-level comments never go stale
    }

    @Test func fileStillPresentButNotReloadedIsUntouched() {
        let a = Annotation(path: "a.go", target: .lines(side: .new, start: 1, end: 1, marker: .added), text: "x", anchor: ["foo"])
        #expect(ReloadPlanner.reconcile([a], newDiffs: [:], presentPaths: ["a.go"]) == [a])
    }

    @Test func orderPreserved() {
        let a = Annotation(path: "b.go", target: .file, text: "1")
        let b = Annotation(path: "a.go", target: .file, text: "2")
        #expect(ReloadPlanner.reconcile([a, b], newDiffs: [:], presentPaths: ["a.go", "b.go"]).map(\.text) == ["1", "2"])
    }

    @Test func watchFilterIgnoresGitInternals() {
        let root = "/r"
        #expect(WatchFilter.isRelevant("/r/src/a.go", root: root))
        #expect(!WatchFilter.isRelevant("/r/.git/objects/ab/cdef", root: root))
        #expect(WatchFilter.isRelevant("/r/.git/index", root: root))
        #expect(WatchFilter.isRelevant("/r/.git/HEAD", root: root))
        #expect(!WatchFilter.isRelevant("/r/.git/index.lock", root: root))
        #expect(!WatchFilter.isRelevant("/r/.git", root: root))
        #expect(!WatchFilter.isRelevant("/other/x", root: root))
        #expect(!WatchFilter.isRelevant("/r/.DS_Store", root: root))
    }

    @Test func watchFilterTreatsPrivateVarAsVar() {
        #expect(WatchFilter.isRelevant("/private/var/folders/x/a.go", root: "/var/folders/x"))
        #expect(WatchFilter.isRelevant("/var/folders/x/a.go", root: "/private/var/folders/x"))
        #expect(WatchFilter.isRelevant("/private/tmp/r/a.go", root: "/tmp/r"))
    }
}
