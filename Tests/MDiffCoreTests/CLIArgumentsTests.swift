import Foundation
import Testing
@testable import MDiffCore

@Suite struct CLIArgumentsTests {
    let cwd = "/repo"
    func review(_ argv: [String]) throws -> (ReviewRequest, String?, Bool) {
        guard case let .review(r, out, noWait) = try CLIArguments.parse(argv, cwd: cwd, env: [:]).command else {
            Issue.record("not a review"); throw MDiffError.usage("x")
        }
        return (r, out, noWait)
    }

    @Test func noArgs() throws {
        let (r, out, nw) = try review([])
        #expect(r == ReviewRequest(cwd: cwd))
        #expect(out == nil)
        #expect(!nw)
    }

    @Test func twoRefs() throws {
        let (r, _, _) = try review(["main", "feature"])
        #expect(r.base == "main")
        #expect(r.against == "feature")
    }

    @Test func stagedAndExcludeRepeated() throws {
        let (r, _, _) = try review(["--staged", "-X", "a", "--exclude=b", "-Xc"])
        #expect(r.staged)
        #expect(r.exclude == ["a", "b", "c"])
    }

    @Test func onlyEqualsForm() throws {
        let (r, _, _) = try review(["--only=x.go", "-F", "y.go", "--all-files"])
        #expect(r.only == ["x.go", "y.go"])
        #expect(r.allFiles)
    }

    @Test func outputShort() throws {
        #expect(try review(["-o", "/tmp/x"]).1 == "/tmp/x")
        #expect(try review(["--output", "/tmp/y"]).1 == "/tmp/y")
    }

    @Test func outputFromEnv() throws {
        guard case let .review(_, out, _) = try CLIArguments.parse([], cwd: cwd, env: ["MDIFF_OUTPUT": "/tmp/e"]).command else {
            Issue.record("not review"); return
        }
        #expect(out == "/tmp/e")
    }

    @Test func noWait() throws { #expect(try review(["--no-wait"]).2) }

    @Test func title() throws { #expect(try review(["--title", "Plan review"]).0.title == "Plan review") }

    @Test func subcommands() throws {
        #expect(try CLIArguments.parse(["result", "abc"], cwd: cwd, env: [:]).command == .result("abc"))
        #expect(try CLIArguments.parse(["wait", "abc"], cwd: cwd, env: [:]).command == .wait("abc"))
        #expect(try CLIArguments.parse(["list"], cwd: cwd, env: [:]).command == .list)
        #expect(try CLIArguments.parse(["-V"], cwd: cwd, env: [:]).command == .version)
        #expect(try CLIArguments.parse(["--help"], cwd: cwd, env: [:]).command == .help)
    }

    @Test func resultWithoutIdThrows() {
        #expect(throws: MDiffError.self) { try CLIArguments.parse(["result"], cwd: cwd, env: [:]) }
    }

    @Test func ignoresRevdiffFlags() throws {
        let p = try CLIArguments.parse(["--wrap", "--chroma-style=x", "--tree-width", "3", "--color-accent=#fff", "main"], cwd: cwd, env: [:])
        #expect(p.warnings.contains("mdiff: ignoring unsupported flag --wrap"))
        #expect(p.warnings.contains("mdiff: ignoring unsupported flag --chroma-style"))
        #expect(p.warnings.contains("mdiff: ignoring unsupported flag --tree-width"))
        #expect(p.warnings.contains("mdiff: ignoring unsupported flag --color-accent"))
        guard case let .review(r, _, _) = p.command else { Issue.record("not review"); return }
        #expect(r.base == "main")
    }

    @Test func unknownFlagThrows() {
        #expect(throws: MDiffError.usage("unknown flag --bogus")) { try CLIArguments.parse(["--bogus"], cwd: cwd, env: [:]) }
    }

    @Test func tooManyPositionals() {
        #expect(throws: MDiffError.self) { try CLIArguments.parse(["a", "b", "c"], cwd: cwd, env: [:]) }
    }

    @Test func missingValueThrows() {
        #expect(throws: MDiffError.self) { try CLIArguments.parse(["-o"], cwd: cwd, env: [:]) }
    }
}
