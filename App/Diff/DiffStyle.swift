import AppKit

/// Fonts, metrics and colors shared by all rows.
struct DiffStyle {
    let font: NSFont
    let charWidth: CGFloat
    let lineHeight: CGFloat
    let gutterDigits: Int

    init(fontSize: CGFloat, maxLineNumber: Int) {
        font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        charWidth = ("M" as NSString).size(withAttributes: [.font: font]).width
        lineHeight = ceil(font.ascender - font.descender + font.leading) + 5
        gutterDigits = max(3, String(maxLineNumber).count)
    }

    var gutterWidth: CGFloat { CGFloat(gutterDigits) * charWidth + 16 }
    var signWidth: CGFloat { charWidth * 2 }

    static let addedBG = NSColor.systemGreen.withAlphaComponent(0.14)
    static let addedGutterBG = NSColor.systemGreen.withAlphaComponent(0.22)
    static let addedIntra = NSColor.systemGreen.withAlphaComponent(0.38)
    static let removedBG = NSColor.systemRed.withAlphaComponent(0.14)
    static let removedGutterBG = NSColor.systemRed.withAlphaComponent(0.22)
    static let removedIntra = NSColor.systemRed.withAlphaComponent(0.38)
    static let gutterBG = NSColor.labelColor.withAlphaComponent(0.04)
    static let emptyBG = NSColor.labelColor.withAlphaComponent(0.035)
    static let selectionBG = NSColor.controlAccentColor.withAlphaComponent(0.25)
    static let commentMarker = NSColor.systemYellow
    static let searchBG = NSColor.systemYellow.withAlphaComponent(0.55)
}
