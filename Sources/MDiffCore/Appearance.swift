import Foundation

/// A color as plain components so palette math stays testable without AppKit.
public struct RGBA: Equatable, Hashable, Sendable {
    public var r, g, b, a: Double
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }

    public func mixed(with o: RGBA, amount t: Double) -> RGBA {
        RGBA(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t, a + (o.a - a) * t)
    }

    /// relative luminance (sRGB, approximate)
    public var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

    public func distance(to o: RGBA) -> Double { abs(r - o.r) + abs(g - o.g) + abs(b - o.b) }
}

/// Diff colors derived from a syntax theme's background and text color,
/// so any highlight.js theme gets matching added/removed tints.
public struct DiffPalette: Equatable, Sendable {
    public let background, foreground: RGBA
    public let isDark: Bool
    public let addedLine, addedGutter, addedWord: RGBA
    public let removedLine, removedGutter, removedWord: RGBA
    public let gutter, emptySide, lineNumber, separator, collapsed: RGBA

    public init(background bg: RGBA, foreground fg: RGBA) {
        background = bg
        foreground = fg
        isDark = bg.luminance < 0.5
        let green = isDark ? RGBA(0.25, 0.75, 0.40) : RGBA(0.20, 0.70, 0.35)
        let red = isDark ? RGBA(0.90, 0.30, 0.30) : RGBA(0.90, 0.25, 0.25)
        let k = isDark ? 1.0 : 0.85
        addedLine = bg.mixed(with: green, amount: 0.16 * k)
        addedGutter = bg.mixed(with: green, amount: 0.26 * k)
        addedWord = bg.mixed(with: green, amount: 0.42 * k)
        removedLine = bg.mixed(with: red, amount: 0.16 * k)
        removedGutter = bg.mixed(with: red, amount: 0.26 * k)
        removedWord = bg.mixed(with: red, amount: 0.42 * k)
        gutter = bg.mixed(with: fg, amount: 0.035)
        emptySide = bg.mixed(with: fg, amount: 0.05)
        lineNumber = bg.mixed(with: fg, amount: 0.45)
        separator = bg.mixed(with: fg, amount: 0.15)
        collapsed = bg.mixed(with: fg, amount: 0.07)
    }
}

/// Flat file list grouped under directory headers.
public enum FileGrouping {
    public struct Group: Equatable, Sendable {
        public let directory: String      // "" for the repository root
        public let files: [FileChange]
    }

    public static func byDirectory(_ files: [FileChange]) -> [Group] {
        let dict = Dictionary(grouping: files) { ($0.path as NSString).deletingLastPathComponent }
        return dict.keys.sorted().map { Group(directory: $0, files: dict[$0]!.sorted { $0.path < $1.path }) }
    }
}
