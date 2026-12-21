import SwiftUI

@main
struct MDiffApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings { SettingsView() }
            .commands { ReviewCommands() }
    }
}
