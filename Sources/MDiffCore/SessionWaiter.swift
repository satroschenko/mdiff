import Foundation

public enum WaitOutcome: Equatable, Sendable {
    case done(String)   // formatted annotations ("" when none)
    case cancelled
    case appGone
}

public struct SessionWaiter: Sendable {
    let store: SessionStore
    let pollInterval: Duration
    let graceAfterAppGone: Duration
    let isAppAlive: @Sendable () -> Bool
    let now: @Sendable () -> Duration
    let sleep: @Sendable (Duration) async throws -> Void

    public init(store: SessionStore, pollInterval: Duration = .milliseconds(200), graceAfterAppGone: Duration = .seconds(5),
                isAppAlive: @Sendable @escaping () -> Bool) {
        let clock = ContinuousClock()
        let start = clock.now
        self.init(store: store, pollInterval: pollInterval, graceAfterAppGone: graceAfterAppGone, isAppAlive: isAppAlive,
                  now: { clock.now - start }, sleep: { try await Task.sleep(for: $0) })
    }

    /// Injectable time source, for deterministic tests.
    init(store: SessionStore, pollInterval: Duration, graceAfterAppGone: Duration, isAppAlive: @Sendable @escaping () -> Bool,
         now: @Sendable @escaping () -> Duration, sleep: @Sendable @escaping (Duration) async throws -> Void) {
        self.store = store
        self.pollInterval = pollInterval
        self.graceAfterAppGone = graceAfterAppGone
        self.isAppAlive = isAppAlive
        self.now = now
        self.sleep = sleep
    }

    public func wait(_ id: String) async throws -> WaitOutcome {
        var goneSince: Duration?
        while true {
            switch try store.info(id).status {
            case .done: return .done(AnnotationFormatter.format(try store.annotations(id)))
            case .cancelled: return .cancelled
            case .open: break
            }
            if isAppAlive() {
                goneSince = nil
            } else {
                let since = goneSince ?? now()
                goneSince = since
                if now() - since >= graceAfterAppGone { return .appGone }
            }
            try await sleep(pollInterval)
        }
    }
}
