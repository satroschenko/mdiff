import Foundation

/// Resolved look of a token.
public struct TokenStyle: Equatable, Hashable, Sendable {
    public var color: RGBA?
    public var bold = false
    public var italic = false
}

/// A highlight.js CSS theme, parsed just enough for code coloring:
/// class selectors, compound selectors (`.hljs-title.class_`), descendant selectors (`.hljs-meta .hljs-keyword`),
/// `color`, `background`, `font-weight` and `font-style`. Media queries and pseudo-classes are ignored.
public struct HighlightTheme: Sendable {
    public let background: RGBA
    public let foreground: RGBA

    struct Rule: Sendable {
        let chain: [Set<String>]     // ancestor … self, each a set of classes
        let color: RGBA?
        let bold: Bool?
        let italic: Bool?
        let specificity: Int
        let order: Int
    }

    let rules: [Rule]

    public init(css: String) {
        var rules: [Rule] = []
        var bg: RGBA?
        var fg: RGBA?
        var order = 0
        for (selectors, decls) in Self.blocks(css) {
            let props = Self.declarations(decls)
            for sel in selectors.split(separator: ",") {
                let sel = sel.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !sel.isEmpty, !sel.contains(":"), !sel.contains("["), !sel.contains(">") else { continue }
                let chain: [Set<String>] = sel.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).compactMap { compound in
                    let classes = compound.split(separator: ".", omittingEmptySubsequences: false).dropFirst().map(String.init)
                    return classes.isEmpty ? nil : Set(classes)
                }
                guard !chain.isEmpty else { continue }
                if chain == [["hljs"]] {
                    if let c = props["color"].flatMap(CSSColor.parse) { fg = c }
                    if let c = (props["background"] ?? props["background-color"]).flatMap(Self.backgroundColor) { bg = c }
                    continue
                }
                let weight = props["font-weight"]?.trimmingCharacters(in: .whitespaces)
                let bold: Bool? = weight.map { $0 == "bold" || $0 == "bolder" || (Int($0) ?? 400) >= 600 }
                let italic: Bool? = props["font-style"].map { $0.contains("italic") || $0.contains("oblique") }
                let color = props["color"].flatMap(CSSColor.parse)
                guard color != nil || bold != nil || italic != nil else { continue }
                rules.append(Rule(chain: chain, color: color, bold: bold, italic: italic,
                                  specificity: chain.reduce(0) { $0 + $1.count }, order: order))
                order += 1
            }
        }
        self.rules = rules.sorted { ($0.specificity, $0.order) < ($1.specificity, $1.order) }
        background = bg ?? RGBA(1, 1, 1)
        foreground = fg ?? (background.luminance < 0.5 ? RGBA(0.9, 0.9, 0.9) : RGBA(0, 0, 0))
    }

    /// Style of text nested in spans with these class lists (outermost first).
    /// `color == nil` means the theme's foreground.
    public func style(for stack: [[String]]) -> TokenStyle {
        var out = TokenStyle()
        let sets = stack.map(Set.init)
        for depth in sets.indices {
            for r in rules where Self.matches(r.chain, sets, depth: depth) {
                if let c = r.color { out.color = c }
                if let b = r.bold { out.bold = b }
                if let i = r.italic { out.italic = i }
            }
        }
        return out
    }

    /// the rule's last compound must match the element at `depth`, earlier compounds must match ancestors in order
    static func matches(_ chain: [Set<String>], _ stack: [Set<String>], depth: Int) -> Bool {
        guard chain.last!.isSubset(of: stack[depth]) else { return false }
        var k = chain.count - 2
        var d = depth - 1
        while k >= 0 && d >= 0 {
            if chain[k].isSubset(of: stack[d]) { k -= 1 }
            d -= 1
        }
        return k < 0
    }

    static func backgroundColor(_ v: String) -> RGBA? {
        // "background: #fff url(...)" or a gradient: take the first color-looking token
        if let c = CSSColor.parse(v) { return c }
        for token in v.split(separator: " ") { if let c = CSSColor.parse(String(token)) { return c } }
        return nil
    }

    /// top-level `selectors { declarations }` blocks; @-rules (with nested blocks) and comments are skipped
    static func blocks(_ css: String) -> [(String, String)] {
        var s = css
        while let a = s.range(of: "/*") {
            guard let b = s.range(of: "*/", range: a.upperBound..<s.endIndex) else { s.removeSubrange(a.lowerBound...); break }
            s.removeSubrange(a.lowerBound..<b.upperBound)
        }
        var out: [(String, String)] = []
        var i = s.startIndex
        while i < s.endIndex {
            guard let open = s[i...].firstIndex(of: "{") else { break }
            let selector = s[i..<open].trimmingCharacters(in: .whitespacesAndNewlines)
            // find the matching close brace
            var depth = 0
            var j = open
            while j < s.endIndex {
                if s[j] == "{" { depth += 1 } else if s[j] == "}" { depth -= 1; if depth == 0 { break } }
                j = s.index(after: j)
            }
            guard j < s.endIndex else { break }
            if !selector.hasPrefix("@") {
                out.append((selector, String(s[s.index(after: open)..<j])))
            }
            i = s.index(after: j)
        }
        return out
    }

    static func declarations(_ body: String) -> [String: String] {
        var d: [String: String] = [:]
        for pair in body.split(separator: ";") {
            guard let colon = pair.firstIndex(of: ":") else { continue }
            let key = pair[..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = pair[pair.index(after: colon)...].replacingOccurrences(of: "!important", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            d[key] = value
        }
        return d
    }
}

public enum CSSColor {
    static let named: [String: RGBA] = [
        "white": RGBA(1, 1, 1), "black": RGBA(0, 0, 0), "red": RGBA(1, 0, 0), "green": RGBA(0, 0.5, 0),
        "blue": RGBA(0, 0, 1), "navy": RGBA(0, 0, 0.5), "gray": RGBA(0.5, 0.5, 0.5), "grey": RGBA(0.5, 0.5, 0.5),
        "silver": RGBA(0.75, 0.75, 0.75), "maroon": RGBA(0.5, 0, 0), "purple": RGBA(0.5, 0, 0.5),
        "olive": RGBA(0.5, 0.5, 0), "teal": RGBA(0, 0.5, 0.5), "aqua": RGBA(0, 1, 1), "cyan": RGBA(0, 1, 1),
        "fuchsia": RGBA(1, 0, 1), "magenta": RGBA(1, 0, 1), "yellow": RGBA(1, 1, 0), "orange": RGBA(1, 0.65, 0),
        "lime": RGBA(0, 1, 0), "brown": RGBA(0.65, 0.16, 0.16), "darkgreen": RGBA(0, 0.39, 0),
        "darkblue": RGBA(0, 0, 0.55), "darkred": RGBA(0.55, 0, 0), "darkgray": RGBA(0.66, 0.66, 0.66),
        "lightgray": RGBA(0.83, 0.83, 0.83), "gold": RGBA(1, 0.84, 0), "pink": RGBA(1, 0.75, 0.8),
    ]

    public static func parse(_ raw: String) -> RGBA? {
        let v = raw.replacingOccurrences(of: "!important", with: "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if v.hasPrefix("#") {
            var hex = String(v.dropFirst())
            if hex.count == 3 || hex.count == 4 { hex = hex.map { "\($0)\($0)" }.joined() }
            guard hex.count == 6 || hex.count == 8, let n = UInt64(hex, radix: 16) else { return nil }
            if hex.count == 6 {
                return RGBA(Double((n >> 16) & 0xff) / 255, Double((n >> 8) & 0xff) / 255, Double(n & 0xff) / 255)
            }
            return RGBA(Double((n >> 24) & 0xff) / 255, Double((n >> 16) & 0xff) / 255,
                        Double((n >> 8) & 0xff) / 255, Double(n & 0xff) / 255)
        }
        if v.hasPrefix("rgb"), let open = v.firstIndex(of: "("), let close = v.lastIndex(of: ")") {
            let parts = v[v.index(after: open)..<close].split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" })
                .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count >= 3 else { return nil }
            return RGBA(parts[0] / 255, parts[1] / 255, parts[2] / 255, parts.count > 3 ? parts[3] : 1)
        }
        return named[v]
    }
}

/// highlight.js HTML output → text segments with their span class stacks.
public enum HighlightHTML {
    public struct Segment: Equatable, Sendable {
        public let text: String
        public let classes: [[String]]
    }

    public static func segments(_ html: String) -> [Segment] {
        var out: [Segment] = []
        var stack: [[String]] = []
        var text = ""
        func flush() {
            if !text.isEmpty { out.append(Segment(text: decode(text), classes: stack)); text = "" }
        }
        var i = html.startIndex
        while i < html.endIndex {
            if html[i] == "<", let close = html[i...].firstIndex(of: ">") {
                let tag = html[html.index(after: i)..<close]
                flush()
                if tag.hasPrefix("/") {
                    if !stack.isEmpty { stack.removeLast() }
                } else {
                    var classes: [String] = []
                    if let a = tag.range(of: "class=\""), let b = tag[a.upperBound...].firstIndex(of: "\"") {
                        classes = tag[a.upperBound..<b].split(separator: " ").map(String.init)
                    }
                    stack.append(classes)
                }
                i = html.index(after: close)
            } else {
                text.append(html[i])
                i = html.index(after: i)
            }
        }
        flush()
        return out
    }

    static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var r = s
        for (k, v) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#x27;", "'"), ("&#39;", "'"), ("&amp;", "&")] {
            r = r.replacingOccurrences(of: k, with: v)
        }
        return r
    }
}
