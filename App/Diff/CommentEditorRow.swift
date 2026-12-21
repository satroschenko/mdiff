import MDiffCore
import SwiftUI

func targetLabel(_ t: AnnotationTarget) -> String {
    switch t {
    case .file: return "File comment"
    case let .lines(side, s, e, _):
        let range = s == e ? "Line \(s)" : "Lines \(s)–\(e)"
        return side == .old ? "\(range) (old)" : range
    }
}

struct FileHeaderView: View {
    let change: FileChange
    let isBinary: Bool
    let model: ReviewModel
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.text").foregroundStyle(.secondary)
            if let old = change.oldPath {
                Text(old).foregroundStyle(.secondary).strikethrough()
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
            }
            Text(change.path).font(.system(size: fontSize, design: .monospaced)).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
            if isBinary { Text("binary").font(.caption).padding(.horizontal, 5).background(Capsule().fill(.quaternary)) }
            Spacer()
            Button {
                model.beginFileComment(path: change.path)
            } label: {
                Label("Comment on file", systemImage: "text.bubble")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.tint)
            .help("Add a comment about the whole file")
        }
        .font(.system(size: Prefs.panelHeaderSize(fontSize) + 1))
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(.bar)
    }
}

struct CommentCard: View {
    let annotation: Annotation
    let model: ReviewModel
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "text.bubble.fill").foregroundStyle(Color.commentAccent)
                Text(targetLabel(annotation.target)).font(.system(size: Prefs.panelHeaderSize(fontSize), weight: .medium))
                    .foregroundStyle(Color.commentAccent)
                if annotation.stale {
                    Text("line not found").font(.system(size: Prefs.panelHeaderSize(fontSize) - 1, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 1).background(Capsule().fill(.orange))
                        .help("The commented line changed on disk; the line number may be outdated")
                }
                Spacer()
                Button("Edit") { model.edit(annotation.id) }.buttonStyle(.borderless).font(.system(size: Prefs.panelHeaderSize(fontSize)))
                Button(role: .destructive) { model.remove(id: annotation.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).font(.system(size: Prefs.panelHeaderSize(fontSize))).help("Delete comment")
            }
            Text(annotation.text)
                .font(.system(size: fontSize))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.yellow.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.yellow.opacity(0.45)))
    }
}

struct CommentEditor: View {
    let draft: DraftTarget
    @Bindable var model: ReviewModel
    @FocusState private var focused: Bool
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize

    private var isEmpty: Bool { model.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "text.bubble.fill")
                Text(targetLabel(draft.target)).font(.system(size: Prefs.panelHeaderSize(fontSize), weight: .medium))
            }
            .foregroundStyle(Color.commentAccent)
            TextEditor(text: $model.draftText)
                .font(.system(size: fontSize))
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor.opacity(0.6)))
                .frame(height: Prefs.editorTextHeight(fontSize))
            HStack {
                Text("⌘↵ to save · Esc to cancel").font(.system(size: Prefs.panelHeaderSize(fontSize) - 1)).foregroundStyle(.tertiary)
                Spacer()
                Button("Cancel") { model.cancelDraft() }
                    .keyboardShortcut(.cancelAction)
                Button(draft.editing == nil ? "Comment" : "Save") { model.commitDraft(text: model.draftText) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)   // Done is disabled while a draft exists
                    .disabled(isEmpty)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.08)))
        .onAppear { DispatchQueue.main.async { focused = true } }
    }
}
