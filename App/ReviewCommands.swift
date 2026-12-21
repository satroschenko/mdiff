import MDiffCore
import SwiftUI

/// The review in the key window, for menu commands.
@MainActor @Observable
final class ActiveReview {
    static let shared = ActiveReview()
    var model: ReviewModel?
}

struct ReviewCommands: Commands {
    @Bindable var active = ActiveReview.shared
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize
    @AppStorage(Prefs.fileListStyle) private var fileListStyle = "tree"

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Bigger Text") { fontSize = min(Prefs.fontSizeRange.upperBound, fontSize + 1) }
                .keyboardShortcut("+", modifiers: .command)
            Button("Smaller Text") { fontSize = max(Prefs.fontSizeRange.lowerBound, fontSize - 1) }
                .keyboardShortcut("-", modifiers: .command)
            Button("Default Text Size") { fontSize = Prefs.defaultFontSize }
                .keyboardShortcut("0", modifiers: .command)
            Divider()
            Picker("Files", selection: $fileListStyle) {
                Text("As Tree").tag("tree")
                Text("As List").tag("list")
            }
            Divider()
        }
        CommandGroup(replacing: .textEditing) {   // replaces the default Find submenu (⌘F conflict)
            Button("Find in File") { active.model?.showSearch() }
                .keyboardShortcut("f", modifiers: .command)
            Button("Find Next") { active.model?.searchStep(1) }
                .keyboardShortcut("g", modifiers: .command)
            Button("Find Previous") { active.model?.searchStep(-1) }
                .keyboardShortcut("g", modifiers: [.command, .shift])
        }
        CommandMenu("Review") {
            Button("Next File") { active.model?.selectFile(offset: 1) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            Button("Previous File") { active.model?.selectFile(offset: -1) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            Divider()
            Button("Next Change") { active.model?.navRequest = .nextChange }
                .keyboardShortcut("]", modifiers: .command)
            Button("Previous Change") { active.model?.navRequest = .prevChange }
                .keyboardShortcut("[", modifiers: .command)
            Divider()
            Button("Next Comment") { active.model?.jumpComment(forward: true) }
                .keyboardShortcut("]", modifiers: [.command, .option])
            Button("Previous Comment") { active.model?.jumpComment(forward: false) }
                .keyboardShortcut("[", modifiers: [.command, .option])
            Divider()
            Button("Side by Side") { active.model?.mode = .split }
                .keyboardShortcut("1", modifiers: .command)
            Button("Unified View") { active.model?.mode = .unified }
                .keyboardShortcut("2", modifiers: .command)
            Divider()
            Button("Comment on File") { active.model?.commentOnSelectedFile() }
                .keyboardShortcut("k", modifiers: [.command, .shift])
        }
    }
}
