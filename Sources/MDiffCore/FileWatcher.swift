import CoreServices
import Foundation

/// FSEvents watcher over one or more directories; calls `onChange` on a private serial queue
/// (coalesced by FSEvents latency) when a relevant path changes.
public final class FileWatcher: @unchecked Sendable {
    private var stream: FSEventStreamRef?
    private let roots: [String]
    private let queue = DispatchQueue(label: "mdiff.filewatcher")
    private let onChange: @Sendable () -> Void

    public init?(roots: [String], onChange: @escaping @Sendable () -> Void) {
        guard !roots.isEmpty else { return nil }
        self.roots = roots
        self.onChange = onChange
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                       retain: nil, release: nil, copyDescription: nil)
        let cb: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let me = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            if ProcessInfo.processInfo.environment["MDIFF_DEBUG_FS"] != nil { print("FSEVENT", list) }
            let relevant = list.prefix(count).contains { p in me.roots.contains { WatchFilter.isRelevant(p, root: $0) } }
            if relevant { me.onChange() }
        }
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard let s = FSEventStreamCreate(nil, cb, &ctx, roots as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, flags) else {
            return nil
        }
        stream = s
        FSEventStreamSetDispatchQueue(s, queue)
        FSEventStreamStart(s)
    }

    public func stop() {
        guard let s = stream else { return }
        FSEventStreamStop(s)
        FSEventStreamInvalidate(s)
        FSEventStreamRelease(s)
        stream = nil
    }

    deinit { stop() }
}
