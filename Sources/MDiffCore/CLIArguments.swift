import Foundation

public enum CLICommand: Equatable, Sendable {
    case review(ReviewRequest, output: String?, noWait: Bool)
    case result(String)
    case wait(String)
    case list
    case version
    case help
}

public struct ParsedCLI: Equatable, Sendable {
    public var command: CLICommand
    public var warnings: [String]
}

public enum CLIArguments {
    public static let usage = """
    Usage:
      mdiff [OPTIONS] [base] [against]   open a review window (blocks until Done/Cancel)
      mdiff result <id>                  print annotations of a session (exit 0 done, 2 open, 3 cancelled)
      mdiff wait <id>                    wait for a session to finish, then print annotations
      mdiff list                         list sessions

    Options:
          --staged          show staged changes
      -A, --all-files       browse all git-tracked files, not just diffs
      -X, --exclude=PREFIX  exclude files matching prefix (repeatable)
      -F, --only=PATH       show only these files (repeatable); files outside git are shown as context
      -o, --output=FILE     write annotations to FILE instead of stdout [$MDIFF_OUTPUT]
          --no-wait         return immediately, print session id and result file
          --title=TEXT      window title
      -V, --version         show version
      -h, --help            show this help

    Exit codes: 0 done, 1 error, 2 still open (result), 3 cancelled, 4 app quit / not found.
    """

    /// revdiff TUI flags accepted for script compatibility and ignored
    static let ignoredWithValue: Set<String> = ["--tree-width", "--tab-width", "--chroma-style", "--config"]
    static let ignoredBool: Set<String> = ["--no-colors", "--no-status-bar", "--no-confirm-discard", "--wrap", "--collapsed", "--dump-config"]

    public static func parse(_ argv: [String], cwd: String,
                             env: [String: String] = ProcessInfo.processInfo.environment) throws -> ParsedCLI {
        if let first = argv.first, ["result", "wait", "list"].contains(first) {
            switch first {
            case "list": return ParsedCLI(command: .list, warnings: [])
            default:
                guard argv.count == 2 else { throw MDiffError.usage("usage: mdiff \(first) <session-id>") }
                return ParsedCLI(command: first == "result" ? .result(argv[1]) : .wait(argv[1]), warnings: [])
            }
        }

        var req = ReviewRequest(cwd: cwd)
        var output = env["MDIFF_OUTPUT"].flatMap { $0.isEmpty ? nil : $0 }
        var noWait = false
        var positionals: [String] = []
        var warnings: [String] = []
        var i = 0

        func value(_ name: String, inline: String?) throws -> String {
            if let inline { return inline }
            i += 1
            guard i < argv.count else { throw MDiffError.usage("missing value for \(name)") }
            return argv[i]
        }

        while i < argv.count {
            let arg = argv[i]
            var name = arg
            var inline: String?
            if arg.hasPrefix("--"), let eq = arg.firstIndex(of: "=") {
                name = String(arg[..<eq])
                inline = String(arg[arg.index(after: eq)...])
            } else if arg.count > 2, arg.hasPrefix("-"), !arg.hasPrefix("--"), "XFo".contains(arg[arg.index(after: arg.startIndex)]) {
                name = String(arg.prefix(2))
                inline = String(arg.dropFirst(2))
            }

            switch name {
            case "-h", "--help": return ParsedCLI(command: .help, warnings: warnings)
            case "-V", "--version": return ParsedCLI(command: .version, warnings: warnings)
            case "--staged": req.staged = true
            case "-A", "--all-files": req.allFiles = true
            case "-X", "--exclude": req.exclude.append(try value(name, inline: inline))
            case "-F", "--only": req.only.append(try value(name, inline: inline))
            case "-o", "--output": output = try value(name, inline: inline)
            case "--no-wait": noWait = true
            case "--title": req.title = try value(name, inline: inline)
            case "--":
                positionals += argv[(i + 1)...]
                i = argv.count
                continue
            default:
                if ignoredBool.contains(name) {
                    warnings.append("mdiff: ignoring unsupported flag \(name)")
                } else if ignoredWithValue.contains(name) || name.hasPrefix("--color-") {
                    _ = try value(name, inline: inline)
                    warnings.append("mdiff: ignoring unsupported flag \(name)")
                } else if arg.hasPrefix("-") && arg != "-" {
                    throw MDiffError.usage("unknown flag \(name)")
                } else {
                    positionals.append(arg)
                }
            }
            i += 1
        }

        guard positionals.count <= 2 else { throw MDiffError.usage("too many arguments: expected [base] [against]") }
        req.base = positionals.first
        req.against = positionals.count > 1 ? positionals[1] : nil
        return ParsedCLI(command: .review(req, output: output, noWait: noWait), warnings: warnings)
    }
}
