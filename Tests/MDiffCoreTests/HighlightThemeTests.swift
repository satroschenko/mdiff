import Testing
@testable import MDiffCore

@Suite struct HighlightThemeTests {
    // excerpt in the shape of github-dark.min.css: compound selectors, descendant selectors, comments
    let css = """
    /*! theme */pre code.hljs{display:block;overflow-x:auto;padding:1em}code.hljs{padding:3px 5px}
    .hljs{color:#c9d1d9;background:#0d1117}
    .hljs-doctag,.hljs-keyword,.hljs-meta .hljs-keyword,.hljs-template-tag,.hljs-variable.language_{color:#ff7b72}
    .hljs-title,.hljs-title.class_{color:#d2a8ff}
    .hljs-string{color:#a5d6ff}
    .hljs-meta{color:#79c0ff}
    .hljs-emphasis{color:#c9d1d9;font-style:italic}.hljs-strong{font-weight:700}
    .hljs-section{color:#1f6feb;font-weight:bold}
    @media (prefers-color-scheme: light){.hljs{color:#000}}
    .hljs-addition{color:#aff5b4;background-color:#033a16}
    .hljs::selection{color:red}
    """

    var theme: HighlightTheme { HighlightTheme(css: css) }

    @Test func readsBaseColors() {
        #expect(theme.background == RGBA(0x0d / 255.0, 0x11 / 255.0, 0x17 / 255.0))
        #expect(theme.foreground == RGBA(0xc9 / 255.0, 0xd1 / 255.0, 0xd9 / 255.0))
    }

    @Test func keywordInSelectorListAfterCompoundSelector() {
        #expect(theme.style(for: [["hljs-keyword"]]).color == RGBA(1, 0x7b / 255.0, 0x72 / 255.0))
    }

    @Test func compoundSelectorNeedsAllClasses() {
        let red = RGBA(1, 0x7b / 255.0, 0x72 / 255.0)
        #expect(theme.style(for: [["hljs-variable", "language_"]]).color == red)
        #expect(theme.style(for: [["hljs-variable"]]).color == nil)
    }

    @Test func descendantSelectorBeatsPlainClass() {
        let red = RGBA(1, 0x7b / 255.0, 0x72 / 255.0)
        #expect(theme.style(for: [["hljs-meta"], ["hljs-keyword"]]).color == red)
        // text directly inside .hljs-meta keeps the meta color
        #expect(theme.style(for: [["hljs-meta"]]).color == RGBA(0x79 / 255.0, 0xc0 / 255.0, 1))
    }

    @Test func innerSpanInheritsOuterStyle() {
        let s = theme.style(for: [["hljs-section"], ["unknown"]])
        #expect(s.color == RGBA(0x1f / 255.0, 0x6f / 255.0, 0xeb / 255.0))
        #expect(s.bold)
    }

    @Test func fontWeightAndStyle() {
        #expect(theme.style(for: [["hljs-strong"]]).bold)
        #expect(theme.style(for: [["hljs-emphasis"]]).italic)
        #expect(!theme.style(for: [["hljs-string"]]).bold)
    }

    @Test func ignoresMediaQueriesAndPseudoElements() {
        #expect(theme.foreground != RGBA(0, 0, 0))
    }

    @Test func parsesShortHexNamedAndRgbColors() {
        #expect(CSSColor.parse("#fff") == RGBA(1, 1, 1))
        #expect(CSSColor.parse(" white !important") == RGBA(1, 1, 1))
        #expect(CSSColor.parse("rgb(255, 0, 0)") == RGBA(1, 0, 0))
        #expect(CSSColor.parse("#00000080")?.a == 128 / 255.0)
        #expect(CSSColor.parse("inherit") == nil)
    }

    @Test func missingBaseFallsBackToWhiteAndBlack() {
        let t = HighlightTheme(css: ".hljs-keyword{color:#00f}")
        #expect(t.background == RGBA(1, 1, 1))
        #expect(t.foreground == RGBA(0, 0, 0))
    }
}

@Suite struct HighlightHTMLTests {
    @Test func splitsSpansAndDecodesEntities() {
        let segs = HighlightHTML.segments(#"<span class="hljs-keyword">func</span> a &lt; b &amp;&amp; &quot;x&quot; &#x27;"#)
        #expect(segs.map(\.text) == ["func", " a < b && \"x\" '"])
        #expect(segs[0].classes == [["hljs-keyword"]])
        #expect(segs[1].classes == [])
    }

    @Test func nestedSpansKeepTheStack() {
        let segs = HighlightHTML.segments(#"<span class="hljs-meta">#<span class="hljs-keyword">include</span></span>"#)
        #expect(segs.map(\.text) == ["#", "include"])
        #expect(segs[1].classes == [["hljs-meta"], ["hljs-keyword"]])
    }

    @Test func multipleClassesOnOneSpan() {
        let segs = HighlightHTML.segments(#"<span class="hljs-title class_">Server</span>"#)
        #expect(segs[0].classes == [["hljs-title", "class_"]])
    }

    @Test func textConcatenationEqualsSource() {
        let src = "let x = \"<a>\"\n  y"
        let html = #"<span class="hljs-keyword">let</span> x = <span class="hljs-string">&quot;&lt;a&gt;&quot;</span>"# + "\n  y"
        #expect(HighlightHTML.segments(html).map(\.text).joined() == src)
    }
}
