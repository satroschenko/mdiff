# Changelog

## 0.3.2

- Long lines scroll sideways in side-by-side view too, both sides together
- Line numbers, comments and the file header stay in place while the code scrolls sideways
- Search scrolls sideways to a match that is off screen
- mDiff quits when the last review window is closed

## 0.3.1

- Comments stand out more: amber labels and markers, amber count badges in the file list
- In side-by-side view the comment marker sits at the left edge of the row, whichever side the comment is on
- Comments panel: clearer text and dividers between comments
- Folder icons in the file tree, an accent-coloured "Comment on file" button
- "Files changed on disk" banner with a warning icon and a proper Reload button
- Folded unchanged lines are shown in the code font, quieter

## 0.3.0

- App icon
- Signed and notarized universal builds (Apple silicon and Intel) on the Releases page
- The text size setting also applies to the file list, the comments panel and comment cards
- One button for the comments panel instead of two

## 0.2.0

- Color themes: pick any of the 270 highlight.js themes, separately for light and dark mode
- Font and text size settings; bigger default text; ⌘+ / ⌘− / ⌘0
- File list as a folder tree or a flat list grouped by folder
- Toolbar buttons no longer cover the comments panel
- `mdiff wait` reopens the window if the app crashed during a review
- No window when there is nothing to review
- Search opens folded blocks to show the match
- Changes to gitignored files (build output, `node_modules`) no longer ask to reload

## 0.1.0

- First version: side-by-side and unified diff, syntax highlighting, line, range and file comments,
  blocking and background modes, reload with comment relocation, revdiff-compatible output
