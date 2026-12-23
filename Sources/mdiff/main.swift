import AppKit
import Foundation
import MDiffCore

let version = "mdiff 0.3.2"
let bundleID = "com.mdiff.app"

func eprint(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

func appAlive() -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }

/// Prints/writes the outcome of a blocking wait and returns the exit code.
func finish(_ outcome: WaitOutcome, id: String, output: String?) -> Int32 {
    switch outcome {
    case .done(let text):
        if let output {
            do { try Data(text.utf8).write(to: URL(fileURLWithPath: output), options: .atomic) } catch {
                eprint("mdiff: cannot write \(output): \(error.localizedDescription)")
                return 1
            }
        } else {
            FileHandle.standardOutput.write(Data(text.utf8))
        }
        return 0
    case .cancelled:
        eprint("review cancelled")
        return 3
    case .appGone:
        eprint("mdiff: mDiff quit before review finished; session \(id) preserved")
        return 4
    }
}

/// Opens the session window. MDIFF_BACKGROUND=1 opens it without activating mDiff (used for screenshots/tests).
func openWindow(_ id: String) async -> Bool {
    let background = ProcessInfo.processInfo.environment["MDIFF_BACKGROUND"] == "1"
    guard let url = URL(string: "mdiff://open?session=\(id)" + (background ? "&background=1" : "")) else { return false }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = !background
    // the app quits after its last review: a request that hits it on the way out fails or gets lost, so ask again
    for attempt in 0..<5 {
        if attempt > 0 { try? await Task.sleep(for: .milliseconds(300)) }
        let wasRunning = appAlive()
        guard let app = try? await NSWorkspace.shared.open(url, configuration: config) else { continue }
        if !wasRunning { return true }
        try? await Task.sleep(for: .milliseconds(300))
        if kill(app.processIdentifier, 0) == 0 { return true }
    }
    return false
}

func run() async -> Int32 {
    let store = SessionStore()
    let waiter = SessionWaiter(store: store, isAppAlive: appAlive)
    let parsed: ParsedCLI
    do {
        parsed = try CLIArguments.parse(Array(CommandLine.arguments.dropFirst()), cwd: FileManager.default.currentDirectoryPath)
    } catch {
        eprint("mdiff: \(error)\nrun 'mdiff --help' for usage")
        return 1
    }
    parsed.warnings.forEach(eprint)

    do {
        switch parsed.command {
        case .help:
            print(CLIArguments.usage)
            return 0
        case .version:
            print(version)
            return 0
        case .list:
            let f = ISO8601DateFormatter()
            for s in try store.list() {
                print("\(s.id)  \(s.status.rawValue)  \(s.request.cwd)  \(f.string(from: s.createdAt))")
            }
            return 0
        case .result(let id):
            let info = try store.info(id)
            switch info.status {
            case .cancelled: return 3
            case .done, .open:
                FileHandle.standardOutput.write(Data(AnnotationFormatter.format(try store.annotations(id)).utf8))
                return info.status == .done ? 0 : 2
            }
        case .wait(let id):
            // the app crashed (or was force-quit) while the review was open: bring the window back
            if try store.info(id).status == .open && !appAlive() { _ = await openWindow(id) }
            return finish(try await waiter.wait(id), id: id, output: nil)
        case let .review(request, output, noWait):
            // validate before opening any window: bad ref / not a repo fail fast
            if try DiffLoader().files(for: request).isEmpty {
                eprint("mdiff: no changes to review (untracked files need 'git add -N <file>' or -F <file>)")
                return 0
            }
            let session = try store.create(request)
            guard await openWindow(session.id) else {
                try? store.setStatus(session.id, .cancelled)
                eprint("mdiff: mDiff.app not found; run 'make install' in the mDiff repo")
                return 4
            }
            if noWait {
                print("session: \(session.id)")
                print("file: \(store.markdownURL(session.id).path)")
                return 0
            }
            return finish(try await waiter.wait(session.id), id: session.id, output: output)
        }
    } catch {
        eprint("mdiff: \(error)")
        return 1
    }
}

exit(await run())
