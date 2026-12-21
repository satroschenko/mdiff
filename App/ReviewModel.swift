import AppKit
import MDiffCore
import Observation

@MainActor @Observable
final class ReviewModel {
    let sessionID: String
    private(set) var request: ReviewRequest
    private(set) var files: [FileChange] = []
    var selectedPath: String?
    private(set) var diffs: [String: FileDiff] = [:]
    private(set) var annotations: [Annotation] = []
    var mode: DiffMode = DiffMode(rawValue: UserDefaults.standard.string(forKey: "diffMode") ?? "") ?? .split {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "diffMode") }
    }
    /// fatal: the file list could not be loaded
    var loadError: String?
    /// per-file diff errors; other files stay reviewable
    private(set) var fileErrors: [String: String] = [:]
    /// last autosave failure, shown as a banner
    var saveError: String?
    var isLoading = true
    /// files on disk changed since the diff was loaded (spec §7.6: frozen snapshot + banner)
    private(set) var filesChanged = false
    /// bumped on every reload so views re-fetch diffs
    private(set) var reloadGeneration = 0
    @ObservationIgnored private var watcher: FileWatcher?
    var onClose: (() -> Void)?

    @ObservationIgnored private let store: SessionStore
    @ObservationIgnored private let loader: DiffLoader

    init(sessionID: String, store: SessionStore = .init(), loader: DiffLoader = .init()) throws {
        self.sessionID = sessionID
        self.store = store
        self.loader = loader
        self.request = try store.info(sessionID).request
        self.annotations = (try? store.annotations(sessionID)) ?? []
    }

    var windowTitle: String {
        if let t = request.title { return t }
        let repo = URL(fileURLWithPath: request.cwd).lastPathComponent
        var what: String
        switch (request.base, request.against) {
        case let (b?, a?): what = "\(b)..\(a)"
        case let (b?, nil): what = b
        default: what = request.staged ? "staged" : "uncommitted"
        }
        if request.allFiles { what += " (all files)" }
        return "\(repo) — \(what)"
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        let req = request, loader = loader
        do {
            files = try await Task.detached { try loader.files(for: req) }.value
            if selectedPath == nil || !files.contains(where: { $0.path == selectedPath }) {
                selectedPath = files.first?.path
            }
            startWatching()
        } catch {
            loadError = "\(error)"
        }
    }

    private func startWatching() {
        guard watcher == nil, request.against == nil else { return }   // a two-ref diff never changes
        var roots: [String] = []
        let repoRoot = loader.repoRoot(cwd: request.cwd)
        if let repoRoot { roots.append(repoRoot) }
        for f in files where f.status == .contextOnly && f.path.hasPrefix("/") {
            roots.append((f.path as NSString).deletingLastPathComponent)
        }
        // build output, node_modules etc. (gitignored) shouldn't raise the "files changed" banner
        let filter: @Sendable ([String]) -> [String] = { paths in
            guard let repoRoot else { return paths }
            let check = { (p: String) in WatchFilter.isRelevant(p, root: repoRoot) && !p.contains("/.git/") }
            let inRepo = paths.filter(check)
            let outside = paths.filter { !check($0) }
            return outside + GitIgnore.unignored(inRepo, root: repoRoot, git: ProcessGitRunner())
        }
        watcher = FileWatcher(roots: Array(Set(roots)), filter: filter) { [weak self] in
            Task { @MainActor in self?.filesChanged = true }
        }
    }

    /// Re-reads the file list and diffs, moving comments to their new lines.
    func reload() async {
        commitPendingDraft()
        let req = request, loader = loader
        do {
            let newFiles = try await Task.detached { try loader.files(for: req) }.value
            let present = Set(newFiles.map(\.path))
            let wanted = Set(diffs.keys).union(annotations.map(\.path)).intersection(present)
            var newDiffs: [String: FileDiff] = [:]
            for path in wanted {
                guard let change = newFiles.first(where: { $0.path == path }) else { continue }
                newDiffs[path] = try await Task.detached { try loader.diff(for: change, request: req) }.value
            }
            annotations = ReloadPlanner.reconcile(annotations, oldDiffs: diffs, newDiffs: newDiffs, presentPaths: present)
            files = newFiles
            diffs = newDiffs
            fileErrors = [:]
            if let sel = selectedPath, !present.contains(sel) { selectedPath = files.first?.path }
            filesChanged = false
            reloadGeneration += 1
            save()
        } catch {
            loadError = "\(error)"
        }
    }

    func diff(for path: String) async -> FileDiff? {
        if let d = diffs[path] { return d }
        guard let change = files.first(where: { $0.path == path }) else { return nil }
        let req = request, loader = loader
        do {
            let d = try await Task.detached { try loader.diff(for: change, request: req) }.value
            diffs[path] = d
            fileErrors[path] = nil
            return d
        } catch {
            fileErrors[path] = "\(error)"
            return nil
        }
    }

    func annotations(for path: String) -> [Annotation] { annotations.filter { $0.path == path } }

    func addOrUpdate(_ a: Annotation) {
        if let i = annotations.firstIndex(where: { $0.id == a.id }) { annotations[i] = a } else { annotations.append(a) }
        save()
    }

    func remove(id: UUID) {
        annotations.removeAll { $0.id == id }
        save()
    }

    // MARK: - comment drafting

    var draft: DraftTarget? {
        didSet { if draft?.editing != oldValue?.editing || draft?.target != oldValue?.target || draft?.path != oldValue?.path { draftText = draft?.text ?? "" } }
    }
    /// text being typed; kept outside `draft` so typing doesn't rebuild the table
    var draftText = ""
    /// set by the comments panel; consumed (and cleared) by the diff table to scroll
    var jumpRequest: Annotation?
    private(set) var expanded: [String: Set<Int>] = [:]

    func expandedKey(_ path: String) -> String { "\(path)|\(mode.rawValue)" }
    func expandedSet(for path: String) -> Set<Int> { expanded[expandedKey(path)] ?? [] }
    func expand(_ lowerBound: Int, in path: String) { expanded[expandedKey(path), default: []].insert(lowerBound) }

    func anchor(for target: AnnotationTarget, in diff: FileDiff) -> [String] { AnchorBuilder.anchor(for: target, in: diff) }

    /// Spec §7.4: moving on (clicking another line, Edit, Reload) saves what was typed instead of dropping it.
    func commitPendingDraft() {
        guard let d = draft else { return }
        let text = draftText
        draft = nil
        if let a = DraftCommit.annotation(from: d, text: text, existing: annotations) { addOrUpdate(a) }
    }

    var hasUnsavedDraft: Bool { draft != nil && !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func beginComment(lines: [DiffLine], path: String) {
        guard let diff = diffs[path], let target = RangeRules.target(for: lines) else { return }
        commitPendingDraft()
        draft = DraftTarget(path: path, target: target, anchor: anchor(for: target, in: diff))
    }

    func extendDraft(to target: AnnotationTarget) {
        guard let d = draft, let diff = diffs[d.path] else { return }
        let text = draftText
        draft = DraftTarget(path: d.path, target: target, anchor: anchor(for: target, in: diff), editing: d.editing, text: text)
        draftText = text
    }

    func beginFileComment(path: String) {
        commitPendingDraft()
        draft = DraftTarget(path: path, target: .file, anchor: [])
    }

    func edit(_ id: UUID) {
        commitPendingDraft()
        guard let a = annotations.first(where: { $0.id == id }) else { return }
        selectedPath = a.path
        draft = DraftTarget(path: a.path, target: a.target, anchor: a.anchor, editing: id, text: a.text)
    }

    func commitDraft(text: String) {
        draftText = text
        commitPendingDraft()
    }

    func cancelDraft() { draft = nil }

    // MARK: - navigation & search

    enum NavRequest: Equatable { case nextChange, prevChange }
    /// consumed (and cleared) by the diff table
    var navRequest: NavRequest?
    @ObservationIgnored private var lastJumped: UUID?

    var searchVisible = false
    var searchQuery = ""
    var searchIndex = 0
    var searchMatchCount = 0

    func showSearch() { searchVisible = true }
    func hideSearch() { searchVisible = false; searchQuery = ""; searchIndex = 0 }
    func searchStep(_ delta: Int) {
        guard searchMatchCount > 0 else { return }
        searchVisible = true
        searchIndex = ((searchIndex + delta) % searchMatchCount + searchMatchCount) % searchMatchCount
    }

    /// file order as shown in the tree
    var orderedPaths: [String] {
        func flatten(_ nodes: [FileNode]) -> [String] {
            nodes.flatMap { n in n.change.map { [$0.path] } ?? flatten(n.children ?? []) }
        }
        return flatten(FileTreeBuilder.build(files))
    }

    func selectFile(offset: Int) {
        let paths = orderedPaths
        guard !paths.isEmpty else { return }
        let i = selectedPath.flatMap { paths.firstIndex(of: $0) } ?? -1
        selectedPath = paths[max(0, min(paths.count - 1, i + offset))]
    }

    func jumpComment(forward: Bool) {
        guard let next = ReviewNavigation.nextComment(after: lastJumped, in: annotations, forward: forward) else { return }
        lastJumped = next.id
        selectedPath = next.path
        jumpRequest = next
    }

    func commentOnSelectedFile() {
        if let p = selectedPath { beginFileComment(path: p) }
    }

    private func save() {
        do {
            try store.saveAnnotations(sessionID, annotations)
            saveError = nil
        } catch {
            saveError = "Autosave failed: \(error)"
        }
    }

    func finish() {
        commitPendingDraft()
        save()
        try? store.setStatus(sessionID, .done)
        watcher?.stop()
        onClose?()
    }

    func cancel() {
        if !annotations.isEmpty || hasUnsavedDraft {
            let alert = NSAlert()
            alert.messageText = "Discard review?"
            alert.informativeText = "\(annotations.count + (hasUnsavedDraft ? 1 : 0)) comment(s) will not be sent. The caller gets \"cancelled\"."
            alert.addButton(withTitle: "Discard")
            alert.addButton(withTitle: "Keep Reviewing")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        try? store.setStatus(sessionID, .cancelled)
        watcher?.stop()
        onClose?()
    }
}
