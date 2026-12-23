import AppKit
import MDiffCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var windows: [String: NSWindow] = [:]
    private var models: [String: ReviewModel] = [:]
    private let store = SessionStore()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // handle mdiff:// URLs ourselves; SwiftUI has no scene that wants them
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.applyAppearance(UserDefaults.standard.string(forKey: Prefs.appearance) ?? "system")
    }

    /// The CLI launches the app again when it needs it. `windows` also covers reviews that are minimized.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { windows.isEmpty }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let withComments = models.values.filter { !$0.annotations.isEmpty || $0.hasUnsavedDraft }
        if !withComments.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Quit mDiff?"
            alert.informativeText = "Open reviews will be cancelled; their comments stay in ~/.mdiff/sessions but callers get \"cancelled\"."
            alert.addButton(withTitle: "Quit")
            alert.addButton(withTitle: "Keep Reviewing")
            if alert.runModal() != .alertFirstButtonReturn { return .terminateCancel }
        }
        for id in models.keys { try? store.setStatus(id, .cancelled) }
        return .terminateNow
    }

    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let comps = URLComponents(string: s), comps.scheme == "mdiff", comps.host == "open",
              let id = comps.queryItems?.first(where: { $0.name == "session" })?.value else { return }
        openSession(id, background: comps.queryItems?.contains { $0.name == "background" && $0.value == "1" } ?? false)
    }

    @MainActor
    func openSession(_ id: String, background: Bool = false) {
        if !background { NSApp.activate(ignoringOtherApps: true) }
        if let w = windows[id] {
            if background { w.orderFront(nil) } else { w.makeKeyAndOrderFront(nil) }
            return
        }
        guard let model = try? ReviewModel(sessionID: id, store: store) else {
            let alert = NSAlert()
            alert.messageText = "Unknown mDiff session \(id)"
            alert.runModal()
            return
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 900),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = model.windowTitle
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentViewController = NSHostingController(rootView: ReviewWindowView(model: model))
        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        if !window.setFrameUsingName("mDiffReview") {
            let size = NSSize(width: min(1400, visible.width * 0.9), height: min(900, visible.height * 0.9))
            window.setFrame(NSRect(origin: .zero, size: size), display: false)
            window.center()
        }
        window.setFrameAutosaveName("mDiffReview")
        // cascade additional windows so they don't stack exactly
        if let last = windows.values.first { window.setFrameTopLeftPoint(NSPoint(x: last.frame.minX + 30, y: last.frame.maxY - 30)) }
        window.setFrame(window.constrainFrameRect(window.frame, to: window.screen ?? NSScreen.main), display: false)
        model.onClose = { [weak self] in self?.close(id) }
        windows[id] = window
        models[id] = model
        if background { window.orderFront(nil) } else { window.makeKeyAndOrderFront(nil) }
        Task { await model.load() }
    }

    private func close(_ id: String) {
        if ActiveReview.shared.model === models[id] { ActiveReview.shared.model = nil }
        // forget the review first: closing the last window quits the app
        let window = windows.removeValue(forKey: id)
        models[id] = nil
        window?.delegate = nil
        window?.close()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, let id = windows.first(where: { $0.value === w })?.key else { return }
        ActiveReview.shared.model = models[id]
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let id = windows.first(where: { $0.value === sender })?.key, let model = models[id] else { return true }
        model.cancel()
        return false   // model.cancel() closes the window itself if confirmed
    }
}
