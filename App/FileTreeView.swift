import MDiffCore
import SwiftUI

struct FileNode: Identifiable, Hashable {
    let id: String          // full path for files, "dir:" + path for directories
    let name: String
    var children: [FileNode]?
    var change: FileChange?
}

enum FileTreeBuilder {
    static func build(_ files: [FileChange]) -> [FileNode] {
        final class Dir {
            var dirs: [String: Dir] = [:]
            var files: [FileChange] = []
        }
        let root = Dir()
        var absolute: [FileChange] = []
        for f in files {
            if f.path.hasPrefix("/") { absolute.append(f); continue }
            var comps = f.path.split(separator: "/").map(String.init)
            comps.removeLast()
            var d = root
            for c in comps {
                if d.dirs[c] == nil { d.dirs[c] = Dir() }
                d = d.dirs[c]!
            }
            d.files.append(f)
        }
        func nodes(_ d: Dir, prefix: String) -> [FileNode] {
            var out: [FileNode] = d.dirs.keys.sorted().map { name in
                var sub = d.dirs[name]!
                var label = name
                var path = prefix + name
                // compact single-child directory chains: src/app/x
                while sub.files.isEmpty && sub.dirs.count == 1, let (n, s) = sub.dirs.first {
                    label += "/" + n
                    path += "/" + n
                    sub = s
                }
                return FileNode(id: "dir:" + path, name: label, children: nodes(sub, prefix: path + "/"))
            }
            out += d.files.sorted { $0.path < $1.path }.map {
                FileNode(id: $0.path, name: ($0.path as NSString).lastPathComponent, children: nil, change: $0)
            }
            return out
        }
        return nodes(root, prefix: "") + absolute.map {
            FileNode(id: $0.path, name: ($0.path as NSString).lastPathComponent, children: nil, change: $0)
        }
    }
}

struct FileTreeView: View {
    @Bindable var model: ReviewModel
    @State private var onlyCommented = false
    /// directories the user folded; everything starts expanded
    @State private var collapsed: Set<String> = []

    private var visibleFiles: [FileChange] {
        guard onlyCommented else { return model.files }
        let commented = Set(model.annotations.map(\.path))
        return model.files.filter { commented.contains($0.path) }
    }

    var body: some View {
        VStack(spacing: 0) {
            List(selection: Binding(get: { model.selectedPath }, set: { id in
                if let id, !id.hasPrefix("dir:") { model.selectedPath = id }
            })) {
                TreeNodes(nodes: FileTreeBuilder.build(visibleFiles), model: model, collapsed: $collapsed)
            }
            .listStyle(.sidebar)
            Divider()
            Toggle("Only commented", isOn: $onlyCommented)
                .toggleStyle(.checkbox)
                .font(.callout)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct FileRow: View {
    let node: FileNode
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            if let c = node.change {
                Image(systemName: icon(c.status)).foregroundStyle(color(c.status)).frame(width: 14)
            } else {
                Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 14)
            }
            Text(node.name).lineLimit(1).truncationMode(.middle)
                .help(node.change?.oldPath.map { "\($0) → \(node.change!.path)" } ?? node.change?.path ?? node.name)
            Spacer()
            if count > 0 {
                Text("\(count)")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(Color.yellow.opacity(0.8)))
                    .foregroundStyle(.black)
            }
        }
    }

    func icon(_ s: FileStatus) -> String {
        switch s {
        case .added: return "plus.square"
        case .deleted: return "minus.square"
        case .modified: return "pencil"
        case .renamed: return "arrow.right.square"
        case .contextOnly: return "doc"
        }
    }

    func color(_ s: FileStatus) -> Color {
        switch s {
        case .added: return .green
        case .deleted: return .red
        case .modified: return .orange
        case .renamed: return .blue
        case .contextOnly: return .secondary
        }
    }
}

/// Recursive tree with directories expanded by default.
struct TreeNodes: View {
    let nodes: [FileNode]
    let model: ReviewModel
    @Binding var collapsed: Set<String>

    var body: some View {
        ForEach(nodes) { node in
            if let children = node.children {
                DisclosureGroup(isExpanded: Binding(get: { !collapsed.contains(node.id) }, set: { open in
                    if open { collapsed.remove(node.id) } else { collapsed.insert(node.id) }
                })) {
                    TreeNodes(nodes: children, model: model, collapsed: $collapsed)
                } label: {
                    FileRow(node: node, count: 0)
                }
                .tag(node.id)
            } else {
                FileRow(node: node, count: model.annotations.filter { $0.path == node.id }.count)
                    .tag(node.id)
            }
        }
    }
}
