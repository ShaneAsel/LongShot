import SwiftUI
import KeyboardShortcuts
import UserNotifications

@main
struct LongShotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("LongShot", systemImage: "camera.viewfinder") {
            MenuContent()
        }
        Settings {
            SettingsView()
        }
    }
}

struct MenuContent: View {
    var body: some View {
        Button("Capture Region…") { runCapture(.region) }
        Button("Capture Window…") { runCapture(.window) }
        Button("Capture Full Screen") { runCapture(.fullScreen) }
        Button("Capture Full Screen in 5s") { runCapture(.timed) }
        Divider()
        Button("Capture Full Webpage") { Task { await PageCapturer.run() } }
            .disabled(BrowserDriver.frontmost() == nil)
        Divider()
        SettingsLink { Text("Settings…") }
        Button("Quit LongShot") { NSApp.terminate(nil) }
    }

    private func runCapture(_ kind: CaptureService.Kind) {
        Task { await CaptureService.capture(kind) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        installHotkeys()
    }

    private func installHotkeys() {
        KeyboardShortcuts.onKeyUp(for: .captureRegion) { Task { await CaptureService.capture(.region) } }
        KeyboardShortcuts.onKeyUp(for: .captureWindow) { Task { await CaptureService.capture(.window) } }
        KeyboardShortcuts.onKeyUp(for: .captureFullScreen) { Task { await CaptureService.capture(.fullScreen) } }
        KeyboardShortcuts.onKeyUp(for: .captureWebpage) { Task { await PageCapturer.run() } }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let path = response.notification.request.content.userInfo["path"] as? String {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
    }
}

extension KeyboardShortcuts.Name {
    static let captureRegion = Self("captureRegion")
    static let captureWindow = Self("captureWindow")
    static let captureFullScreen = Self("captureFullScreen")
    static let captureWebpage = Self("captureWebpage")
}
