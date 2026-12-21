---
name: mdiff
description: Review git diffs in the native mDiff macOS app and collect the user's line comments. Use when the user says "mdiff", "review in GUI", "review diff with mdiff", "let me review the changes", "open the diff for review", or wants to annotate a plan/markdown file in a window.
---

# mdiff — GUI diff review with comments

`mdiff` opens a native macOS window with the diff. The user reads it, clicks line numbers to leave
comments, and presses **Done**. The comments come back to you as structured text.

## Running

| Goal | Command |
|---|---|
| uncommitted changes | `mdiff` |
| staged changes | `mdiff --staged` |
| branch vs main | `mdiff main` |
| two refs | `mdiff main feature` |
| only some files | `mdiff -F src/a.go -F src/b.go` |
| everything tracked | `mdiff --all-files -X vendor/` |
| a plan / any file (even outside git) | `mdiff --only /abs/path/plan.md --title "Plan review"` |

**New files you created are invisible to git until added.** Before reviewing them, run
`git add -N <file>` (intent-to-add, nothing is staged) or pass them with `-F <file>`.

If there is nothing to review, mdiff opens no window: it prints `mdiff: no changes to review` to stderr
and exits 0 with empty stdout. Check that you are reviewing the right scope before treating this as approval.

### Blocking (default) — you wait for the review

Run `mdiff ...` with the Bash tool and a long timeout (reviews take minutes; use the max timeout or
background mode). It returns when the user clicks Done or Cancel.

### Background — keep working while the user reviews

Run `mdiff ...` with Bash `run_in_background: true`. You are notified when it exits; then read its output.
Alternative: `mdiff --no-wait ...` prints `session: <id>` and `file: <path>` immediately; later use
`mdiff wait <id>` (blocks) or `mdiff result <id>` (instant: exit 0 done, 2 still open, 3 cancelled).
If mDiff crashed while the review was open, `mdiff wait <id>` reopens the window with the comments made so far.

## Exit codes — check them

| code | meaning | what to do |
|---|---|---|
| 0 | Done. stdout = comments; **empty stdout = approved, nothing to fix** | address comments |
| 3 | Cancelled by the user | **not an approval** — ask the user what they want |
| 4 | mDiff app quit / not installed | tell the user; session id is on stderr |
| 1 | usage or git error (stderr) | fix the command |

## Output format

```
## handler.go (file-level)
consider splitting this file into smaller modules

## handler.go:43 (+)
use errors.Is() instead of direct comparison

## handler.go:43-47 (+)
this whole block can go

## store.go:18 (-)
don't remove this validation

## main.go:12 ( )
comment on an unchanged line

## util.go:30 (+) [stale]
line was edited during review; number may be off — re-check the file
```

- `(+)` added line, number in the **new** file; `(-)` removed line, number in the **old** file;
  `( )` unchanged line, new-file number; `(file-level)` the whole file.
- `start-end` ranges are always in one side's numbering.
- `[stale]`: the file changed while the user reviewed and the commented line was not found again —
  locate it by reading the comment and the surrounding code.

## Review loop

1. Run mdiff, get comments.
2. Address **every** comment (or explain why not).
3. Run mdiff again on the same scope; repeat until the user clicks Done with no comments.
