import Foundation

public enum SessionStatus: String, Codable, Sendable { case open, done, cancelled }

public struct SessionInfo: Codable, Equatable, Sendable {
    public var id: String
    public var request: ReviewRequest
    public var status: SessionStatus
    public var createdAt: Date
    public var updatedAt: Date
}

/// File-based session state shared by the CLI and the app:
/// `<id>.json` (SessionInfo), `<id>.annotations.json`, `<id>.md` (formatted output).
public struct SessionStore: Sendable {
    public let root: URL

    public init(root: URL = SessionStore.defaultRoot) { self.root = root }

    public static var defaultRoot: URL {
        if let home = ProcessInfo.processInfo.environment["MDIFF_HOME"], !home.isEmpty {
            return URL(fileURLWithPath: home).appendingPathComponent("sessions")
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".mdiff/sessions")
    }

    private func url(_ id: String, _ ext: String) -> URL { root.appendingPathComponent("\(id).\(ext)") }
    public func markdownURL(_ id: String) -> URL { url(id, "md") }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, enc in
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var c = enc.singleValueContainer()
            try c.encode(f.string(from: date))
        }
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            f.formatOptions = [.withInternetDateTime]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "bad date \(s)"))
        }
        return d
    }()

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Self.encoder.encode(value).write(to: url, options: .atomic)
    }

    public func create(_ r: ReviewRequest) throws -> SessionInfo {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var id: String
        repeat {
            id = String(format: "%08x", UInt32.random(in: 0...UInt32.max))
        } while FileManager.default.fileExists(atPath: url(id, "json").path)
        let now = Date()
        let info = SessionInfo(id: id, request: r, status: .open, createdAt: now, updatedAt: now)
        try write(info, to: url(id, "json"))
        try saveAnnotations(id, [])
        return info
    }

    public func info(_ id: String) throws -> SessionInfo {
        guard let data = try? Data(contentsOf: url(id, "json")) else { throw MDiffError.sessionNotFound(id) }
        return try Self.decoder.decode(SessionInfo.self, from: data)
    }

    public func setStatus(_ id: String, _ s: SessionStatus) throws {
        var i = try info(id)
        i.status = s
        i.updatedAt = Date()
        try write(i, to: url(id, "json"))
    }

    public func saveAnnotations(_ id: String, _ a: [Annotation]) throws {
        try write(a, to: url(id, "annotations.json"))
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(AnnotationFormatter.format(a).utf8).write(to: markdownURL(id), options: .atomic)
    }

    public func annotations(_ id: String) throws -> [Annotation] {
        guard let data = try? Data(contentsOf: url(id, "annotations.json")) else {
            _ = try info(id)   // throws sessionNotFound for unknown ids
            return []
        }
        return try Self.decoder.decode([Annotation].self, from: data)
    }

    public func list() throws -> [SessionInfo] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return [] }
        return names.filter { $0.hasSuffix(".json") && !$0.hasSuffix(".annotations.json") }
            .compactMap { try? info(String($0.dropLast(5))) }
            .sorted { $0.createdAt > $1.createdAt }
    }
}
