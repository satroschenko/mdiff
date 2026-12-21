import MDiffCore
import SwiftUI

struct SettingsView: View {
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize
    @AppStorage(Prefs.fontFamily) private var fontFamily = ""
    @AppStorage(Prefs.lightTheme) private var lightTheme = HighlightrHighlighter.defaultLightTheme
    @AppStorage(Prefs.darkTheme) private var darkTheme = HighlightrHighlighter.defaultDarkTheme
    @AppStorage(Prefs.appearance) private var appearance = "system"
    @AppStorage("diffMode") private var diffMode = DiffMode.split.rawValue
    @AppStorage("collapseThreshold") private var collapseThreshold = 8
    @AppStorage("showCommentsPanel") private var showComments = true

    @State private var themes: [(name: String, isDark: Bool)] = []
    @State private var families: [String] = []

    var body: some View {
        Form {
            Section("Text") {
                Picker("Font", selection: $fontFamily) {
                    Text("SF Mono (system)").tag("")
                    if !families.isEmpty { Divider() }
                    ForEach(families, id: \.self) { Text($0).tag($0) }
                }
                HStack {
                    Slider(value: $fontSize, in: Prefs.fontSizeRange, step: 1) { Text("Size") }
                    Text("\(Int(fontSize)) pt").monospacedDigit().frame(width: 44, alignment: .trailing)
                }
                Text("Tip: ⌘+ and ⌘− change the size in the review window, ⌘0 resets it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Colors") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .onChange(of: appearance) { Prefs.applyAppearance(appearance) }
                themePicker("Light theme", selection: $lightTheme, dark: false)
                themePicker("Dark theme", selection: $darkTheme, dark: true)
                Text("Themes are highlight.js themes, the same ones used on many websites.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Diff") {
                Picker("Default layout", selection: $diffMode) {
                    Text("Side by side").tag(DiffMode.split.rawValue)
                    Text("Unified").tag(DiffMode.unified.rawValue)
                }
                Stepper(value: $collapseThreshold, in: 4...200) {
                    Text("Fold unchanged blocks longer than \(collapseThreshold) lines")
                }
                Toggle("Show comments panel", isOn: $showComments)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .padding(.vertical, 8)
        .task {
            families = Prefs.monospacedFamilies()
            themes = await Task.detached { HighlightrHighlighter.shared.availableThemes() }.value
        }
    }

    @ViewBuilder
    private func themePicker(_ title: String, selection: Binding<String>, dark: Bool) -> some View {
        Picker(title, selection: selection) {
            let names = themes.filter { $0.isDark == dark }.map(\.name)
            // keep the current choice visible while the list loads
            if !names.contains(selection.wrappedValue) { Text(pretty(selection.wrappedValue)).tag(selection.wrappedValue) }
            ForEach(names, id: \.self) { Text(pretty($0)).tag($0) }
        }
    }

    private func pretty(_ name: String) -> String {
        name.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").capitalized
    }
}
