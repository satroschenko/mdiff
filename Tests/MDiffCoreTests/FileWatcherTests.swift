import Foundation
import Testing
@testable import MDiffCore

@Suite(.serialized) struct FileWatcherTests {
    @Test func reportsWritesInsideRoot() async throws {
        let dir = try TestRepo(git: false)
        let hit = Flag(false)
        let w = FileWatcher(roots: [dir.path]) { hit.value = true }
        #expect(w != nil)
        try await Task.sleep(for: .milliseconds(300))
        try dir.write("a.txt", "x")
        for _ in 0..<40 where !hit.value { try await Task.sleep(for: .milliseconds(100)) }
        #expect(hit.value)
        w?.stop()
    }

    @Test func ignoresGitObjectWrites() async throws {
        let dir = try TestRepo(git: false)
        try FileManager.default.createDirectory(atPath: dir.path + "/.git/objects", withIntermediateDirectories: true)
        let hit = Flag(false)
        let w = FileWatcher(roots: [dir.path]) { hit.value = true }
        try await Task.sleep(for: .milliseconds(300))
        try dir.write(".git/objects/blob", "x")
        try await Task.sleep(for: .milliseconds(1500))
        #expect(!hit.value)
        w?.stop()
    }
}

@Suite(.serialized) struct FileWatcherFilterTests {
    @Test func filterCanRejectChanges() async throws {
        let dir = try TestRepo(git: false)
        let hit = Flag(false)
        let w = FileWatcher(roots: [dir.path], filter: { _ in [] }) { hit.value = true }
        try await Task.sleep(for: .milliseconds(300))
        try dir.write("a.txt", "x")
        try await Task.sleep(for: .milliseconds(1500))
        #expect(!hit.value)
        w?.stop()
    }
}
