import Foundation

public enum ReloadPlanner {
    /// Brings annotations up to date after files changed on disk (spec §7.6):
    /// files with a fresh diff → relocate; files no longer in the review → line comments become stale.
    public static func reconcile(_ annotations: [Annotation], newDiffs: [String: FileDiff], presentPaths: Set<String>) -> [Annotation] {
        var result = annotations
        for path in Set(annotations.map(\.path)) {
            let idx = result.indices.filter { result[$0].path == path }
            if let d = newDiffs[path] {
                let moved = AnnotationRelocator.relocate(idx.map { result[$0] }, in: d)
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
