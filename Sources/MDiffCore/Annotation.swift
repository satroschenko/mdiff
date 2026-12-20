import Foundation

public enum LineMarker: String, Codable, Sendable { case added = "+", removed = "-", context = " " }

public enum AnnotationTarget: Codable, Equatable, Hashable, Sendable {
    case file
    /// start == end for a single line; numbers are on `side`'s numbering
    case lines(side: Side, start: Int, end: Int, marker: LineMarker)
}

public struct Annotation: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var path: String
    public var target: AnnotationTarget
    public var text: String
    public var stale: Bool
    /// source text of the target lines at the time of commenting, used for relocation
    public var anchor: [String]

    public init(id: UUID = UUID(), path: String, target: AnnotationTarget, text: String, stale: Bool = false, anchor: [String] = []) {
        self.id = id
        self.path = path
        self.target = target
        self.text = text
        self.stale = stale
        self.anchor = anchor
    }

    /// sort key within a file: file-level first, then by start line
    var sortLine: Int {
        if case .lines(_, let start, _, _) = target { return start }
        return 0
    }
}

public enum RangeRules {
    /// Maps selected diff lines to an annotation target (spec §6): numbering is always one side.
    public static func target(for lines: [DiffLine]) -> AnnotationTarget? {
        guard !lines.isEmpty else { return nil }
        if lines.allSatisfy({ $0.kind == .removed }) {
            let nums = lines.compactMap(\.oldNumber)
            guard let lo = nums.min(), let hi = nums.max() else { return nil }
            return .lines(side: .old, start: lo, end: hi, marker: .removed)
        }
        let kept = lines.filter { $0.kind != .removed }
        let nums = kept.compactMap(\.newNumber)
        guard let lo = nums.min(), let hi = nums.max() else { return nil }
        let marker: LineMarker = kept.contains { $0.kind == .added } ? .added : .context
        return .lines(side: .new, start: lo, end: hi, marker: marker)
    }
}
