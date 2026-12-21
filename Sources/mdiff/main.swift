import AppKit
import Foundation
import MDiffCore

let version = "mdiff 0.1.0"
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
            return finish(try await waiter.wait(id), id: id, output: nil)
        case let .review(request, output, noWait):
            // validate before opening any window: bad ref / not a repo fail fast
            _ = try DiffLoader().files(for: request)
            let session = try store.create(request)
            guard let url = URL(string: "mdiff://open?session=\(session.id)"), NSWorkspace.shared.open(url) else {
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
