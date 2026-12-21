import MDiffCore
import SwiftUI

struct SettingsView: View {
    @AppStorage("fontSize") private var fontSize = 12.0
    @AppStorage("diffMode") private var diffMode = DiffMode.split.rawValue
    @AppStorage("collapseThreshold") private var collapseThreshold = 8
    @AppStorage("showCommentsPanel") private var showComments = true

    var body: some View {
        Form {
            Section("Diff") {
                Picker("Default layout", selection: $diffMode) {
                    Text("Split").tag(DiffMode.split.rawValue)
                    Text("Unified").tag(DiffMode.unified.rawValue)
                }
                HStack {
                    Slider(value: $fontSize, in: 9...24, step: 1) { Text("Font size") }
                    Text("\(Int(fontSize)) pt").monospacedDigit().frame(width: 44, alignment: .trailing)
                }
                Stepper(value: $collapseThreshold, in: 4...200) {
                    Text("Collapse unchanged runs longer than \(collapseThreshold) lines")
                }
            }
            Section("Window") {
                Toggle("Show comments panel", isOn: $showComments)
            }
            Section {
                Text("Syntax colors follow the system light/dark appearance.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .padding(.vertical, 8)
    }
}
