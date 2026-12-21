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

    public init(store: SessionStore, pollInterval: Duration = .milliseconds(200), graceAfterAppGone: Duration = .seconds(5),
                isAppAlive: @Sendable @escaping () -> Bool) {
        self.store = store
        self.pollInterval = pollInterval
        self.graceAfterAppGone = graceAfterAppGone
        self.isAppAlive = isAppAlive
    }

    public func wait(_ id: String) async throws -> WaitOutcome {
        let clock = ContinuousClock()
        var goneSince: ContinuousClock.Instant?
        while true {
            switch try store.info(id).status {
            case .done: return .done(AnnotationFormatter.format(try store.annotations(id)))
            case .cancelled: return .cancelled
            case .open: break
            }
            if isAppAlive() {
                goneSince = nil
            } else {
                let since = goneSince ?? clock.now
                goneSince = since
                if clock.now - since >= graceAfterAppGone { return .appGone }
            }
            try await Task.sleep(for: pollInterval)
        }
    }
}
