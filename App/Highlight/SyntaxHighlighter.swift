import AppKit
import Highlightr

protocol SyntaxHighlighter: Sendable {
    /// One attributed string per line of `code`; nil → render plain.
    func highlight(_ code: String, path: String, dark: Bool, font: NSFont) -> [NSAttributedString]?
}

/// highlight.js via JavaScriptCore. Highlightr isn't thread-safe, so calls are serialized per instance.
final class HighlightrHighlighter: SyntaxHighlighter, @unchecked Sendable {
    static let shared = HighlightrHighlighter()

    private let lock = NSLock()
    private var engines: [Bool: Highlightr] = [:]

    private func engine(dark: Bool) -> Highlightr? {
        if let e = engines[dark] { return e }
        guard let e = Highlightr() else { return nil }
        _ = e.setTheme(to: dark ? "atom-one-dark" : "xcode")
        engines[dark] = e
        return e
    }

    func highlight(_ code: String, path: String, dark: Bool, font: NSFont) -> [NSAttributedString]? {
        guard let lang = Self.language(for: path) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard let engine = engine(dark: dark), let out = engine.highlight(code, as: lang, fastRender: true) else { return nil }
        let m = NSMutableAttributedString(attributedString: out)
        let full = NSRange(location: 0, length: m.length)
        m.removeAttribute(.backgroundColor, range: full)
        m.addAttribute(.font, value: font, range: full)
        return Self.splitLines(m)
    }

    static func splitLines(_ s: NSAttributedString) -> [NSAttributedString] {
        let ns = s.string as NSString
        var lines: [NSAttributedString] = []
        var start = 0
        while start < ns.length {
            var end = 0, contentsEnd = 0
            ns.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: start, length: 0))
            lines.append(s.attributedSubstring(from: NSRange(location: start, length: contentsEnd - start)))
            start = end
        }
        return lines
    }

    static let extensionMap: [String: String] = [
        "swift": "swift", "go": "go", "py": "python", "js": "javascript", "mjs": "javascript", "cjs": "javascript",
        "jsx": "javascript", "ts": "typescript", "tsx": "typescript", "json": "json", "yml": "yaml", "yaml": "yaml",
        "md": "markdown", "markdown": "markdown", "rs": "rust", "java": "java", "kt": "kotlin", "kts": "kotlin",
        "c": "c", "h": "c", "cc": "cpp", "cpp": "cpp", "cxx": "cpp", "hpp": "cpp", "m": "objectivec", "mm": "objectivec",
        "rb": "ruby", "php": "php", "sh": "bash", "bash": "bash", "zsh": "bash", "sql": "sql", "html": "xml",
        "htm": "xml", "xml": "xml", "plist": "xml", "svg": "xml", "css": "css", "scss": "scss", "less": "less",
        "toml": "ini", "ini": "ini", "cfg": "ini", "lua": "lua", "dart": "dart", "scala": "scala", "cs": "csharp",
        "proto": "protobuf", "graphql": "graphql", "gql": "graphql", "ex": "elixir", "exs": "elixir", "erl": "erlang",
        "hs": "haskell", "clj": "clojure", "r": "r", "pl": "perl", "vue": "xml", "tf": "ini", "gradle": "gradle",
        "zig": "zig", "nix": "nix",
    ]

    static func language(for path: String) -> String? {
        let name = (path as NSString).lastPathComponent.lowercased()
        switch name {
        case "makefile", "gnumakefile": return "makefile"
        case "dockerfile": return "dockerfile"
        case "cmakelists.txt": return "cmake"
        default: break
        }
        if name.hasPrefix("dockerfile") { return "dockerfile" }
        return extensionMap[(name as NSString).pathExtension]
    }
}
