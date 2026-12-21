import Foundation

public enum UnifiedDiffParser {
    nonisolated(unsafe) private static let hunkRegex = /^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@/

    public static func parse(_ raw: String) -> (lines: [DiffLine], isBinary: Bool) {
        var lines: [DiffLine] = []
        var isBinary = false
        var inHunk = false
        var oldNo = 0, newNo = 0

        // split on \n only; keep empty lines; drop trailing empty element
        // NSString-based split: "\r\n" is one Character in Swift, so split by UTF-16 instead
        var rawLines = raw.components(separatedBy: "\n")
        if rawLines.last == "" { rawLines.removeLast() }

        for sub in rawLines {
            var line = Substring(sub)
            if line.utf8.last == 13 { line = Substring(line.utf8.dropLast()) }
            if let m = line.prefixMatch(of: hunkRegex) {
                oldNo = Int(m.1) ?? 0
                newNo = Int(m.2) ?? 0
                inHunk = true
                continue
            }
            if inHunk && line.hasPrefix("diff --git ") { break }   // a second file: never merge it into this one
            if !inHunk {
                if line.hasPrefix("Binary files ") && line.hasSuffix(" differ") { isBinary = true }
                continue
            }
            guard let first = line.first else {
                // a fully empty line inside a hunk: treat as empty context line
                lines.append(DiffLine(kind: .context, oldNumber: oldNo, newNumber: newNo, text: ""))
                oldNo += 1; newNo += 1
                continue
            }
            let text = String(line.dropFirst())
            switch first {
            case " ":
                lines.append(DiffLine(kind: .context, oldNumber: oldNo, newNumber: newNo, text: text))
                oldNo += 1; newNo += 1
            case "-":
                lines.append(DiffLine(kind: .removed, oldNumber: oldNo, newNumber: nil, text: text))
                oldNo += 1
            case "+":
                lines.append(DiffLine(kind: .added, oldNumber: nil, newNumber: newNo, text: text))
                newNo += 1
            case "\\":
                continue
            default:
                // next file header (diff --git ...) ends the hunk
                inHunk = false
            }
        }
        return (lines, isBinary)
    }
}
