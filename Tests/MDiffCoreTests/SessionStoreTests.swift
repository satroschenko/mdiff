import Foundation
import Testing
@testable import MDiffCore

func tempStore() throws -> SessionStore {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mdiff-store-\(UUID().uuidString)")
    return SessionStore(root: dir)
}

@Suite struct SessionStoreTests {
    let req = ReviewRequest(cwd: "/tmp/repo", base: "main")

    @Test func createThenInfoRoundTrips() throws {
        let s = try tempStore()
        let info = try s.create(req)
        #expect(info.id.count == 8)
        #expect(info.id.allSatisfy { "0123456789abcdef".contains($0) })
        let back = try s.info(info.id)
        #expect(back.request == req)
        #expect(back.status == .open)
    }

    @Test func statusUpdate() throws {
        let s = try tempStore()
        let id = try s.create(req).id
        try s.setStatus(id, .done)
        #expect(try s.info(id).status == .done)
    }

    @Test func saveAnnotationsWritesMarkdown() throws {
        let s = try tempStore()
        let id = try s.create(req).id
        let a = [Annotation(path: "a.go", target: .file, text: "hi")]
        try s.saveAnnotations(id, a)
        #expect(try s.annotations(id) == a)
        #expect(try String(contentsOf: s.markdownURL(id), encoding: .utf8) == AnnotationFormatter.format(a))
    }

    @Test func newSessionHasEmptyMarkdown() throws {
        let s = try tempStore()
        let id = try s.create(req).id
        #expect(try s.annotations(id).isEmpty)
        #expect(try String(contentsOf: s.markdownURL(id), encoding: .utf8) == "")
    }

    @Test func unknownIdThrows() throws {
        let s = try tempStore()
        #expect(throws: MDiffError.sessionNotFound("deadbeef")) { try s.info("deadbeef") }
    }

    @Test func sessionsAreIsolated() throws {
        let s = try tempStore()
        let a = try s.create(req).id, b = try s.create(req).id
        #expect(a != b)
        try s.saveAnnotations(a, [Annotation(path: "x", target: .file, text: "only a")])
        #expect(try s.annotations(b).isEmpty)
    }

    @Test func listNewestFirst() throws {
        let s = try tempStore()
        let a = try s.create(req).id
        Thread.sleep(forTimeInterval: 0.01)
        let b = try s.create(req).id
        #expect(try s.list().map(\.id) == [b, a])
    }
}
