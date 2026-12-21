import AppKit
import UserNotifications

/// Wraps `/usr/sbin/screencapture` — the same engine as the native tool, so
/// interactive selection, window shadows, timer, and clipboard mode come for free.
enum CaptureService {
    enum Kind { case region, window, fullScreen, timed }

    static var saveFolder: URL {
        let path = UserDefaults.standard.string(forKey: "saveFolderPath") ?? NSHomeDirectory() + "/Desktop"
        return URL(fileURLWithPath: path)
    }

    static var copyToClipboard: Bool {
        UserDefaults.standard.bool(forKey: "copyToClipboard")
    }

    static func capture(_ kind: Kind) async {
        var args: [String] = []
        switch kind {
        case .region:
            args = ["-i"]
        case .window:
            args = ["-i", "-W"]
        case .fullScreen:
            // Give the menu a moment to close so it isn't in the shot.
            try? await Task.sleep(for: .milliseconds(300))
        case .timed:
            args = ["-T", "5"]
        }

        if copyToClipboard {
            let status = await exec(args + ["-c"])
            if status == 0 {
                await notify(title: "Screenshot copied to clipboard", path: nil)
            }
        } else {
            let dest = destination()
            _ = await exec(args + [dest.path])
            if FileManager.default.fileExists(atPath: dest.path) {
                await notify(title: "Screenshot saved", body: dest.lastPathComponent, path: dest.path)
            }
        }
    }

    static func destination(suffix: String = "") -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let name = "Screenshot \(formatter.string(from: .now))\(suffix).png"
        return saveFolder.appendingPathComponent(name)
    }

    @discardableResult
    static func exec(_ arguments: [String]) async -> Int32 {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = arguments
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: -1)
            }
        }
    }

    static func notify(title: String, body: String? = nil, path: String?) async {
        let content = UNMutableNotificationContent()
        content.title = title
        if let body { content.body = body }
        if let path { content.userInfo = ["path": path] }
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
