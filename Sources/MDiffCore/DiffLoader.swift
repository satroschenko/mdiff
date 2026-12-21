import Foundation

public struct ReviewRequest: Codable, Equatable, Sendable {
    public var cwd: String
    public var base: String?
    public var against: String?
    public var staged: Bool
    public var allFiles: Bool
    public var exclude: [String]
    public var only: [String]
    public var title: String?

    public init(cwd: String, base: String? = nil, against: String? = nil, staged: Bool = false, allFiles: Bool = false,
                exclude: [String] = [], only: [String] = [], title: String? = nil) {
        self.cwd = cwd
        self.base = base
        self.against = against
        self.staged = staged
        self.allFiles = allFiles
        self.exclude = exclude
        self.only = only
        self.title = title
    }
}

public struct DiffLoader: Sendable {
    let git: GitRunner

    public init(git: GitRunner = ProcessGitRunner()) { self.git = git }

    public func repoRoot(cwd: String) -> String? {
        guard let out = try? git.run(["rev-parse", "--show-toplevel"], cwd: cwd) else { return nil }
        let root = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return root.isEmpty ? nil : root
    }

    private func baseArgs(_ r: ReviewRequest, root: String) -> [String] {
        var a = ["diff", "--no-color", "--no-ext-diff"]
        if r.staged { a.append("--cached") }
        let refs = [r.base, r.against].compactMap { $0 }
        if refs.isEmpty && !r.staged {
            // spec §5.1: no ref = working tree vs HEAD (staged + unstaged); a repo without commits has no HEAD
            if hasHead(root) { a.append("HEAD") } else { a.append("--cached") }
        }
        return a + refs
    }

    private func hasHead(_ root: String) -> Bool {
        (try? git.run(["rev-parse", "--verify", "--quiet", "HEAD"], cwd: root)) != nil
    }

    public func files(for r: ReviewRequest) throws -> [FileChange] {
        guard let root = repoRoot(cwd: r.cwd) else {
            if r.only.isEmpty { throw MDiffError.notARepository(r.cwd) }
            return r.only.map { FileChange(path: $0, status: .contextOnly) }.sorted { $0.path < $1.path }
        }

        var changed = try parseNameStatus(git.run(baseArgs(r, root: root) + ["--name-status", "-z", "-M"], cwd: root))

        if r.allFiles {
            let tracked = try git.run(["ls-files", "-z"], cwd: root).split(separator: "\0").map(String.init)
            let known = Set(changed.map(\.path))
            changed += tracked.filter { !known.contains($0) }.map { FileChange(path: $0, status: .contextOnly) }
        }

        if !r.only.isEmpty {
            let byPath = Dictionary(changed.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
            changed = r.only.map { given in
                if let rel = relativeToRoot(given, cwd: r.cwd, root: root), let c = byPath[rel] { return c }
                return FileChange(path: given, status: .contextOnly)
            }
        }

        if !r.exclude.isEmpty {
            changed = changed.filter { f in !r.exclude.contains { f.path.hasPrefix($0) } }
        }
        return changed.sorted { $0.path < $1.path }
    }

    public func diff(for f: FileChange, request r: ReviewRequest) throws -> FileDiff {
        if f.status == .contextOnly { return try contextDiff(f, request: r) }
        guard let root = repoRoot(cwd: r.cwd) else { throw MDiffError.notARepository(r.cwd) }
        var args = baseArgs(r, root: root) + ["-M", "-U1000000", "--"]
        if let old = f.oldPath { args.append(old) }
        args.append(f.path)
        let parsed = UnifiedDiffParser.parse(try git.run(args, cwd: root))
        if parsed.lines.isEmpty && !parsed.isBinary && f.status == .renamed {
            // pure rename: git emits no hunks, show the new content as context
            return FileDiff(change: f, lines: contextLines(try newSideContent(f.path, request: r, root: root)))
        }
        return FileDiff(change: f, lines: parsed.lines, isBinary: parsed.isBinary)
    }

    private func newSideContent(_ path: String, request r: ReviewRequest, root: String) throws -> String {
        if let against = r.against { return try git.run(["show", "\(against):\(path)"], cwd: root) }
        // a range ref (a..b / a...b) ends at b, or HEAD when b is omitted
        if let base = r.base, let range = base.range(of: "..") {
            var end = String(base[range.upperBound...])
            if end.hasPrefix(".") { end.removeFirst() }
            return try git.run(["show", "\(end.isEmpty ? "HEAD" : end):\(path)"], cwd: root)
        }
        if r.staged { return try git.run(["show", ":\(path)"], cwd: root) }
        return (try? String(contentsOfFile: root + "/" + path, encoding: .utf8)) ?? ""
    }

    private func contextLines(_ text: String) -> [DiffLine] {
        var raw = text.components(separatedBy: "\n")
        if raw.last == "" { raw.removeLast() }
        return raw.enumerated().map { i, s in
            DiffLine(kind: .context, oldNumber: i + 1, newNumber: i + 1, text: s.hasSuffix("\r") ? String(s.dropLast()) : s)
        }
    }

    // MARK: - helpers

    private func parseNameStatus(_ out: String) -> [FileChange] {
        var tokens = out.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)[...]
        var result: [FileChange] = []
        while let status = tokens.popFirst() {
            guard let code = status.first else { continue }
            switch code {
            case "R", "C":
                guard let old = tokens.popFirst(), let new = tokens.popFirst() else { break }
                result.append(code == "R" ? FileChange(path: new, oldPath: old, status: .renamed)
                                          : FileChange(path: new, status: .added))
            case "A":
                if let p = tokens.popFirst() { result.append(FileChange(path: p, status: .added)) }
            case "D":
                if let p = tokens.popFirst() { result.append(FileChange(path: p, status: .deleted)) }
            default:
                if let p = tokens.popFirst() { result.append(FileChange(path: p, status: .modified)) }
            }
        }
        return result
    }

    private func absolute(_ path: String, cwd: String) -> URL {
        let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : URL(fileURLWithPath: cwd).appendingPathComponent(path)
        return url.standardizedFileURL.resolvingSymlinksInPath()
    }

    private func relativeToRoot(_ given: String, cwd: String, root: String) -> String? {
        let abs = absolute(given, cwd: cwd).path
        let rootPath = URL(fileURLWithPath: root).resolvingSymlinksInPath().path
        guard abs.hasPrefix(rootPath + "/") else { return nil }
        return String(abs.dropFirst(rootPath.count + 1))
    }

    private func contextDiff(_ f: FileChange, request r: ReviewRequest) throws -> FileDiff {
        var url = absolute(f.path, cwd: r.cwd)
        if !FileManager.default.fileExists(atPath: url.path), let root = repoRoot(cwd: r.cwd) {
            url = absolute(f.path, cwd: root)
        }
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw MDiffError.git("cannot read \(f.path): \(error.localizedDescription)") }
        if data.prefix(8000).contains(0) { return FileDiff(change: f, lines: [], isBinary: true) }
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        return FileDiff(change: f, lines: contextLines(text))
    }
}
