import Foundation

/// Horizontal scrolling of the diff: gutters, cards and headers stay put, only the code text moves.
/// The table is made wider than the window by exactly the part of the longest line that doesn't fit,
/// so the scroll offset is the distance the text is shifted by (both halves together in split mode).
public struct HorizontalLayout: Equatable, Sendable {
    public let visibleWidth: Double
    /// room for the text of one line, without gutter and sign
    public let textViewport: Double
    public let maxTextWidth: Double

    /// - Parameters:
    ///   - columns: 1 in unified mode, 2 side by side
    ///   - leading: width of gutter and sign in one column
    public init(visibleWidth: Double, columns: Int, leading: Double, maxTextWidth: Double) {
        self.visibleWidth = visibleWidth
        self.textViewport = max(0, visibleWidth / Double(columns) - leading)
        self.maxTextWidth = maxTextWidth
    }

    public var maxOffset: Double { max(0, maxTextWidth - textViewport) }
    public var documentWidth: Double { visibleWidth + maxOffset }

    /// The offset that shows text between `start` and `end`; stays at `current` when it is already visible.
    public func offset(revealing start: Double, _ end: Double, current: Double, margin: Double) -> Double {
        if start >= current && end <= current + textViewport { return current }
        // go back to the line start when the target fits there, otherwise keep some text before it
        let target = end + margin <= textViewport ? 0 : start - margin
        return min(max(0, target), maxOffset)
    }

    /// Width of a line in character cells; CJK and emoji come from wider fallback fonts.
    public static func cells(_ s: String) -> Int {
        s.unicodeScalars.reduce(0) { $0 + ($1.value >= 0x1100 ? 2 : 1) }
    }
}
