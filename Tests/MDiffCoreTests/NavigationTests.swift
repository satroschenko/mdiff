import Foundation
import Testing
@testable import MDiffCore

@Suite struct NavigationTests {
    func a(_ path: String, _ line: Int?) -> Annotation {
        Annotation(path: path, target: line.map { .lines(side: .new, start: $0, end: $0, marker: .added) } ?? .file, text: "")
    }

    @Test func nextCommentCyclesInPathLineOrder() {
        let x = a("b.go", 5), y = a("a.go", 9), z = a("a.go", nil), w = a("a.go", 2)
        let all = [x, y, z, w]
        #expect(ReviewNavigation.nextComment(after: nil, in: all, forward: true)?.id == z.id)
        #expect(ReviewNavigation.nextComment(after: z.id, in: all, forward: true)?.id == w.id)
        #expect(ReviewNavigation.nextComment(after: w.id, in: all, forward: true)?.id == y.id)
        #expect(ReviewNavigation.nextComment(after: x.id, in: all, forward: true)?.id == z.id)   // wraps
        #expect(ReviewNavigation.nextComment(after: z.id, in: all, forward: false)?.id == x.id)  // wraps back
        #expect(ReviewNavigation.nextComment(after: nil, in: [], forward: true) == nil)
    }

    @Test func nextChangeRowFindsHunkStarts() {
        let lines = [
            DiffLine(kind: .context, oldNumber: 1, newNumber: 1, text: ""),
            DiffLine(kind: .removed, oldNumber: 2, newNumber: nil, text: ""),
            DiffLine(kind: .added, oldNumber: nil, newNumber: 2, text: ""),
            DiffLine(kind: .context, oldNumber: 3, newNumber: 3, text: ""),
            DiffLine(kind: .added, oldNumber: nil, newNumber: 4, text: ""),
        ]
        let rows: [DisplayRow] = [.fileHeader, .unified(0), .unified(1), .unified(2), .unified(3), .unified(4)]
        #expect(ReviewNavigation.nextChangeRow(rows: rows, lines: lines, from: 0, forward: true) == 2)
        #expect(ReviewNavigation.nextChangeRow(rows: rows, lines: lines, from: 2, forward: true) == 5)
        #expect(ReviewNavigation.nextChangeRow(rows: rows, lines: lines, from: 5, forward: true) == nil)
        #expect(ReviewNavigation.nextChangeRow(rows: rows, lines: lines, from: 5, forward: false) == 2)
        let split: [DisplayRow] = [.fileHeader, .split(left: 0, right: 0), .split(left: 1, right: 2), .split(left: 3, right: 3), .split(left: nil, right: 4)]
        #expect(ReviewNavigation.nextChangeRow(rows: split, lines: lines, from: 2, forward: true) == 4)
    }
}
