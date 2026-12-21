import AppKit
import JavaScriptCore
import MDiffCore

/// A highlight.js theme plus the diff colors derived from it.
struct CodeTheme: @unchecked Sendable {
    let name: String
    let css: HighlightTheme
    let palette: DiffPalette
}

/// Syntax highlighting with highlight.js (run in JavaScriptCore) and highlight.js CSS themes.
/// highlight.js and its ~270 themes come from the Highlightr package's resource bundle; the CSS is parsed
/// by MDiffCore.HighlightTheme. JSContext isn't thread-safe, so every call goes through one lock.
final class HighlightrHighlighter: @unchecked Sendable {
    static let shared = HighlightrHighlighter()

    static let defaultLightTheme = "github"
    static let defaultDarkTheme = "github-dark"

    private let lock = NSLock()
    private var context: JSContext?
    private var hljs: JSValue?
    private var themes: [String: CodeTheme] = [:]
    private var catalog: [(name: String, isDark: Bool)]?
    private let resources: Bundle? = {
        if let url = Bundle.main.url(forResource: "Highlightr_Highlightr", withExtension: "bundle") { return Bundle(url: url) }
        return nil
    }()

    private func engine() -> JSValue? {
        if let hljs { return hljs }
        guard let path = resources?.path(forResource: "highlight.min", ofType: "js"),
              let js = try? String(contentsOfFile: path, encoding: .utf8), let ctx = JSContext() else { return nil }
        ctx.evaluateScript(js)
        guard let h = ctx.objectForKeyedSubscript("hljs"), !h.isUndefined else { return nil }
        context = ctx
        hljs = h
        return h
    }

    private func css(named name: String) -> String? {
        guard let path = resources?.path(forResource: name + ".min", ofType: "css") else { return nil }
        return try? String(contentsOfFile: path, encoding: .utf8)
    }

    /// Theme colors; falls back to the default when the name is unknown.
    func theme(named name: String) -> CodeTheme {
        lock.lock()
        defer { lock.unlock() }
        if let t = themes[name] { return t }
        let source = css(named: name) ?? css(named: Self.defaultLightTheme) ?? ".hljs{color:#000;background:#fff}"
        let parsed = HighlightTheme(css: source)
        let t = CodeTheme(name: name, css: parsed, palette: DiffPalette(background: parsed.background, foreground: parsed.foreground))
        themes[name] = t
        return t
    }

    /// All bundled themes, split by background brightness. Computed once.
    func availableThemes() -> [(name: String, isDark: Bool)] {
        lock.lock()
        let cached = catalog
        lock.unlock()
        if let cached { return cached }
        let names = (resources?.paths(forResourcesOfType: "css", inDirectory: nil) ?? [])
            .map { ($0 as NSString).lastPathComponent.replacingOccurrences(of: ".min.css", with: "") }
            .sorted()
        let out = names.map { ($0, theme(named: $0).palette.isDark) }
        lock.lock()
        catalog = out
        lock.unlock()
        return out
    }

    /// One attributed string per line of `code`; nil → render plain.
    func highlight(_ code: String, path: String, theme: CodeTheme, font: NSFont) -> [NSAttributedString]? {
        guard let lang = Self.language(for: path) else { return nil }
        lock.lock()
        let html: String? = {
            guard let hljs = engine(), hljs.invokeMethod("getLanguage", withArguments: [lang])?.isUndefined == false else { return nil }
            let opts: [String: Any] = ["language": lang, "ignoreIllegals": true]
            return hljs.invokeMethod("highlight", withArguments: [code, opts])?.objectForKeyedSubscript("value")?.toString()
        }()
        lock.unlock()
        guard let html else { return nil }

        let bold = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        let italic = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        let boldItalic = NSFontManager.shared.convert(bold, toHaveTrait: .italicFontMask)
        let fg = theme.palette.foreground.nsColor
        var cache: [[[String]]: [NSAttributedString.Key: Any]] = [:]
        let out = NSMutableAttributedString()
        for seg in HighlightHTML.segments(html) {
            let attrs: [NSAttributedString.Key: Any]
            if let a = cache[seg.classes] { attrs = a } else {
                let st = theme.css.style(for: seg.classes)
                let f = st.bold ? (st.italic ? boldItalic : bold) : (st.italic ? italic : font)
                attrs = [.font: f, .foregroundColor: st.color?.nsColor ?? fg]
                cache[seg.classes] = attrs
            }
            out.append(NSAttributedString(string: seg.text, attributes: attrs))
        }
        return AttributedLines.split(out)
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

extension RGBA {
    var nsColor: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
}
