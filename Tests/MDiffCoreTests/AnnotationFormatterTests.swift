import Foundation
import Testing
@testable import MDiffCore

func ann(_ path: String, _ target: AnnotationTarget, _ text: String, stale: Bool = false) -> Annotation {
    Annotation(path: path, target: target, text: text, stale: stale, anchor: [])
}

@Suite struct AnnotationFormatterTests {
    @Test func emptyIsEmptyString() {
        #expect(AnnotationFormatter.format([]) == "")
    }

    @Test func matchesRevdiffExample() {
        let a = [
            ann("store.go", .lines(side: .old, start: 18, end: 18, marker: .removed), "don't remove this validation"),
            ann("handler.go", .lines(side: .new, start: 43, end: 43, marker: .added), "use errors.Is() instead of direct comparison"),
            ann("handler.go", .file, "consider splitting this file into smaller modules"),
        ]
        #expect(AnnotationFormatter.format(a) ==
            "## handler.go (file-level)\nconsider splitting this file into smaller modules\n\n## handler.go:43 (+)\nuse errors.Is() instead of direct comparison\n\n## store.go:18 (-)\ndon't remove this validation\n")
    }

    @Test func contextMarker() {
        #expect(AnnotationFormatter.format([ann("a.go", .lines(side: .new, start: 5, end: 5, marker: .context), "x")]) == "## a.go:5 ( )\nx\n")
    }

    @Test func range() {
        #expect(AnnotationFormatter.format([ann("a.go", .lines(side: .new, start: 43, end: 47, marker: .added), "x")]) == "## a.go:43-47 (+)\nx\n")
    }

    @Test func stale() {
        #expect(AnnotationFormatter.format([ann("a.go", .lines(side: .new, start: 43, end: 43, marker: .added), "x", stale: true)]) == "## a.go:43 (+) [stale]\nx\n")
    }

    @Test func multilineTextKeptVerbatim() {
        #expect(AnnotationFormatter.format([ann("a.go", .file, "line1\n\n  line3")]) == "## a.go (file-level)\nline1\n\n  line3\n")
    }

    @Test func sortsByLineWithinFile() {
        let a = [
            ann("a.go", .lines(side: .new, start: 20, end: 20, marker: .added), "b"),
            ann("a.go", .lines(side: .new, start: 3, end: 3, marker: .added), "a"),
        ]
        #expect(AnnotationFormatter.format(a) == "## a.go:3 (+)\na\n\n## a.go:20 (+)\nb\n")
    }

    @Test func rangeRulesMixedUsesNewSide() {
        let lines = [
            DiffLine(kind: .removed, oldNumber: 13, newNumber: nil, text: "x"),
            DiffLine(kind: .added, oldNumber: nil, newNumber: 13, text: "y"),
            DiffLine(kind: .added, oldNumber: nil, newNumber: 14, text: "z"),
        ]
        #expect(RangeRules.target(for: lines) == .lines(side: .new, start: 13, end: 14, marker: .added))
    }

    @Test func rangeRulesOnlyRemoved() {
        let lines = [
            DiffLine(kind: .removed, oldNumber: 3, newNumber: nil, text: "x"),
            DiffLine(kind: .removed, oldNumber: 5, newNumber: nil, text: "y"),
        ]
        #expect(RangeRules.target(for: lines) == .lines(side: .old, start: 3, end: 5, marker: .removed))
    }

    @Test func rangeRulesContextOnly() {
        let lines = [DiffLine(kind: .context, oldNumber: 7, newNumber: 9, text: "x")]
        #expect(RangeRules.target(for: lines) == .lines(side: .new, start: 9, end: 9, marker: .context))
    }

    @Test func rangeRulesEmpty() {
        #expect(RangeRules.target(for: []) == nil)
    }
}
