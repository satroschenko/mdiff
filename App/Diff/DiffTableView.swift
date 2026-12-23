import AppKit
import MDiffCore
import SwiftUI

/// Native diff view: an NSTableView where each row is a diff line (drawn manually for speed),
/// a collapsed-context marker, or a SwiftUI comment card / editor.
struct DiffTableView: NSViewRepresentable {
    let diff: FileDiff
    let model: ReviewModel
    let mode: DiffMode
    let fontSize: CGFloat
    let fontFamily: String
    let lightTheme: String
    let darkTheme: String
    let collapseThreshold: Int
    let searchQuery: String
    let searchIndex: Int

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSScrollView {
        let table = DiffNSTableView()
        table.coordinator = context.coordinator
        table.headerView = nil
        table.selectionHighlightStyle = .none
        table.intercellSpacing = .zero
        table.gridStyleMask = []
        table.usesAutomaticRowHeights = false
        table.focusRingType = .none
        table.style = .plain
        let col = NSTableColumn(identifier: .init("main"))
        col.resizingMask = []
        table.addTableColumn(col)
        table.dataSource = context.coordinator
        table.delegate = context.coordinator

        let scroll = DiffScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        context.coordinator.table = table
        context.coordinator.scroll = scroll
        scroll.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.clipResized),
                                               name: NSView.frameDidChangeNotification, object: scroll.contentView)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.clipScrolled),
                                               name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let c = context.coordinator
        c.themeNames = (lightTheme, darkTheme)
        c.fontFamily = fontFamily
        c.update(diff: diff, mode: mode, fontSize: fontSize, annotations: model.annotations(for: diff.change.path),
                 draft: model.draft?.path == diff.change.path ? model.draft : nil,
                 expanded: model.expandedSet(for: diff.change.path), collapseThreshold: collapseThreshold,
                 searchQuery: searchQuery, searchIndex: searchIndex)
        if let jump = model.jumpRequest, jump.path == diff.change.path {
            DispatchQueue.main.async {
                c.scrollTo(annotation: jump.id)
                model.jumpRequest = nil
            }
        }
        if let nav = model.navRequest {
            DispatchQueue.main.async {
                c.jumpChange(forward: nav == .nextChange)
                model.navRequest = nil
            }
        }
        let count = c.searchMatches.count
        if model.searchMatchCount != count {
            DispatchQueue.main.async { if model.searchMatchCount != count { model.searchMatchCount = count } }
        }
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        let model: ReviewModel
        weak var table: DiffNSTableView?
        weak var scroll: NSScrollView?

        private(set) var diff: FileDiff?
        private(set) var mode: DiffMode = .split
        private(set) var rows: [DisplayRow] = []
        private(set) var style = DiffStyle(font: .monospacedSystemFont(ofSize: 12, weight: .regular), maxLineNumber: 999,
                                           theme: HighlightrHighlighter.shared.theme(named: HighlightrHighlighter.defaultLightTheme))
        var themeNames = (HighlightrHighlighter.defaultLightTheme, HighlightrHighlighter.defaultDarkTheme)
        var fontFamily = ""
        private var highlightTask: Task<Void, Never>?
        private var annotations: [Annotation] = []
        private var draft: DraftTarget?
        private var expanded: Set<Int> = []
        private var collapseThreshold = 8
        private var displayText: [String] = []          // tab-expanded line texts
        private var partners: [Int: Int] = [:]
        private var intra: [Int: [NSRange]] = [:]
        private var highlighted: [Int: NSAttributedString] = [:]   // line index → highlighted text
        private var highlightKey = ""
        private var diffGeneration = 0
        private var commentedLines: Set<Int> = []
        private var heightCache: [String: CGFloat] = [:]
        private var maxTextWidth: CGFloat = 0
        private(set) var searchMatches: [(line: Int, range: NSRange)] = []
        private var searchQuery = ""
        private var searchIndex = 0

        private var editorHost: NSHostingView<AnyView>?
        private var editorKey = ""

        // mouse selection state
        var hover: (row: Int, side: Side?)?
        var selection: (anchor: Int, current: Int, side: Side?)?

        init(model: ReviewModel) { self.model = model }

        func update(diff: FileDiff, mode: DiffMode, fontSize: CGFloat, annotations: [Annotation], draft: DraftTarget?,
                    expanded: Set<Int>, collapseThreshold: Int, searchQuery: String, searchIndex: Int) {
            let diffChanged = self.diff != diff
            let font = Prefs.codeFont(family: fontFamily, size: fontSize)
            let theme = currentThemeName
            let styleChanged = style.font != font || style.theme.name != theme
            if diffChanged {
                self.diff = diff
                displayText = diff.lines.map { DisplayText.make($0.text) }
                diffGeneration += 1
                partners = RowBuilder.partners(diff.lines)
                intra = [:]
                for (a, b) in partners where diff.lines[a].kind == .removed {
                    let r = IntraLineDiff.changes(old: displayText[a], new: displayText[b])
                    if !r.old.isEmpty { intra[a] = r.old }
                    if !r.new.isEmpty { intra[b] = r.new }
                }
                highlighted = [:]
                highlightKey = ""
            }
            if diffChanged || styleChanged {
                let maxNum = diff.lines.map { max($0.oldNumber ?? 0, $0.newNumber ?? 0) }.max() ?? 0
                style = DiffStyle(font: font, maxLineNumber: maxNum, theme: HighlightrHighlighter.shared.theme(named: theme))
                applyBackground()
                let longest = displayText.map(HorizontalLayout.cells).max() ?? 0
                maxTextWidth = CGFloat(longest) * style.charWidth + 24
                heightCache = [:]
                highlighted = [:]
                highlightKey = ""
            }
            let structureChanged = diffChanged || styleChanged || self.mode != mode || self.annotations != annotations
                || self.draft != draft || self.expanded != expanded || self.collapseThreshold != collapseThreshold
            self.mode = mode
            self.annotations = annotations
            self.draft = draft
            self.expanded = expanded
            self.collapseThreshold = collapseThreshold
            commentedLines = Set(annotations.compactMap { a -> [Int]? in
                guard case let .lines(side, s, e, _) = a.target else { return nil }
                return diff.lines.indices.filter { i in
                    let n = side == .new ? (diff.lines[i].kind == .removed ? nil : diff.lines[i].newNumber)
                                         : (diff.lines[i].kind == .added ? nil : diff.lines[i].oldNumber)
                    return n.map { $0 >= s && $0 <= e } ?? false
                }
            }.flatMap { $0 })

            let searchChanged = self.searchQuery != searchQuery || self.searchIndex != searchIndex
            if searchChanged || diffChanged { updateSearch(query: searchQuery, index: searchIndex) }

            if structureChanged {
                rows = RowBuilder.build(diff: diff, mode: mode, annotations: annotations, draft: draft,
                                        expanded: expanded, collapseThreshold: collapseThreshold)
                resizeColumn()
                table?.reloadData()
                if draft != nil, let row = rows.firstIndex(of: .editor) { focusEditor(row: row) }
            } else if searchChanged {
                table?.reloadData()
            }
            if searchChanged, let m = currentMatch {
                if let row = rowIndex(forLine: m.line) {
                    reveal(m, row: row)
                } else if let lb = RowBuilder.collapsedRun(hiding: m.line, rows: rows, lines: diff.lines, mode: mode) {
                    // the match is inside a folded block: unfold it, then scroll on the next update
                    let path = diff.change.path
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.model.expand(lb, in: path)
                        DispatchQueue.main.async {
                            if let m = self.currentMatch, let row = self.rowIndex(forLine: m.line) { self.reveal(m, row: row) }
                        }
                    }
                }
            }
            startHighlightingIfNeeded()
        }

        /// SwiftUI @FocusState fires before the row is in a window, so focus the editor's text view from AppKit.
        private func focusEditor(row: Int, attempt: Int = 0) {
            DispatchQueue.main.async { [weak self] in
                guard let self, let table = self.table else { return }
                table.scrollRowToVisible(row)
                guard let host = table.view(atColumn: 0, row: row, makeIfNecessary: true),
                      let tv = Self.firstTextView(in: host), let window = table.window else {
                    if attempt < 5 { self.focusEditor(row: row, attempt: attempt + 1) }
                    return
                }
                if window.firstResponder !== tv { window.makeFirstResponder(tv) }
            }
        }

        private static func firstTextView(in view: NSView) -> NSTextView? {
            if let tv = view as? NSTextView, tv.isEditable { return tv }
            for sub in view.subviews { if let tv = firstTextView(in: sub) { return tv } }
            return nil
        }

        // MARK: theme & highlighting

        var currentThemeName: String {
            let dark = table?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return dark ? themeNames.1 : themeNames.0
        }

        func applyBackground() {
            table?.backgroundColor = style.background
            scroll?.backgroundColor = style.background
        }

        private func startHighlightingIfNeeded() {
            guard let diff else { return }
            let theme = style.theme
            let key = "\(diff.change.path)|\(theme.name)|\(style.font.fontName)|\(style.font.pointSize)|\(diffGeneration)"
            guard key != highlightKey else { return }
            highlightKey = key
            highlightTask?.cancel()
            let lines = diff.lines
            if lines.count > 20_000 || lines.contains(where: { $0.text.utf16.count > 5_000 }) { return }
            let texts = displayText, path = diff.change.path, font = style.font
            highlightTask = Task.detached(priority: .userInitiated) {
                var result: [Int: NSAttributedString] = [:]
                let hl = HighlightrHighlighter.shared
                // new side: context + added; old side: context + removed (only if anything was removed)
                let newIdx = lines.indices.filter { lines[$0].kind != .removed }
                let oldIdx = lines.indices.filter { lines[$0].kind != .added }
                // a highlighted line is used only if its text is exactly the line's text: never show wrong code
                if let out = hl.highlight(newIdx.map { texts[$0] }.joined(separator: "\n"), path: path, theme: theme, font: font) {
                    for (k, i) in newIdx.enumerated() where k < out.count && out[k].string == texts[i] { result[i] = out[k] }
                }
                if Task.isCancelled { return }
                if lines.contains(where: { $0.kind == .removed }),
                   let out = hl.highlight(oldIdx.map { texts[$0] }.joined(separator: "\n"), path: path, theme: theme, font: font) {
                    for (k, i) in oldIdx.enumerated() where k < out.count && lines[i].kind == .removed && out[k].string == texts[i] {
                        result[i] = out[k]
                    }
                }
                if Task.isCancelled { return }
                await MainActor.run { [weak self] in
                    guard let self, self.highlightKey == key else { return }
                    self.highlighted = result
                    self.table?.reloadData()
                }
            }
        }

        func appearanceChanged() {
            guard let diff else { return }
            let theme = currentThemeName
            guard theme != style.theme.name else { return }
            let maxNum = diff.lines.map { max($0.oldNumber ?? 0, $0.newNumber ?? 0) }.max() ?? 0
            style = DiffStyle(font: style.font, maxLineNumber: maxNum, theme: HighlightrHighlighter.shared.theme(named: theme))
            applyBackground()
            highlighted = [:]
            highlightKey = ""
            table?.reloadData()
            startHighlightingIfNeeded()
        }

        // MARK: search

        private func updateSearch(query: String, index: Int) {
            searchQuery = query
            searchIndex = index
            searchMatches = []
            guard !query.isEmpty else { return }
            for (i, t) in displayText.enumerated() {
                let ns = t as NSString
                var r = ns.range(of: query, options: .caseInsensitive)
                while r.location != NSNotFound {
                    searchMatches.append((i, r))
                    let next = NSMaxRange(r)
                    r = ns.range(of: query, options: .caseInsensitive, range: NSRange(location: next, length: ns.length - next))
                }
            }
        }

        var currentMatch: (line: Int, range: NSRange)? {
            guard !searchMatches.isEmpty else { return nil }
            let i = ((searchIndex % searchMatches.count) + searchMatches.count) % searchMatches.count
            return searchMatches[i]
        }

        // MARK: geometry

        private var layout: HorizontalLayout {
            HorizontalLayout(visibleWidth: visibleWidth, columns: mode == .split ? 2 : 1, leading: cardLeading, maxTextWidth: maxTextWidth)
        }

        var visibleWidth: CGFloat { scroll?.contentView.bounds.width ?? 800 }

        /// How far the code text is scrolled to the left. Everything else is pinned to the visible area.
        var scrollX: CGFloat { max(0, scroll?.contentView.bounds.minX ?? 0) }
        private var lastScrollX: CGFloat = 0

        func resizeColumn() {
            guard let table, let col = table.tableColumns.first else { return }
            let w = layout.documentWidth
            if abs(col.width - w) > 0.5 { col.width = w }
        }

        @objc func clipScrolled() {
            guard abs(lastScrollX - scrollX) > 0.01 else { return }
            lastScrollX = scrollX
            table?.enumerateAvailableRowViews { rowView, _ in
                (rowView.view(atColumn: 0) as? PinnedCellView)?.pin()
            }
        }

        /// Scrolls to a search match, sideways too when it is past the edge.
        private func reveal(_ m: (line: Int, range: NSRange), row: Int) {
            guard let table, let clip = scroll?.contentView else { return }
            table.scrollRowToVisible(row)
            let text = displayText[m.line] as NSString
            let start = CGFloat(HorizontalLayout.cells(text.substring(to: m.range.location))) * style.charWidth
            let end = start + CGFloat(HorizontalLayout.cells(text.substring(with: m.range))) * style.charWidth
            let x = layout.offset(revealing: start, end, current: scrollX, margin: style.charWidth * 8)
            guard x != scrollX else { return }
            clip.scroll(to: NSPoint(x: x, y: clip.bounds.minY))
            scroll?.reflectScrolledClipView(clip)
        }

        private var lastVisibleWidth: CGFloat = 0

        @objc func clipResized() {
            resizeColumn()
            guard abs(lastVisibleWidth - visibleWidth) > 0.5 else { return }
            lastVisibleWidth = visibleWidth
            heightCache = [:]
            // headers and cards are sized to the visible width: rebuild them
            table?.reloadData()
        }

        /// width of each half in split mode
        var halfWidth: CGFloat { visibleWidth / 2 }

        func rowIndex(forLine line: Int) -> Int? {
            rows.firstIndex { r in
                switch r {
                case .unified(let i): return i == line
                case let .split(l, rr): return l == line || rr == line
                default: return false
                }
            }
        }

        func jumpChange(forward: Bool) {
            guard let table, let diff, let clip = scroll?.contentView else { return }
            let top = table.row(at: NSPoint(x: 0, y: clip.bounds.minY + 1))
            let from = top < 0 ? (forward ? -1 : rows.count) : top + (forward ? 0 : 0)
            // when the current top row already starts a hunk, move past it
            guard let target = ReviewNavigation.nextChangeRow(rows: rows, lines: diff.lines, from: from, forward: forward) else {
                NSSound.beep()
                return
            }
            let y = max(0, table.rect(ofRow: target).minY - style.lineHeight * 3)
            clip.scroll(to: NSPoint(x: clip.bounds.minX, y: y))
            scroll?.reflectScrolledClipView(clip)
        }

        func scrollTo(annotation id: UUID) {
            guard let row = rows.firstIndex(of: .comment(id)), let table else { return }
            table.scrollRowToVisible(min(row + 3, rows.count - 1))
            table.scrollRowToVisible(max(row - 3, 0))
            table.scrollRowToVisible(row)
        }

        /// Side and line index under a point in a row (nil side in unified mode); x is relative to the visible area
        func hit(row: Int, x: CGFloat) -> (side: Side?, line: Int?, inGutter: Bool) {
            guard row >= 0, row < rows.count else { return (nil, nil, false) }
            switch rows[row] {
            case .unified(let i):
                return (nil, i, x < style.gutterWidth * 2 + style.signWidth)
            case let .split(l, r):
                let hw = halfWidth
                if x < hw { return (.old, l, x < style.gutterWidth + style.signWidth) }
                return (.new, r, x - hw < style.gutterWidth + style.signWidth)
            default:
                return (nil, nil, false)
            }
        }

        /// lines covered by the current mouse selection
        func selectedLines() -> [DiffLine] {
            guard let sel = selection, let diff else { return [] }
            let lo = min(sel.anchor, sel.current), hi = max(sel.anchor, sel.current)
            var idx: [Int] = []
            for r in lo...hi where r < rows.count {
                switch rows[r] {
                case .unified(let i): idx.append(i)
                case let .split(l, rr):
                    if sel.side == .old, let l { idx.append(l) }
                    if sel.side == .new, let rr { idx.append(rr) }
                default: break
                }
            }
            var seen = Set<Int>()
            return idx.filter { seen.insert($0).inserted }.map { diff.lines[$0] }
        }

        func isSelected(row: Int, side: Side?) -> Bool {
            guard let sel = selection else { return false }
            let lo = min(sel.anchor, sel.current), hi = max(sel.anchor, sel.current)
            return row >= lo && row <= hi && (sel.side == nil || sel.side == side)
        }

        func finishSelection() {
            guard let diff else { selection = nil; return }
            let lines = selectedLines()
            selection = nil
            if !lines.isEmpty { model.beginComment(lines: lines, path: diff.change.path) }
            table?.needsDisplay = true
        }

        /// Shift-click: grow the open line draft (same file, same side in split mode) to the clicked line.
        func extendDraft(toLine line: Int, side: Side?) -> Bool {
            guard let diff, let d = model.draft, d.path == diff.change.path,
                  case let .lines(dside, _, _, _) = d.target, side == nil || side == dside,
                  let t = RangeRules.extend(d.target, toLine: line, in: diff) else { return false }
            model.extendDraft(to: t)
            return true
        }

        func expandCollapsed(row: Int) {
            guard row < rows.count, case let .collapsed(r, _) = rows[row], let diff else { return }
            model.expand(r.lowerBound, in: diff.change.path)
        }

        // MARK: data source / delegate

        func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            switch rows[row] {
            case .unified, .split: return style.lineHeight
            case .collapsed: return style.lineHeight + 6
            case .fileHeader: return max(34, ceil(style.font.pointSize * 1.4 + 14))
            case .editor: return Prefs.editorTextHeight(style.font.pointSize) + 70 + style.font.pointSize
            case .comment(let id):
                guard let a = annotations.first(where: { $0.id == id }) else { return 40 }
                let w = cardWidth
                let key = "\(id)|\(a.text.hashValue)|\(Int(w))|\(a.stale)|\(style.font.pointSize)"
                if let h = heightCache[key] { return h }
                let host = NSHostingView(rootView: CommentCard(annotation: a, model: model).frame(width: w))
                let h = max(44, ceil(host.fittingSize.height) + 10)
                heightCache[key] = h
                return h
            }
        }

        var cardWidth: CGFloat { min(720, max(260, visibleWidth - cardLeading - 16)) }

        func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            if case .unified = rows[row] { return codeCell(tableView, row: row) }
            if case .split = rows[row] { return codeCell(tableView, row: row) }
            return content(row: row).map { PinnedCellView(content: $0, coordinator: self) }
        }

        private func codeCell(_ tableView: NSTableView, row: Int) -> NSView {
            let cell = (tableView.makeView(withIdentifier: CodeRowView.id, owner: nil) as? PinnedCellView)
                ?? PinnedCellView(content: CodeRowView(), coordinator: self)
            cell.identifier = CodeRowView.id
            (cell.content as? CodeRowView)?.configure(coordinator: self, row: row)
            cell.needsLayout = true
            return cell
        }

        private func content(row: Int) -> NSView? {
            guard let diff else { return nil }
            switch rows[row] {
            case .unified, .split:
                return nil   // see codeCell
            case .collapsed(_, let count):
                let v = CollapsedRowView()
                v.count = count
                v.style = style
                return v
            case .fileHeader:
                return NSHostingView(rootView: FileHeaderView(change: diff.change, isBinary: diff.isBinary, model: model)
                    .frame(width: visibleWidth, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading))
            case .comment(let id):
                guard let a = annotations.first(where: { $0.id == id }) else { return nil }
                return NSHostingView(rootView: CommentCard(annotation: a, model: model)
                    .frame(width: cardWidth).padding(.leading, cardLeading).padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading))
            case .editor:
                guard let d = draft else { return nil }
                // reuse the same hosting view across reloads so focus and caret survive
                let key = "\(d.path)|\(d.target)|\(String(describing: d.editing))|\(Int(cardWidth))|\(cardLeading)"
                if let host = editorHost, editorKey == key { return host }
                let host = NSHostingView(rootView: AnyView(CommentEditor(draft: d, model: model)
                    .frame(width: cardWidth).padding(.leading, cardLeading).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)))
                editorHost = host
                editorKey = key
                return host
            }
        }

        var cardLeading: CGFloat { mode == .unified ? style.gutterWidth * 2 + style.signWidth : style.gutterWidth + style.signWidth }

        // MARK: drawing data for CodeRowView

        func attributed(line i: Int) -> NSAttributedString {
            let base: NSMutableAttributedString
            if let h = highlighted[i] {
                base = NSMutableAttributedString(attributedString: h)
            } else {
                base = NSMutableAttributedString(string: displayText[i], attributes: [.font: style.font, .foregroundColor: style.text])
            }
            if let ranges = intra[i], let diff {
                let color = diff.lines[i].kind == .added ? style.addedIntra : style.removedIntra
                for r in ranges where NSMaxRange(r) <= base.length { base.addAttribute(.backgroundColor, value: color, range: r) }
            }
            if !searchMatches.isEmpty {
                let current = currentMatch
                for m in searchMatches where m.line == i && NSMaxRange(m.range) <= base.length {
                    let isCurrent = current?.line == i && current?.range == m.range
                    base.addAttribute(.backgroundColor, value: isCurrent ? NSColor.systemOrange : style.searchBG, range: m.range)
                }
            }
            return base
        }

        func line(_ i: Int) -> DiffLine? { diff?.lines[i] }
        func isCommented(_ i: Int) -> Bool { commentedLines.contains(i) }
    }
}

