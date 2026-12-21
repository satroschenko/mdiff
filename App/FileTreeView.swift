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
    @AppStorage(Prefs.fileListStyle) private var style = "tree"
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize

    private var visibleFiles: [FileChange] {
        guard onlyCommented else { return model.files }
        let commented = Set(model.annotations.map(\.path))
        return model.files.filter { commented.contains($0.path) }
    }

    private var selection: Binding<String?> {
        Binding(get: { model.selectedPath }, set: { id in
            if let id, !id.hasPrefix("dir:") { model.selectedPath = id }
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            if style == "list" {
                List(selection: selection) {
                    ForEach(FileGrouping.byDirectory(visibleFiles), id: \.directory) { group in
                        Section {
                            ForEach(group.files) { f in
                                FileRow(node: FileNode(id: f.path, name: (f.path as NSString).lastPathComponent, children: nil, change: f),
                                        count: model.annotations.filter { $0.path == f.path }.count)
                                    .tag(f.path)
                            }
                        } header: {
                            Text(group.directory.isEmpty ? "/" : group.directory)
                                .font(.system(size: Prefs.panelHeaderSize(fontSize), weight: .semibold))
                        }
                    }
                }
                .listStyle(.sidebar)
                .font(.system(size: fontSize))
            } else {
                List(selection: selection) {
                    TreeNodes(nodes: FileTreeBuilder.build(visibleFiles), model: model, collapsed: $collapsed)
                }
                .listStyle(.sidebar)
                .font(.system(size: fontSize))
            }
            Divider()
            HStack(spacing: 8) {
                Toggle("Only commented", isOn: $onlyCommented)
                    .toggleStyle(.checkbox)
                Spacer()
                Picker("Show files as", selection: $style) {
                    Image(systemName: "list.bullet.indent").help("Folder tree").tag("tree")
                    Image(systemName: "list.bullet").help("Flat list grouped by folder").tag("list")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .font(.callout)
            .padding(8)
        }
    }
}

struct FileRow: View {
    let node: FileNode
    let count: Int
    @AppStorage(Prefs.fontSize) private var fontSize = Prefs.defaultFontSize

    var body: some View {
        HStack(spacing: 6) {
            if let c = node.change {
                Image(systemName: icon(c.status)).foregroundStyle(color(c.status)).font(.system(size: fontSize - 1)).frame(width: fontSize + 2)
            } else {
                Image(systemName: "folder.fill").foregroundStyle(Color(nsColor: .systemBlue)).font(.system(size: fontSize - 1)).frame(width: fontSize + 2)
            }
            Text(node.name).font(.system(size: fontSize)).lineLimit(1).truncationMode(.middle)
                .help(node.change?.oldPath.map { "\($0) → \(node.change!.path)" } ?? node.change?.path ?? node.name)
            Spacer()
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: max(9, fontSize - 3), weight: .bold))
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(Color.commentBadge))
                    .foregroundStyle(.white)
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
