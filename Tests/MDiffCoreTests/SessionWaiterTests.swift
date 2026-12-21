import Foundation
import Testing
@testable import MDiffCore

final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var v: Bool
    init(_ v: Bool) { self.v = v }
    var value: Bool {
        get { lock.withLock { v } }
        set { lock.withLock { v = newValue } }
    }
}

@Suite struct SessionWaiterTests {
    let req = ReviewRequest(cwd: "/tmp")

    func waiter(_ s: SessionStore, alive: Flag = Flag(true), grace: Duration = .milliseconds(100)) -> SessionWaiter {
        SessionWaiter(store: s, pollInterval: .milliseconds(10), graceAfterAppGone: grace, isAppAlive: { alive.value })
    }

    @Test func returnsDoneWithAnnotations() async throws {
        let s = try tempStore()
        let id = try s.create(req).id
        let a = [Annotation(path: "a.go", target: .file, text: "fix")]
        Task {
            try await Task.sleep(for: .milliseconds(50))
            try s.saveAnnotations(id, a)
            try s.setStatus(id, .done)
        }
        #expect(try await waiter(s).wait(id) == .done(AnnotationFormatter.format(a)))
    }

    @Test func returnsCancelled() async throws {
        let s = try tempStore()
        let id = try s.create(req).id
        Task {
            try await Task.sleep(for: .milliseconds(30))
            try s.setStatus(id, .cancelled)
        }
        #expect(try await waiter(s).wait(id) == .cancelled)
    }

    @Test func appGoneAfterGrace() async throws {
        let s = try tempStore()
        let id = try s.create(req).id
        #expect(try await waiter(s, alive: Flag(false)).wait(id) == .appGone)
    }

    @Test func appBlipDoesNotAbort() async throws {
        // two "gone" windows of 300 ms each, separated by 200 ms alive; grace 500 ms.
        // Only a waiter that resets its timer when the app reappears survives.
        let s = try tempStore()
        let id = try s.create(req).id
        let alive = Flag(false)
        Task {
            try await Task.sleep(for: .milliseconds(300))
            alive.value = true
            try await Task.sleep(for: .milliseconds(200))
            alive.value = false
            try await Task.sleep(for: .milliseconds(300))
            try s.setStatus(id, .done)
        }
        #expect(try await waiter(s, alive: alive, grace: .milliseconds(500)).wait(id) == .done(""))
    }

    @Test func unknownSessionThrows() async throws {
        let s = try tempStore()
        await #expect(throws: MDiffError.sessionNotFound("nope")) { try await waiter(s).wait("nope") }
    }
}
