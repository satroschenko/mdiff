<img src="docs/images/icon.png" width="128" alt="mDiff icon">

# mDiff

**Review code changes in a real Mac window, leave comments with the mouse, and send them back to your AI agent.**

![mDiff reviewing a Go change in dark mode](docs/images/review-dark.png)

You (or an AI coding agent) run `mdiff` in a terminal. A native macOS window opens with the diff.
You read it, click line numbers to leave comments, and press **Done**. The comments come back as
plain text that the agent can read and act on.

mDiff is inspired by [revdiff](https://github.com/umputun/revdiff) by Umputun, a great terminal tool
for the same job. mDiff keeps its command line and output format, and swaps the terminal UI
for a GUI for people who prefer a mouse and a window.

## Features

- Side-by-side and unified views, with changed words highlighted inside lines
- Syntax highlighting for 50+ languages
- 270 color themes (the [highlight.js](https://highlightjs.org) themes), with separate picks for light and dark mode
- Comments on a line, a range of lines, or a whole file
- File list as a folder tree or a flat list
- Blocking or background mode, so an agent can wait for your review or keep working
- If files change during the review, one click reloads them and your comments move with their lines
- Same output format as revdiff, so existing scripts and prompts keep working

![The same review in light mode, unified view](docs/images/review-light.png)

## Install

1. Download `mDiff-<version>.dmg` from the [latest release](https://github.com/satroschenko/mdiff/releases/latest).
2. Open it and drag **mDiff** to **Applications**.
3. Add the `mdiff` command to your terminal:

```sh
sudo ln -sf /Applications/mDiff.app/Contents/Helpers/mdiff /usr/local/bin/mdiff
```

mDiff needs macOS 14 or newer and runs on Apple silicon and Intel Macs. Releases are signed and notarized by Apple,
so macOS opens them without warnings.

## Quick start

```sh
cd your-project
mdiff              # review uncommitted changes
```

1. Hover a line number and click **+**, write a comment, press **⌘↵**.
2. Drag over several line numbers to comment on a range.
3. Press **Done**. Your comments are printed in the terminal.

```
## internal/ratelimit/limiter.go:15 (+)
Nice: an injectable clock makes the refill logic testable without sleeping.

## internal/ratelimit/limiter.go:49-53 (+)
Polling every 10 ms wastes CPU. Compute how long until the next token and sleep exactly that long.

## web/src/useCart.ts (file-level)
Should adding the same item twice bump the quantity instead of adding a second row?
```

## What to review

| You want to review | Command |
|---|---|
| uncommitted changes (staged and not) | `mdiff` |
| only staged changes | `mdiff --staged` |
| your branch against `main` | `mdiff main` |
| two commits or branches | `mdiff main feature` |
| some files only | `mdiff -F src/a.go -F src/b.go` |
| all tracked files, not just changes | `mdiff --all-files -X vendor/` |
| any file, even outside git (a plan, a doc) | `mdiff --only ~/plan.md --title "Plan review"` |

New files that git doesn't track yet don't show up. Add them with `git add -N <file>` first,
or pass them with `-F <file>`. If there is nothing to review, mdiff says so and opens no window.

## Use with an AI agent

mDiff ships with a skill for [Claude Code](https://claude.com/claude-code) that tells the agent how to run it
and how to read the result. Link it once:

```sh
ln -s "$(pwd)/skills/mdiff" ~/.claude/skills/mdiff
```

Then ask the agent to "review the changes with mdiff". Other agents can use mDiff the same way:
read [`skills/mdiff/SKILL.md`](skills/mdiff/SKILL.md), it is plain instructions.

There are two ways to run it:

- **Wait for the review.** `mdiff` blocks until you press Done or Cancel, then prints the comments.
- **Keep working.** `mdiff --no-wait` returns at once with a session id. Later,
  `mdiff wait <id>` waits for the result and `mdiff result <id>` checks it without waiting.

Exit codes tell the caller what happened:

| Code | Meaning |
|---|---|
| 0 | Done. The comments are on stdout; no comments means "looks good" |
| 1 | Error, for example a bad ref or not a git repository |
| 2 | The review is still open (`mdiff result` only) |
| 3 | You pressed Cancel or closed the window. This is **not** an approval |
| 4 | mDiff quit before the review finished, or isn't installed |

## Output format

Each comment is a `##` header followed by the text:

| Header | Means |
|---|---|
| `## file:12 (+)` | added line 12, numbered in the new file |
| `## file:12 (-)` | removed line 12, numbered in the old file |
| `## file:12 ( )` | unchanged line 12 |
| `## file:12-18 (+)` | a range of lines |
| `## file (file-level)` | the whole file |
| `... [stale]` | the file changed during the review and this line couldn't be found again |

This is the revdiff format, plus ranges and `[stale]`.

## In the window

| Action | How |
|---|---|
| Comment on a line | hover the line number, click **+** (or double-click the line) |
| Comment on a range | drag over line numbers, or Shift-click to extend |
| Comment on the whole file | **Comment on file** in the file header, or ⇧⌘K |
| Send comments | **Done** or ⌘↵ |
| Find in file | ⌘F, then ⌘G / ⇧⌘G |
| Next / previous change | ⌘] / ⌘[ |
| Next / previous comment | ⌥⌘] / ⌥⌘[ |
| Next / previous file | ⌥⌘↓ / ⌥⌘↑ |
| Side by side / unified | ⌘1 / ⌘2 |
| Bigger / smaller text | ⌘+ / ⌘− (⌘0 resets) |
| Show or hide the comments panel | ⇧⌘C |

**Settings** (⌘,) let you pick the font, text size, light and dark themes, and the default layout.

## All options

```
mdiff [OPTIONS] [base] [against]   open a review window (waits for Done/Cancel)
mdiff result <id>                  print the comments of a session
mdiff wait <id>                    wait for a session to finish, then print its comments
mdiff list                         list sessions

    --staged          show staged changes
-A, --all-files       show all git-tracked files, not just changes
-X, --exclude=PREFIX  hide files whose path starts with PREFIX (repeatable)
-F, --only=PATH       show only these files (repeatable); files outside git are shown whole
-o, --output=FILE     write comments to FILE instead of stdout (or set MDIFF_OUTPUT)
    --no-wait         return at once, print the session id and result file
    --title=TEXT      window title
```

revdiff's terminal-only flags (`--wrap`, `--chroma-style`, `--color-*` and others) are accepted and ignored.

## How it works

`mdiff` is a small command-line tool. It checks the request, writes a session file to
`~/.mdiff/sessions/`, and opens the app with an `mdiff://` link. The app saves your comments to the
session as you go, so nothing is lost if it crashes: `mdiff wait <id>` reopens the window.
When you press Done, the app marks the session finished and the command prints the comments.

Set `MDIFF_HOME` to keep sessions somewhere else.

## Development

You need Xcode 16 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
make test     # unit tests for the core library
make app      # build the app into ./build
make install  # build, put mDiff.app in ~/Applications and mdiff in ~/.local/bin
```

To release, bump the version in `project.yml` and `Sources/mdiff/main.swift`, add a `CHANGELOG.md` entry,
and push a tag like `v0.3.0`. GitHub Actions builds a universal app, signs and notarizes it with
`scripts/release.sh`, and attaches the DMG and ZIP to a new release.

The code is split into `Sources/MDiffCore` (diff parsing, comments, layout logic; fully tested),
`Sources/mdiff` (the command), and `App` (the SwiftUI + AppKit app).

## Credits

- [revdiff](https://github.com/umputun/revdiff), the idea, the command line, and the output format
- [highlight.js](https://highlightjs.org) for syntax highlighting and themes, via [Highlightr](https://github.com/raspu/Highlightr)

## License

[MIT](LICENSE)
