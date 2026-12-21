import CoreServices
import Foundation

/// FSEvents watcher over one or more directories; calls `onChange` on a private serial queue
/// (coalesced by FSEvents latency) when a relevant path changes.
public final class FileWatcher: @unchecked Sendable {
    /// Everything the callback needs, owned by the FSEvents stream (retained/released through the context),
    /// so a late callback never touches a deallocated watcher.
    private final class Handler {
        let roots: [String]
        let filter: @Sendable ([String]) -> [String]
        let onChange: @Sendable () -> Void
        init(roots: [String], filter: @escaping @Sendable ([String]) -> [String], onChange: @escaping @Sendable () -> Void) {
            self.roots = roots; self.filter = filter; self.onChange = onChange
        }
    }

    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "mdiff.filewatcher")

    /// `filter` gets the relevant changed paths (on the watcher's queue) and returns the ones that matter,
    /// e.g. dropping gitignored build output.
    public init?(roots: [String], filter: @escaping @Sendable ([String]) -> [String] = { $0 },
                 onChange: @escaping @Sendable () -> Void) {
        guard !roots.isEmpty else { return nil }
        let handler = Handler(roots: roots, filter: filter, onChange: onChange)
        var ctx = FSEventStreamContext(
            version: 0, info: Unmanaged.passRetained(handler).toOpaque(),
            retain: nil,
            release: { info in if let info { Unmanaged<Handler>.fromOpaque(info).release() } },
            copyDescription: nil)
        let cb: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let h = Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue()
            let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            if ProcessInfo.processInfo.environment["MDIFF_DEBUG_FS"] != nil { print("FSEVENT", list) }
            let relevant = list.prefix(count).filter { p in h.roots.contains { WatchFilter.isRelevant(p, root: $0) } }
            if !relevant.isEmpty && !h.filter(relevant).isEmpty { h.onChange() }
        }
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        guard let s = FSEventStreamCreate(nil, cb, &ctx, roots as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, flags) else {
            Unmanaged<Handler>.fromOpaque(ctx.info!).release()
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
        FSEventStreamRelease(s)   // releases the handler through the context's release callback
        stream = nil
    }

    deinit { stop() }
}
