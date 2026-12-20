import Foundation

/// revdiff-compatible output (see revdiff annotation/store.go FormatOutput), plus range and stale extensions.
public enum AnnotationFormatter {
    public static func format(_ annotations: [Annotation]) -> String {
        let sorted = annotations.enumerated().sorted { l, r in
            if l.element.path != r.element.path { return l.element.path < r.element.path }
            if l.element.sortLine != r.element.sortLine { return l.element.sortLine < r.element.sortLine }
            return l.offset < r.offset
        }.map(\.element)

        return sorted.map { a in
            let header: String
            switch a.target {
            case .file:
                header = "## \(a.path) (file-level)"
            case let .lines(_, start, end, marker):
                let range = start == end ? "\(start)" : "\(start)-\(end)"
                header = "## \(a.path):\(range) (\(marker.rawValue))" + (a.stale ? " [stale]" : "")
            }
            return header + "\n" + a.text + "\n"
        }.joined(separator: "\n")
    }
}
