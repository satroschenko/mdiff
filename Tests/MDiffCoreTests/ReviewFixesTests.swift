import Foundation
import Testing
@testable import MDiffCore

@Suite struct ReviewFixesTests {
    // #1 huge lines
    @Test func intraLineSkipsHugeLines() {
        let big = String(repeating: "a b ", count: 2000)   // 8000 chars
        let clock = ContinuousClock()
        let t0 = clock.now
        let r = IntraLineDiff.changes(old: big, new: big + "x")
        #expect(r.old.isEmpty && r.new.isEmpty)
        #expect(clock.now - t0 < .milliseconds(50))
    }

    @Test func displayTextTruncatesVeryLongLines() {
        let long = String(repeating: "x", count: 5000)
        let d = DisplayText.make(long)
        #expect(d.utf16.count < 2100)
        #expect(d.hasSuffix("… (3000 more characters)"))
        #expect(DisplayText.make("a\tb") == "a    b")
    }

    // #2 highlighted line splitting
    @Test func attributedSplitOnlyOnNewline() {
        let s = NSAttributedString(string: "a\u{2028}b\nc\rd\ne")
        #expect(AttributedLines.split(s).map(\.string) == ["a\u{2028}b", "c\rd", "e"])
        #expect(AttributedLines.split(NSAttributedString(string: "x\n")).map(\.string) == ["x"])
        #expect(AttributedLines.split(NSAttributedString(string: "x\n\ny")).map(\.string) == ["x", "", "y"])
    }

    // #3 default compares with HEAD (includes staged)
    @Test func defaultReviewIncludesStagedChanges() throws {
        let r = try TestRepo()
        try r.write("a.txt", "a\n"); try r.write("s.txt", "s\n"); try r.commitAll()
        try r.write("s.txt", "S\n"); try r.sh("add", "s.txt")
        try r.write("a.txt", "A\n")
        #expect(try DiffLoader().files(for: r.request()).map(\.path) == ["a.txt", "s.txt"])
    }

    @Test func defaultReviewWorksWithoutCommits() throws {
        let r = try TestRepo()
        try r.write("new.txt", "n\n"); try r.sh("add", "new.txt")
        #expect(try DiffLoader().files(for: r.request()).map(\.path) == ["new.txt"])
    }

    // #4 committing a pending draft
    @Test func pendingDraftBecomesAnnotation() {
        let d = DraftTarget(path: "f.go", target: .lines(side: .new, start: 3, end: 3, marker: .added), anchor: ["x"])
        let a = DraftCommit.annotation(from: d, text: "  note \n", existing: [])
        #expect(a?.text == "note")
        #expect(a?.anchor == ["x"])
        #expect(DraftCommit.annotation(from: d, text: "   ", existing: []) == nil)
    }

    @Test func pendingEditUpdatesExisting() {
        let old = Annotation(path: "f.go", target: .file, text: "old")
        let d = DraftTarget(path: "f.go", target: .file, anchor: [], editing: old.id, text: "old")
        let a = DraftCommit.annotation(from: d, text: "new", existing: [old])
        #expect(a?.id == old.id)
        #expect(a?.text == "new")
    }

    // #5 shift-click extends a draft
    @Test func extendDraftToClickedLine() {
        let lines = (1...6).map { (i: Int) in DiffLine(kind: .added, oldNumber: nil, newNumber: i, text: "l\(i)") }
        let diff = FileDiff(change: FileChange(path: "f", status: .added), lines: lines)
        let start = AnnotationTarget.lines(side: .new, start: 2, end: 2, marker: .added)
        #expect(RangeRules.extend(start, toLine: 4, in: diff) == .lines(side: .new, start: 2, end: 5, marker: .added))
        #expect(RangeRules.extend(start, toLine: 0, in: diff) == .lines(side: .new, start: 1, end: 2, marker: .added))
        #expect(RangeRules.extend(.file, toLine: 1, in: diff) == nil)
    }

    // #7 literal pathspecs + parser stops at the next file
    @Test func parserStopsAtSecondFileHeader() {
        let raw = "diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n+b\ndiff --git a/y b/y\n--- a/y\n+++ b/y\n@@ -1 +1 @@\n-c\n+d\n"
        #expect(UnifiedDiffParser.parse(raw).lines.map(\.text) == ["a", "b"])
    }

    @Test func globCharactersInPathAreLiteral() throws {
        let r = try TestRepo()
        try r.write("app/[id]/p.ts", "1\n"); try r.write("app/i/p.ts", "2\n"); try r.commitAll()
        try r.write("app/[id]/p.ts", "1x\n"); try r.write("app/i/p.ts", "2x\n")
        let req = r.request()
        let f = try DiffLoader().files(for: req).first { $0.path == "app/[id]/p.ts" }!
        #expect(try DiffLoader().diff(for: f, request: req).lines.map(\.text) == ["1", "1x"])
    }
}

@Suite struct DeferredFixesTests {
    let loader = DiffLoader()

    @Test func pureRenameInRangeShowsCommittedContentNotWorktree() throws {
        let r = try TestRepo()
        try r.write("old.txt", "one\ntwo\n"); try r.commitAll()
        try r.sh("mv", "old.txt", "new.txt"); try r.commitAll()
        try r.write("new.txt", "worktree edit\n")   // uncommitted; must not leak into HEAD~1..HEAD
        for base in ["HEAD~1..HEAD", "HEAD~1...HEAD"] {
            let req = r.request(base: base)
            let files = try loader.files(for: req)
            #expect(files.map(\.path) == ["new.txt"])
            let d = try loader.diff(for: files[0], request: req)
            #expect(d.lines.map(\.text) == ["one", "two"], "\(base)")
        }
    }
}
