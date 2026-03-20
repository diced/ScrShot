import SwiftUI

@main
struct ScrShotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("ScrShot", systemImage: "camera.viewfinder") {
            Button("Capture Region") {
                appDelegate.takeScreenshot(type: "region")
            }
            Button("Capture Window") {
                appDelegate.takeScreenshot(type: "window")
            }
            Button("Capture Monitor") {
                appDelegate.takeScreenshot(type: "monitor")
            }
            Divider()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
