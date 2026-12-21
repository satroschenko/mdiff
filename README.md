# mDiff

Native macOS app for reviewing git diffs with line comments, driven from the command line —
by you or by an AI agent. Inspired by [revdiff](https://github.com/umputun/revdiff), but with a GUI:
split/unified diff, syntax highlighting, word-level changes, and mouse-driven comments.

```
mdiff main            # opens a window; prints your comments when you click Done
```

## Install

Requirements: macOS 14+, Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```
make install          # builds mDiff.app → ~/Applications, links `mdiff` → ~/.local/bin
```

Make sure `~/.local/bin` is in your `PATH`.

## Usage

```
mdiff [OPTIONS] [base] [against]   open a review window (blocks until Done/Cancel)
mdiff result <id>                  print annotations of a session (exit 0 done, 2 open, 3 cancelled)
mdiff wait <id>                    wait for a session to finish, then print annotations
mdiff list                         list sessions
```

| Option | |
|---|---|
| `--staged` | staged changes |
| `-A, --all-files` | all tracked files, not just changed ones |
| `-X, --exclude=PREFIX` | exclude paths with prefix (repeatable) |
| `-F, --only=PATH` | only these files (repeatable); files outside git are shown whole |
| `-o, --output=FILE` | write comments to FILE instead of stdout (`$MDIFF_OUTPUT`) |
| `--no-wait` | return immediately; prints session id and result file |
| `--title=TEXT` | window title |

revdiff's TUI flags (`--wrap`, `--chroma-style`, `--color-*`, …) are accepted and ignored, so scripts keep working.

**Exit codes:** 0 done · 1 error · 2 still open (`result`) · 3 cancelled · 4 app quit / not installed.

## In the window

- Hover a line number → click **+** to comment. Drag over line numbers (or Shift-click) for a range.
- **Comment on file** in the file header (⇧⌘K) for file-level notes.
- **Done** ⌘↵ sends comments; **Cancel** / closing the window reports "cancelled" (exit 3).
- ⌘F find · ⌘G next match · ⌘] / ⌘[ next/previous change · ⌥⌘] / ⌥⌘[ next/previous comment ·
  ⌥⌘↓ / ⌥⌘↑ next/previous file · ⌘1 / ⌘2 split / unified · ⌘⇧C comments panel.
- If files change on disk during the review, a banner offers **Reload**; comments follow their lines,
  and those whose line disappeared are marked `[stale]`.

## Output format

Same as revdiff, plus ranges and `[stale]`:

```
## handler.go (file-level)
consider splitting this file

## handler.go:43 (+)
use errors.Is()

## handler.go:43-47 (+)
this block can go

## store.go:18 (-)
don't remove this validation
```

## Use with Claude Code

Link the skill so the agent knows how to run mdiff and read the result:

```
ln -s "$(pwd)/skills/mdiff" ~/.claude/skills/mdiff
```

## Development

```
make test             # core unit tests (swift test)
make app              # build the app into ./build
```

Sessions live in `~/.mdiff/sessions/` (override with `MDIFF_HOME`).
