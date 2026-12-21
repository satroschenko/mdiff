import MDiffCore
import SwiftUI

struct CommentsPanel: View {
    let model: ReviewModel
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize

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
            VStack(spacing: 10) {
                Image(systemName: "text.bubble").font(.system(size: 28)).foregroundStyle(.tertiary)
                Text("No comments yet").font(.system(size: fontSize, weight: .semibold))
                Text("Click + next to a line number, or drag over several line numbers to comment on a range.")
                    .font(.system(size: Prefs.panelHeaderSize(fontSize))).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(grouped, id: \.path) { group in
                    Section {
                        ForEach(group.items) { a in
                            Button {
                                model.selectedPath = a.path
                                model.jumpRequest = a
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(targetLabel(a.target)).font(.system(size: Prefs.panelHeaderSize(fontSize))).foregroundStyle(.secondary)
                                        if a.stale { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.system(size: Prefs.panelHeaderSize(fontSize))) }
                                    }
                                    Text(a.text).lineLimit(3).font(.system(size: fontSize))
                                        .foregroundStyle(.primary)
                                    if a.id != group.items.last?.id { Divider().padding(.top, 6) }
                                }
                                .padding(.top, 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Edit") { model.edit(a.id) }
                                Button("Delete", role: .destructive) { model.remove(id: a.id) }
                            }
                        }
                    } header: {
                        Text((group.path as NSString).lastPathComponent)
                            .font(.system(size: Prefs.panelHeaderSize(fontSize), weight: .semibold))
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }
}
