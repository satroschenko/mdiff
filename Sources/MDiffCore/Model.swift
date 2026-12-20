import Foundation

public enum Side: String, Codable, Sendable { case old, new }

public enum LineKind: String, Codable, Sendable { case context, added, removed }

public struct DiffLine: Equatable, Hashable, Sendable {
    public var kind: LineKind
    public var oldNumber: Int?
    public var newNumber: Int?
    public var text: String

    public init(kind: LineKind, oldNumber: Int?, newNumber: Int?, text: String) {
        self.kind = kind
        self.oldNumber = oldNumber
        self.newNumber = newNumber
        self.text = text
    }
}

public enum FileStatus: String, Codable, Sendable { case added, modified, deleted, renamed, contextOnly }

public struct FileChange: Equatable, Hashable, Sendable, Identifiable {
    public var path: String
    public var oldPath: String?
    public var status: FileStatus
    public var id: String { path }

    public init(path: String, oldPath: String? = nil, status: FileStatus) {
        self.path = path
        self.oldPath = oldPath
        self.status = status
    }
}

public struct FileDiff: Equatable, Sendable {
    public var change: FileChange
    public var lines: [DiffLine]
    public var isBinary: Bool

    public init(change: FileChange, lines: [DiffLine], isBinary: Bool = false) {
        self.change = change
        self.lines = lines
        self.isBinary = isBinary
    }
}
