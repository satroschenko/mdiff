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

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.text").foregroundStyle(.secondary)
            if let old = change.oldPath {
                Text(old).foregroundStyle(.secondary).strikethrough()
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
            }
            Text(change.path).font(.system(.body, design: .monospaced)).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
            if isBinary { Text("binary").font(.caption).padding(.horizontal, 5).background(Capsule().fill(.quaternary)) }
            Spacer()
            Button {
                model.beginFileComment(path: change.path)
            } label: {
                Label("Comment on file", systemImage: "text.bubble")
            }
            .buttonStyle(.borderless)
            .help("Add a comment about the whole file")
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(.bar)
    }
}

struct CommentCard: View {
    let annotation: Annotation
    let model: ReviewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "text.bubble.fill").foregroundStyle(.yellow)
                Text(targetLabel(annotation.target)).font(.caption).foregroundStyle(.secondary)
                if annotation.stale {
                    Text("line not found").font(.caption2.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 5).background(Capsule().fill(.orange))
                        .help("The commented line changed on disk; the line number may be outdated")
                }
                Spacer()
                Button("Edit") { model.edit(annotation.id) }.buttonStyle(.borderless).font(.caption)
                Button(role: .destructive) { model.remove(id: annotation.id) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).font(.caption).help("Delete comment")
            }
            Text(annotation.text)
                .font(.system(size: 13))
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

    private var isEmpty: Bool { model.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(targetLabel(draft.target)).font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $model.draftText)
                .font(.system(size: 13))
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor.opacity(0.6)))
                .frame(height: 80)
            HStack {
                Text("⌘↵ to save · Esc to cancel").font(.caption2).foregroundStyle(.tertiary)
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
