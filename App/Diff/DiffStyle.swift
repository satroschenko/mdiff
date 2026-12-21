import AppKit
import MDiffCore
import SwiftUI

/// Amber used for everything that belongs to comments: card labels, markers, count badges.
enum CommentColors {
    static let accent = NSColor(name: "commentAccent") { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.93, green: 0.69, blue: 0.27, alpha: 1)
            : NSColor(srgbRed: 0.72, green: 0.47, blue: 0.08, alpha: 1)
    }
    static let badge = NSColor(name: "commentBadge") { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.78, green: 0.55, blue: 0.16, alpha: 1)
            : NSColor(srgbRed: 0.80, green: 0.55, blue: 0.10, alpha: 1)
    }
}

extension Color {
    static let commentAccent = Color(nsColor: CommentColors.accent)
    static let commentBadge = Color(nsColor: CommentColors.badge)
}

/// User preferences shared by the settings window and the diff view.
enum Prefs {
    static let fontSize = "fontSize"
    static let fontFamily = "fontFamily"          // "" = system monospaced (SF Mono)
    static let lightTheme = "lightTheme"
    static let darkTheme = "darkTheme"
    static let appearance = "appearance"          // system | light | dark
    static let fileListStyle = "fileListStyle"    // tree | list

    static let defaultFontSize = 14.0
    static let fontSizeRange = 9.0...28.0
    /// section headers and secondary labels in the side panels follow the text size, a bit smaller
    static func panelHeaderSize(_ fontSize: Double) -> Double { max(9, fontSize - 2) }
    /// the comment editor's text box holds about four lines
    static func editorTextHeight(_ fontSize: Double) -> Double { max(80, ceil(fontSize * 1.3 * 4 + 8)) }

    static func codeFont(family: String, size: CGFloat) -> NSFont {
        if !family.isEmpty, let f = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) { return f }
        return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// Installed fixed-pitch font families, for the settings picker.
    static func monospacedFamilies() -> [String] {
        NSFontManager.shared.availableFontFamilies.filter { fam in
            guard !fam.hasPrefix("."), let f = NSFont(name: fam, size: 12) ?? NSFontManager.shared.font(withFamily: fam, traits: [], weight: 5, size: 12)
            else { return false }
            return f.isFixedPitch
        }.sorted()
    }

    static func applyAppearance(_ value: String) {
        switch value {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }
}

/// Fonts, metrics and colors shared by all rows.
struct DiffStyle {
    let font: NSFont
    let charWidth: CGFloat
    let lineHeight: CGFloat
    let gutterDigits: Int
    let theme: CodeTheme

    init(font: NSFont, maxLineNumber: Int, theme: CodeTheme) {
        self.font = font
        self.theme = theme
        charWidth = ("M" as NSString).size(withAttributes: [.font: font]).width
        lineHeight = ceil(font.ascender - font.descender + font.leading) + ceil(font.pointSize * 0.45)
        gutterDigits = max(3, String(maxLineNumber).count)
        let p = theme.palette
        background = p.background.nsColor
        text = p.foreground.nsColor
        addedBG = p.addedLine.nsColor
        addedGutterBG = p.addedGutter.nsColor
        addedIntra = p.addedWord.nsColor
        removedBG = p.removedLine.nsColor
        removedGutterBG = p.removedGutter.nsColor
        removedIntra = p.removedWord.nsColor
        gutterBG = p.gutter.nsColor
        emptyBG = p.emptySide.nsColor
        lineNumber = p.lineNumber.nsColor
        separator = p.separator.nsColor
        collapsedBG = p.collapsed.nsColor
        addedSign = p.isDark ? NSColor(srgbRed: 0.45, green: 0.85, blue: 0.55, alpha: 1) : NSColor(srgbRed: 0.1, green: 0.55, blue: 0.25, alpha: 1)
        removedSign = p.isDark ? NSColor(srgbRed: 0.95, green: 0.5, blue: 0.5, alpha: 1) : NSColor(srgbRed: 0.75, green: 0.15, blue: 0.15, alpha: 1)
    }

    var gutterWidth: CGFloat { CGFloat(gutterDigits) * charWidth + 16 }
    var signWidth: CGFloat { charWidth * 2 }

    let background, text: NSColor
    let addedBG, addedGutterBG, addedIntra: NSColor
    let removedBG, removedGutterBG, removedIntra: NSColor
    let gutterBG, emptyBG, lineNumber, separator, collapsedBG: NSColor
    let addedSign, removedSign: NSColor
    let selectionBG = NSColor.controlAccentColor.withAlphaComponent(0.25)
    let commentMarker = CommentColors.accent
    let searchBG = NSColor.systemYellow.withAlphaComponent(0.55)
}
