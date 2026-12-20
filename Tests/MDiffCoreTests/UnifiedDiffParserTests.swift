import Testing
@testable import MDiffCore

@Suite struct UnifiedDiffParserTests {
    let header = "diff --git a/f b/f\nindex 1..2 100644\n--- a/f\n+++ b/f\n"

    @Test func parsesFullFileDiff() {
        let r = UnifiedDiffParser.parse(header + "@@ -1,3 +1,3 @@\n a\n-b\n+B\n c\n")
        #expect(r.lines == [
            DiffLine(kind: .context, oldNumber: 1, newNumber: 1, text: "a"),
            DiffLine(kind: .removed, oldNumber: 2, newNumber: nil, text: "b"),
            DiffLine(kind: .added, oldNumber: nil, newNumber: 2, text: "B"),
            DiffLine(kind: .context, oldNumber: 3, newNumber: 3, text: "c"),
        ])
        #expect(!r.isBinary)
    }

    @Test func ignoresNoNewlineMarker() {
        let r = UnifiedDiffParser.parse(header + "@@ -1 +1 @@\n-a\n\\ No newline at end of file\n+b\n\\ No newline at end of file\n")
        #expect(r.lines.count == 2)
    }

    @Test func stripsCR() {
        let r = UnifiedDiffParser.parse(header + "@@ -0,0 +1 @@\n+x\r\n")
        #expect(r.lines == [DiffLine(kind: .added, oldNumber: nil, newNumber: 1, text: "x")])
    }

    @Test func detectsBinary() {
        let r = UnifiedDiffParser.parse("diff --git a/x.png b/x.png\nindex 1..2\nBinary files a/x.png and b/x.png differ\n")
        #expect(r.isBinary)
        #expect(r.lines.isEmpty)
    }

    @Test func multipleHunksKeepNumbers() {
        let r = UnifiedDiffParser.parse(header + "@@ -1,1 +1,1 @@\n a\n@@ -10,1 +10,2 @@\n j\n+k\n")
        #expect(r.lines.map(\.oldNumber) == [1, 10, nil])
        #expect(r.lines.map(\.newNumber) == [1, 10, 11])
    }

    @Test func emptyInput() {
        let r = UnifiedDiffParser.parse("")
        #expect(r.lines.isEmpty)
        #expect(!r.isBinary)
    }
}
