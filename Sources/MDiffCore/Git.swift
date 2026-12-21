import Foundation

public enum MDiffError: Error, Equatable, CustomStringConvertible {
    case git(String)
    case notARepository(String)
    case usage(String)
    case sessionNotFound(String)

    public var description: String {
        switch self {
        case .git(let m): return "git error: \(m)"
        case .notARepository(let p): return "not a git repository: \(p) (use --only to review files outside git)"
        case .usage(let m): return m
        case .sessionNotFound(let id): return "session not found: \(id)"
        }
    }
}

public protocol GitRunner: Sendable {
    func run(_ args: [String], cwd: String) throws -> String
}

public struct ProcessGitRunner: GitRunner {
    public init() {}

    public func run(_ args: [String], cwd: String) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["git"] + args
        p.currentDirectoryURL = URL(fileURLWithPath: cwd)
        var env = ProcessInfo.processInfo.environment
        env["GIT_OPTIONAL_LOCKS"] = "0"
        env["GIT_PAGER"] = "cat"
        env["GIT_LITERAL_PATHSPECS"] = "1"   // file names like app/[id]/page.ts must not glob-match others
        p.environment = env
        // stderr goes to a temp file: draining a second pipe concurrently needs a thread,
        // and GCD/cooperative pools can be exhausted by callers blocking on us.
        let errURL = FileManager.default.temporaryDirectory.appendingPathComponent("mdiff-git-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: errURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: errURL) }
        let errHandle = try FileHandle(forWritingTo: errURL)
        defer { try? errHandle.close() }
        let out = Pipe()
        p.standardOutput = out
        p.standardError = errHandle
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { throw MDiffError.git("cannot run git: \(error.localizedDescription)") }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let errData = (try? Data(contentsOf: errURL)) ?? Data()

        if p.terminationStatus != 0 {
            let msg = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw MDiffError.git(msg.isEmpty ? "git \(args.joined(separator: " ")) failed" : msg)
        }
        return String(decoding: outData, as: UTF8.self)
    }
}
