import Foundation
import Testing
@testable import MDiffCore

@Suite struct DiffLoaderTests {
    let loader = DiffLoader()

    @Test func uncommittedModifiedFile() throws {
        let r = try TestRepo()
        try r.write("a.txt", "one\ntwo\n"); try r.commitAll()
        try r.write("a.txt", "one\nTWO\n")
        let req = r.request()
        let files = try loader.files(for: req)
        #expect(files == [FileChange(path: "a.txt", status: .modified)])
        let d = try loader.diff(for: files[0], request: req)
        #expect(d.lines.filter { $0.kind == .removed }.map(\.text) == ["two"])
        #expect(d.lines.filter { $0.kind == .added }.map(\.text) == ["TWO"])
    }

    @Test func stagedOnly() throws {
        let r = try TestRepo()
        try r.write("a.txt", "a\n"); try r.write("b.txt", "b\n"); try r.commitAll()
        try r.write("a.txt", "A\n"); try r.sh("add", "a.txt")
        try r.write("b.txt", "B\n")
        #expect(try loader.files(for: r.request(staged: true)).map(\.path) == ["a.txt"])
    }

    @Test func twoRefs() throws {
        let r = try TestRepo()
        try r.write("a.txt", "a\n"); try r.commitAll()
        try r.write("b.txt", "b\n"); try r.commitAll()
        let files = try loader.files(for: r.request(base: "HEAD~1", against: "HEAD"))
        #expect(files == [FileChange(path: "b.txt", status: .added)])
    }

    @Test func renameWithSpaces() throws {
        let r = try TestRepo()
        try r.write("old name.txt", "same content here\nline2\nline3\n"); try r.commitAll()
        try r.sh("mv", "old name.txt", "new näme.txt"); try r.commitAll()
        let req = r.request(base: "HEAD~1")
        let files = try loader.files(for: req)
        #expect(files == [FileChange(path: "new näme.txt", oldPath: "old name.txt", status: .renamed)])
        let d = try loader.diff(for: files[0], request: req)
        #expect(d.lines.count == 3)
        #expect(d.lines.allSatisfy { $0.kind == .context })
    }

    @Test func deletedFile() throws {
        let r = try TestRepo()
        try r.write("a.txt", "x\ny\n"); try r.commitAll()
        try FileManager.default.removeItem(atPath: r.path + "/a.txt")
        let req = r.request()
        let files = try loader.files(for: req)
        #expect(files == [FileChange(path: "a.txt", status: .deleted)])
        #expect(try loader.diff(for: files[0], request: req).lines.allSatisfy { $0.kind == .removed })
    }

    @Test func binaryFile() throws {
        let r = try TestRepo()
        try Data([0, 1, 2, 0, 255]).write(to: URL(fileURLWithPath: r.path + "/x.bin")); try r.commitAll()
        try Data([0, 9, 9, 0, 255]).write(to: URL(fileURLWithPath: r.path + "/x.bin"))
        let req = r.request()
        let files = try loader.files(for: req)
        #expect(try loader.diff(for: files[0], request: req).isBinary)
    }

    @Test func allFilesMarksUnchangedAsContext() throws {
        let r = try TestRepo()
        try r.write("a.txt", "a\n"); try r.write("b.txt", "b\n"); try r.commitAll()
        try r.write("a.txt", "A\n")
        let req = r.request(allFiles: true)
        let files = try loader.files(for: req)
        #expect(files == [FileChange(path: "a.txt", status: .modified), FileChange(path: "b.txt", status: .contextOnly)])
        let d = try loader.diff(for: files[1], request: req)
        #expect(d.lines == [DiffLine(kind: .context, oldNumber: 1, newNumber: 1, text: "b")])
    }

    @Test func excludePrefix() throws {
        let r = try TestRepo()
        try r.write("docs/x.md", "a\n"); try r.write("src/y.go", "b\n"); try r.commitAll()
        try r.write("docs/x.md", "A\n"); try r.write("src/y.go", "B\n")
        #expect(try loader.files(for: r.request(exclude: ["docs/"])).map(\.path) == ["src/y.go"])
    }

    @Test func onlyOutsideRepo() throws {
        let dir = try TestRepo(git: false)
        try dir.write("plan.md", "# Plan\n\nstep\n")
        let req = dir.request(only: [dir.path + "/plan.md"])
        let files = try loader.files(for: req)
        #expect(files == [FileChange(path: dir.path + "/plan.md", status: .contextOnly)])
        let d = try loader.diff(for: files[0], request: req)
        #expect(d.lines.map(\.newNumber) == [1, 2, 3])
        #expect(d.lines.map(\.text) == ["# Plan", "", "step"])
    }

    @Test func onlyFiltersChangedFiles() throws {
        let r = try TestRepo()
        try r.write("a.txt", "a\n"); try r.write("b.txt", "b\n"); try r.commitAll()
        try r.write("a.txt", "A\n"); try r.write("b.txt", "B\n")
        #expect(try loader.files(for: r.request(only: ["b.txt"])) == [FileChange(path: "b.txt", status: .modified)])
    }

    @Test func notARepoWithoutOnly() throws {
        let dir = try TestRepo(git: false)
        #expect(throws: MDiffError.notARepository(dir.path)) { try loader.files(for: dir.request()) }
    }

    @Test func badRefThrowsGitError() throws {
        let r = try TestRepo()
        try r.write("a.txt", "a\n"); try r.commitAll()
        #expect {
            try loader.files(for: r.request(base: "nope-ref"))
        } throws: { e in
            if case MDiffError.git = e { return true }
            return false
        }
    }
}
