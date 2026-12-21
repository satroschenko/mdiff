import MDiffCore
import SwiftUI

struct CommentsPanel: View {
    let model: ReviewModel

    private var grouped: [(path: String, items: [Annotation])] {
        Dictionary(grouping: model.annotations, by: \.path)
            .map { ($0.key, $0.value.sorted { line($0) < line($1) }) }
            .sorted { $0.path < $1.path }
    }

    private func line(_ a: Annotation) -> Int {
        if case let .lines(_, s, _, _) = a.target { return s }
        return 0
    }

    var body: some View {
        if model.annotations.isEmpty {
            ContentUnavailableView {
                Label("No comments yet", systemImage: "text.bubble")
            } description: {
                Text("Hover a line number and click +, or drag over line numbers to comment on a range.")
            }
        } else {
            List {
                ForEach(grouped, id: \.path) { group in
                    Section((group.path as NSString).lastPathComponent) {
                        ForEach(group.items) { a in
                            Button {
                                model.selectedPath = a.path
                                model.jumpRequest = a
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(targetLabel(a.target)).font(.caption).foregroundStyle(.secondary)
                                        if a.stale { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption) }
                                    }
                                    Text(a.text).lineLimit(2).font(.callout)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Edit") { model.edit(a.id) }
                                Button("Delete", role: .destructive) { model.remove(id: a.id) }
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }
}
