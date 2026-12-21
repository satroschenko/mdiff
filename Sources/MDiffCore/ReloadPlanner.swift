import Foundation

public enum ReloadPlanner {
    /// Brings annotations up to date after files changed on disk (spec §7.6):
    /// files with a fresh diff → relocate; files no longer in the review → line comments become stale.
    public static func reconcile(_ annotations: [Annotation], oldDiffs: [String: FileDiff] = [:], newDiffs: [String: FileDiff],
                                 presentPaths: Set<String>) -> [Annotation] {
        var result = annotations
        for path in Set(annotations.map(\.path)) {
            let idx = result.indices.filter { result[$0].path == path }
            if let d = newDiffs[path] {
                let moved = AnnotationRelocator.relocate(idx.map { result[$0] }, from: oldDiffs[path], in: d)
                for (k, i) in idx.enumerated() { result[i] = moved[k] }
            } else if !presentPaths.contains(path) {
                for i in idx {
                    if case .lines = result[i].target { result[i].stale = true }
                }
            }
        }
        return result
    }
}

public enum WatchFilter {
    /// Is a changed path relevant to a review rooted at `root`? Ignores git internals except index/HEAD.
    public static func isRelevant(_ path: String, root: String) -> Bool {
        let path = normalize(path), root = normalize(root)
        let prefix = root.hasSuffix("/") ? root : root + "/"
        guard path.hasPrefix(prefix) else { return false }
        let rel = String(path.dropFirst(prefix.count))
        if rel == ".git" || rel.hasPrefix(".git/") { return rel == ".git/index" || rel == ".git/HEAD" }
        if (rel as NSString).lastPathComponent == ".DS_Store" { return false }
        return true
    }

    /// FSEvents reports /private/var/..., Foundation often gives /var/...: compare without the /private prefix
    static func normalize(_ p: String) -> String {
        for top in ["/private/var/", "/private/tmp/", "/private/etc/"] where p.hasPrefix(top) {
            return String(p.dropFirst("/private".count))
        }
        return p
    }
}

public enum GitIgnore {
    /// Paths (absolute, inside `root`) that git does not ignore. On any git error, keeps everything.
    public static func unignored(_ paths: [String], root: String, git: GitRunner) -> [String] {
        guard !paths.isEmpty else { return [] }
        let r = WatchFilter.normalize(root)
        let prefix = r.hasSuffix("/") ? r : r + "/"
        let rel = paths.map { p -> String in
            let n = WatchFilter.normalize(p)
            return n.hasPrefix(prefix) ? String(n.dropFirst(prefix.count)) : n
        }
        // exit status 1 = nothing ignored → git throws; treat any failure as "nothing ignored"
        // tracked files are never reported as ignored, so edits to them always count
        guard let out = try? git.run(["--no-literal-pathspecs", "-c", "core.quotePath=false", "check-ignore", "--"] + rel, cwd: root) else { return paths }
        let ignored = Set(out.split(separator: "\n").map(String.init))
        return zip(paths, rel).filter { !ignored.contains($0.1) }.map(\.0)
    }
}
