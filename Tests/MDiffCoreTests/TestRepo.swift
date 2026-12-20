import Foundation
@testable import MDiffCore

/// Temporary git repository for integration tests.
struct TestRepo {
    let path: String

    init(git: Bool = true) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mdiff-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        path = dir.resolvingSymlinksInPath().path
        if git {
            try sh("init", "-q", "-b", "main")
            try sh("config", "user.email", "t@t")
            try sh("config", "user.name", "t")
        }
    }

    @discardableResult
    func sh(_ args: String...) throws -> String { try ProcessGitRunner().run(args, cwd: path) }

    func write(_ rel: String, _ content: String) throws {
        let url = URL(fileURLWithPath: path).appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    func commitAll(_ msg: String = "c") throws {
        try sh("add", "-A")
        try sh("commit", "-q", "-m", msg)
    }

    func request(base: String? = nil, against: String? = nil, staged: Bool = false, allFiles: Bool = false,
                 exclude: [String] = [], only: [String] = []) -> ReviewRequest {
        ReviewRequest(cwd: path, base: base, against: against, staged: staged, allFiles: allFiles,
                      exclude: exclude, only: only, title: nil)
    }
}
