import MDiffCore
import SwiftUI

struct ReviewWindowView: View {
    @Bindable var model: ReviewModel
    @AppStorage("showCommentsPanel") private var showComments = true

    var body: some View {
        NavigationSplitView {
            FileTreeView(model: model)
                .navigationSplitViewColumnWidth(min: 180, ideal: 260, max: 500)
        } detail: {
            detail
        }
        .inspector(isPresented: $showComments) {
            CommentsPanel(model: model)
                .inspectorColumnWidth(min: 220, ideal: 300, max: 500)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Mode", selection: $model.mode) {
                    Text("Split").tag(DiffMode.split)
                    Text("Unified").tag(DiffMode.unified)
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Cancel") { model.cancel() }
                Button { model.finish() } label: {
                    Label("Done (\(model.annotations.count))", systemImage: "checkmark.circle.fill")
                        .labelStyle(.titleAndIcon)
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(model.draft != nil)
                .help(model.draft != nil ? "Finish or cancel the comment you are writing first" : "Send comments and close (⌘↵)")
                Button { showComments.toggle() } label: { Image(systemName: "sidebar.right") }
                    .help("Toggle comments panel (⌘⇧C)")
                    .keyboardShortcut("c", modifiers: [.command, .shift])
            }
        }
        .navigationTitle(model.windowTitle)
        .navigationSubtitle("\(model.files.count) file\(model.files.count == 1 ? "" : "s")")
        .frame(minWidth: 900, minHeight: 500)
    }

    @ViewBuilder private var detail: some View {
        if let err = model.loadError {
            ContentUnavailableView("Cannot load diff", systemImage: "exclamationmark.triangle", description: Text(err))
        } else if model.isLoading {
            ProgressView()
        } else if model.files.isEmpty {
            ContentUnavailableView("No changes", systemImage: "checkmark.seal", description: Text("Nothing to review."))
        } else if let path = model.selectedPath {
            VStack(spacing: 0) {
                if model.filesChanged {
                    HStack {
                        Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.orange)
                        Text("Files changed on disk. The diff shows the state when the review started.")
                            .font(.callout)
                        Spacer()
                        Button("Reload") { Task { await model.reload() } }
                            .keyboardShortcut("r", modifiers: .command)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.orange.opacity(0.15))
                    Divider()
                }
                DiffPane(model: model, path: path)
                    .id(path)
            }
        } else {
            ContentUnavailableView("Select a file", systemImage: "doc.text")
        }
    }
}

struct DiffPane: View {
    let model: ReviewModel
    let path: String
    @AppStorage("fontSize") private var fontSize = 12.0
    @AppStorage("collapseThreshold") private var collapseThreshold = 8

    var body: some View {
        VStack(spacing: 0) {
            if model.searchVisible { SearchBar(model: model); Divider() }
            if let err = model.saveError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.red.opacity(0.8))
            }
            if let err = model.fileErrors[path] {
                ContentUnavailableView("Cannot load this file", systemImage: "exclamationmark.triangle", description: Text(err))
            } else if let diff = model.diffs[path] {
                // binary files have no lines: the table shows only the header and file-level comments
                DiffTableView(diff: diff, model: model, mode: model.mode, fontSize: fontSize,
                              collapseThreshold: collapseThreshold,
                              searchQuery: model.searchVisible ? model.searchQuery : "", searchIndex: model.searchIndex)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: "\(path)|\(model.reloadGeneration)") { _ = await model.diff(for: path) }
    }
}

struct SearchBar: View {
    @Bindable var model: ReviewModel
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find in file", text: $model.searchQuery)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { model.searchStep(NSEvent.modifierFlags.contains(.shift) ? -1 : 1) }
                .onChange(of: model.searchQuery) { model.searchIndex = 0 }
                .onExitCommand { model.hideSearch() }
            if !model.searchQuery.isEmpty {
                Text(model.searchMatchCount == 0 ? "No matches" : "\(model.searchIndex + 1) of \(model.searchMatchCount)")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            Button { model.searchStep(-1) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.borderless).disabled(model.searchMatchCount == 0)
            Button { model.searchStep(1) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.borderless).disabled(model.searchMatchCount == 0)
            Button("Done") { model.hideSearch() }
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.bar)
        .onAppear { DispatchQueue.main.async { focused = true } }
    }
}
