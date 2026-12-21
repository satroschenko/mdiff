import AppKit
import MDiffCore
import Observation

enum DiffMode: String, CaseIterable, Identifiable {
    case split, unified
    var id: String { rawValue }
}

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
    var loadError: String?
    var isLoading = true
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
            return d
        } catch {
            loadError = "\(error)"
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

    private func save() {
        do { try store.saveAnnotations(sessionID, annotations) } catch { loadError = "autosave failed: \(error)" }
    }

    func finish() {
        save()
        try? store.setStatus(sessionID, .done)
        onClose?()
    }

    func cancel() {
        if !annotations.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Discard review?"
            alert.informativeText = "\(annotations.count) comment(s) will not be sent. The caller gets \"cancelled\"."
            alert.addButton(withTitle: "Discard")
            alert.addButton(withTitle: "Keep Reviewing")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        try? store.setStatus(sessionID, .cancelled)
        onClose?()
    }
}
