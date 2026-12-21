import Testing
@testable import MDiffCore

@Suite struct DiffPaletteTests {
    let dark = RGBA(0.11, 0.12, 0.14)
    let light = RGBA(1, 1, 1)
    let fgDark = RGBA(0.85, 0.85, 0.85)
    let fgLight = RGBA(0.1, 0.1, 0.1)

    @Test func detectsDarkAndLightBackgrounds() {
        #expect(DiffPalette(background: dark, foreground: fgDark).isDark)
        #expect(!DiffPalette(background: light, foreground: fgLight).isDark)
    }

    @Test func addedIsGreenerAndRemovedIsRedderThanBackground() {
        for (bg, fg) in [(dark, fgDark), (light, fgLight)] {
            let p = DiffPalette(background: bg, foreground: fg)
            #expect(p.addedLine.g - p.addedLine.r > bg.g - bg.r)
            #expect(p.removedLine.r - p.removedLine.g > bg.r - bg.g)
            // intra-line highlight is stronger than the line tint
            #expect(p.addedWord.distance(to: bg) > p.addedLine.distance(to: bg))
            #expect(p.removedWord.distance(to: bg) > p.removedLine.distance(to: bg))
        }
    }

    @Test func lineNumbersSitBetweenBackgroundAndText() {
        let p = DiffPalette(background: light, foreground: fgLight)
        #expect(p.lineNumber.r < light.r && p.lineNumber.r > fgLight.r)
        #expect(p.gutter.distance(to: light) < p.lineNumber.distance(to: light))
    }

    @Test func mixIsLinear() {
        let m = RGBA(0, 0, 0).mixed(with: RGBA(1, 0.5, 0), amount: 0.5)
        #expect(m == RGBA(0.5, 0.25, 0))
    }
}

@Suite struct FileGroupingTests {
    func f(_ p: String) -> FileChange { FileChange(path: p, oldPath: nil, status: .modified) }

    @Test func groupsByDirectorySortedWithRootFirst() {
        let groups = FileGrouping.byDirectory([f("web/b.ts"), f("README.md"), f("src/api/x.go"), f("web/a.ts")])
        #expect(groups.map(\.directory) == ["", "src/api", "web"])
        #expect(groups[2].files.map(\.path) == ["web/a.ts", "web/b.ts"])
        #expect(groups[0].files.map(\.path) == ["README.md"])
    }

    @Test func absolutePathsKeepTheirDirectory() {
        let groups = FileGrouping.byDirectory([f("/tmp/x/a.txt")])
        #expect(groups.map(\.directory) == ["/tmp/x"])
    }
}
