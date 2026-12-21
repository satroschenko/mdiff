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
        // virtual time: app gone 0–300 ms, alive 300–500 ms, gone 500–800 ms, done at 800 ms; grace 500 ms.
        // Only a waiter that resets its timer when the app reappears survives.
        let s = try tempStore()
        let id = try s.create(req).id
        let t = VirtualTime()
        let w = SessionWaiter(store: s, pollInterval: .milliseconds(10), graceAfterAppGone: .milliseconds(500),
                              isAppAlive: { let ms = t.ms; return ms >= 300 && ms < 500 },
                              now: { .milliseconds(t.ms) },
                              sleep: { d in
                                  t.advance(d)
                                  if t.ms >= 800 { try s.setStatus(id, .done) }
                              })
        #expect(try await w.wait(id) == .done(""))
    }

    @Test func virtualAppGoneAfterGrace() async throws {
        let s = try tempStore()
        let id = try s.create(req).id
        let t = VirtualTime()
        let w = SessionWaiter(store: s, pollInterval: .milliseconds(10), graceAfterAppGone: .milliseconds(500),
                              isAppAlive: { false }, now: { .milliseconds(t.ms) }, sleep: { t.advance($0) })
        #expect(try await w.wait(id) == .appGone)
        #expect(t.ms >= 500 && t.ms <= 520)
    }

    @Test func unknownSessionThrows() async throws {
        let s = try tempStore()
        await #expect(throws: MDiffError.sessionNotFound("nope")) { try await waiter(s).wait("nope") }
    }
}

final class VirtualTime: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    var ms: Int { lock.withLock { value } }
    func advance(_ d: Duration) {
        let (sec, atto) = d.components
        lock.withLock { value += Int(sec) * 1000 + Int(atto / 1_000_000_000_000_000) }
    }
}