// MARK: - Table subclass with gutter mouse handling

final class DiffNSTableView: NSTableView {
    weak var coordinator: DiffTableView.Coordinator?
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        coordinator?.appearanceChanged()
    }

    private func locate(_ event: NSEvent) -> (row: Int, x: CGFloat) {
        let p = convert(event.locationInWindow, from: nil)
        return (row(at: p), p.x - (coordinator?.scrollX ?? 0))
    }

    private func redraw(_ r: Int?) {
        guard let r, r >= 0, r < numberOfRows else { return }
        (view(atColumn: 0, row: r, makeIfNecessary: false) as? PinnedCellView)?.content.needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        guard let c = coordinator else { return }
        let (r, x) = locate(event)
        let h = c.hit(row: r, x: x)
        let old = c.hover?.row
        c.hover = (h.inGutter && h.line != nil) ? (r, h.side) : nil
        if old != c.hover?.row { redraw(old) }
        redraw(c.hover?.row)
        if h.inGutter && h.line != nil { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
    }

    override func mouseExited(with event: NSEvent) {
        let old = coordinator?.hover?.row
        coordinator?.hover = nil
        redraw(old)
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        guard let c = coordinator else { return }
        window?.makeFirstResponder(self)
        let (r, x) = locate(event)
        guard r >= 0 else { return }
        if case .collapsed = c.rows[r] { c.expandCollapsed(row: r); return }
        let h = c.hit(row: r, x: x)
        guard h.line != nil else { return }
        if h.inGutter || event.clickCount == 2 {
            if event.modifierFlags.contains(.shift), let line = h.line, c.extendDraft(toLine: line, side: h.side) {
                return
            }
            c.selection = (r, r, h.side)
            needsDisplay = true
            if event.clickCount == 2 { c.finishSelection() }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let c = coordinator, let sel = c.selection else { return }
        let (r, _) = locate(event)
        guard r >= 0, r != sel.current else { autoscroll(with: event); return }
        if case .unified = c.rows[r] {} else if case .split = c.rows[r] {} else { autoscroll(with: event); return }
        c.selection = (sel.anchor, r, sel.side)
        autoscroll(with: event)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let c = coordinator, c.selection != nil else { return }
        if event.modifierFlags.contains(.shift) && event.clickCount == 1 {
            // shift-click extends; open the editor right away
        }
        c.finishSelection()
    }
}

/// Rows are repositioned while scrolling sideways, so they must be drawn in step with the scroll:
/// responsive scrolling would show pre-rendered rows at the old position for a moment.
final class DiffScrollView: NSScrollView {
    override class var isCompatibleWithResponsiveScrolling: Bool { false }
}

// MARK: - Row views

/// Table cell that keeps its content over the visible part of the table while the table scrolls sideways.
final class PinnedCellView: NSView {
    let content: NSView
    private weak var coordinator: DiffTableView.Coordinator?

    init(content: NSView, coordinator: DiffTableView.Coordinator) {
        self.content = content
        self.coordinator = coordinator
        super.init(frame: .zero)
        content.translatesAutoresizingMaskIntoConstraints = true
        content.autoresizingMask = []
        addSubview(content)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        pin()
    }

    func pin() {
        guard let c = coordinator, content.superview === self else { return }
        let f = NSRect(x: c.scrollX, y: 0, width: c.visibleWidth, height: bounds.height)
        if content.frame != f { content.frame = f }
        if content is CodeRowView { content.needsDisplay = true }   // its text moves the other way
    }
}

final class CodeRowView: NSView {
    static let id = NSUserInterfaceItemIdentifier("code")
    private weak var coordinator: DiffTableView.Coordinator?
    private var row = 0

    override var isFlipped: Bool { true }

    func configure(coordinator: DiffTableView.Coordinator, row: Int) {
        self.coordinator = coordinator
        self.row = row
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = coordinator, row < c.rows.count else { return }
        let st = c.style
        switch c.rows[row] {
        case .unified(let i):
            guard let l = c.line(i) else { return }
            drawLine(l, index: i, side: nil, x: 0, width: bounds.width, gutters: [l.oldNumber, l.newNumber], c: c, st: st)
        case let .split(li, ri):
            let hw = c.halfWidth
            drawHalf(li, side: .old, x: 0, width: hw, c: c, st: st)
            drawHalf(ri, side: .new, x: hw, width: bounds.width - hw, c: c, st: st)
            st.separator.setFill()
            NSRect(x: hw - 0.5, y: 0, width: 1, height: bounds.height).fill()
            // one marker at the left edge, whichever side the comment is on
            if [li, ri].contains(where: { $0.map(c.isCommented) ?? false }) {
                st.commentMarker.setFill()
                NSRect(x: 0, y: 0, width: 3, height: bounds.height).fill()
            }
        default:
            break
        }
    }

    private func drawHalf(_ i: Int?, side: Side, x: CGFloat, width: CGFloat, c: DiffTableView.Coordinator, st: DiffStyle) {
        guard let i, let l = c.line(i) else {
            st.emptyBG.setFill()
            NSRect(x: x, y: 0, width: width, height: bounds.height).fill()
            return
        }
        drawLine(l, index: i, side: side, x: x, width: width, gutters: [side == .old ? l.oldNumber : l.newNumber], c: c, st: st)
    }

    private func drawLine(_ l: DiffLine, index i: Int, side: Side?, x: CGFloat, width: CGFloat, gutters: [Int?],
                          c: DiffTableView.Coordinator, st: DiffStyle) {
        let h = bounds.height
        let gutterTotal = st.gutterWidth * CGFloat(gutters.count)
        let (bg, gbg, sign): (NSColor?, NSColor, String) = {
            switch l.kind {
            case .added: return (st.addedBG, st.addedGutterBG, "+")
            case .removed: return (st.removedBG, st.removedGutterBG, "−")
            case .context: return (nil, st.gutterBG, "")
            }
        }()
        if let bg { bg.setFill(); NSRect(x: x, y: 0, width: width, height: h).fill() }
        gbg.setFill()
        NSRect(x: x, y: 0, width: gutterTotal, height: h).fill()

        if c.isSelected(row: row, side: side) {
            st.selectionBG.setFill()
            NSRect(x: x, y: 0, width: width, height: h).fill()
        }
        if side == nil, c.isCommented(i) {
            st.commentMarker.setFill()
            NSRect(x: x, y: 0, width: 3, height: h).fill()
        }

        let numAttrs: [NSAttributedString.Key: Any] = [.font: st.font, .foregroundColor: st.lineNumber]
        let textY = (h - (st.font.ascender - st.font.descender)) / 2
        for (k, n) in gutters.enumerated() {
            guard let n else { continue }
            let s = "\(n)" as NSString
            let w = s.size(withAttributes: numAttrs).width
            s.draw(at: NSPoint(x: x + st.gutterWidth * CGFloat(k + 1) - w - 8, y: textY), withAttributes: numAttrs)
        }

        // hover "+" button in the gutter
        if let hv = c.hover, hv.row == row, hv.side == side {
            let size = min(h - 2, 16)
            let r = NSRect(x: x + gutterTotal - size - 2, y: (h - size) / 2, width: size, height: size)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
            let plus = "+" as NSString
            let pa: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: size - 3), .foregroundColor: NSColor.white]
            let ps = plus.size(withAttributes: pa)
            plus.draw(at: NSPoint(x: r.midX - ps.width / 2, y: r.midY - ps.height / 2), withAttributes: pa)
        }

        let signColor = l.kind == .added ? st.addedSign : st.removedSign
        (sign as NSString).draw(at: NSPoint(x: x + gutterTotal + 4, y: textY),
                                withAttributes: [.font: st.font, .foregroundColor: signColor])

        let textX = x + gutterTotal + st.signWidth
        NSGraphicsContext.saveGraphicsState()
        NSRect(x: textX, y: 0, width: max(0, width - gutterTotal - st.signWidth), height: h).clip()
        c.attributed(line: i).draw(at: NSPoint(x: textX - c.scrollX, y: textY))
        NSGraphicsContext.restoreGraphicsState()
    }
}

final class CollapsedRowView: NSView {
    var count = 0
    var style: DiffStyle?
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        (style?.collapsedBG ?? NSColor.controlAccentColor.withAlphaComponent(0.08)).setFill()
        bounds.fill()
        (style?.separator ?? NSColor.separatorColor).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
        let s = "⋯ \(count) unchanged lines — click to expand" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: max(10, (style?.font.pointSize ?? 12) - 2), weight: .regular),
            .foregroundColor: (style?.lineNumber ?? NSColor.secondaryLabelColor).withAlphaComponent(0.8)]
        let size = s.size(withAttributes: attrs)
        let visible = visibleRect
        s.draw(at: NSPoint(x: visible.midX - size.width / 2, y: (bounds.height - size.height) / 2), withAttributes: attrs)
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
