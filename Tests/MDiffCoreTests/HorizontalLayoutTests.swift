import Testing
@testable import MDiffCore

@Suite struct HorizontalLayoutTests {
    @Test func shortLinesDoNotScroll() {
        let l = HorizontalLayout(visibleWidth: 1000, columns: 2, leading: 50, maxTextWidth: 450)
        #expect(l.maxOffset == 0)
        #expect(l.documentWidth == 1000)
    }

    @Test func splitScrollsByTheOverflowOfOneHalf() {
        let l = HorizontalLayout(visibleWidth: 1000, columns: 2, leading: 50, maxTextWidth: 700)
        #expect(l.maxOffset == 250)
        #expect(l.documentWidth == 1250)
    }

    @Test func unifiedUsesTheWholeWidth() {
        let l = HorizontalLayout(visibleWidth: 1000, columns: 1, leading: 100, maxTextWidth: 950)
        #expect(l.maxOffset == 50)
    }

    @Test func reveal() {
        let l = HorizontalLayout(visibleWidth: 1000, columns: 2, leading: 50, maxTextWidth: 2000)
        #expect(l.offset(revealing: 100, 150, current: 0, margin: 40) == 0)
        #expect(l.offset(revealing: 900, 950, current: 0, margin: 40) == 860)
        #expect(l.offset(revealing: 900, 950, current: 700, margin: 40) == 700)
        #expect(l.offset(revealing: 100, 150, current: 700, margin: 40) == 0)
        #expect(l.offset(revealing: 1990, 2000, current: 0, margin: 40) == l.maxOffset)
    }

    @Test func wideCharactersTakeTwoCells() {
        #expect(HorizontalLayout.cells("abc") == 3)
        #expect(HorizontalLayout.cells("привет") == 6)
        #expect(HorizontalLayout.cells("漢字") == 4)
    }
}
