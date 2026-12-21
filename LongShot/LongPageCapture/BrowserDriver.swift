import AppKit

/// Finds the frontmost supported browser window and runs JavaScript in its
/// active tab via Apple Events.
struct BrowserDriver {
    enum Kind: String, CaseIterable {
        case safari = "com.apple.Safari"
        case chrome = "com.google.Chrome"

        var scriptTarget: String {
            switch self {
            case .safari: return "Safari"
            case .chrome: return "Google Chrome"
            }
        }

        var setupHint: String {
            switch self {
            case .safari:
                return "In Safari, enable the Develop menu (Settings → Advanced), then check Develop → Allow JavaScript from Apple Events. Also approve the Automation prompt for LongShot if it appears."
            case .chrome:
                return "In Chrome, check View → Developer → Allow JavaScript from Apple Events. Also approve the Automation prompt for LongShot if it appears."
            }
        }
    }

    enum DriverError: LocalizedError {
        case scriptError(message: String, kind: Kind)
        case noResult

        var errorDescription: String? {
            switch self {
            case .scriptError(let message, let kind):
                return "The browser refused the automation command: \(message)\n\n\(kind.setupHint)"
            case .noResult:
                return "The browser returned no result for the automation command."
            }
        }
    }

    let kind: Kind
    let app: NSRunningApplication
    /// Global screen coordinates, top-left origin — same space `screencapture -R` uses.
    let windowBounds: CGRect

    /// Topmost on-screen document window owned by a supported browser.
    static func frontmost() -> BrowserDriver? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        for info in windows {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let app = NSRunningApplication(processIdentifier: pid),
                  let bundleID = app.bundleIdentifier,
                  let kind = Kind(rawValue: bundleID),
                  let boundsDict = info[kCGWindowBounds as String],
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as! CFDictionary),
                  bounds.width > 400, bounds.height > 300
            else { continue }
            return BrowserDriver(kind: kind, app: app, windowBounds: bounds)
        }
        return nil
    }

    /// Runs JavaScript in the active tab and returns its string result.
    /// The script must return a string and contain no `//` comments (newlines are collapsed).
    @MainActor
    @discardableResult
    func runJS(_ js: String) throws -> String {
        let escaped = js
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
        let source: String
        switch kind {
        case .safari:
            source = "tell application \"Safari\" to do JavaScript \"\(escaped)\" in current tab of front window"
        case .chrome:
            source = "tell application \"Google Chrome\" to execute active tab of front window javascript \"\(escaped)\""
        }
        var errorInfo: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            throw DriverError.scriptError(message: "Could not build AppleScript.", kind: kind)
        }
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "\(errorInfo)"
            throw DriverError.scriptError(message: message, kind: kind)
        }
        guard let value = result.stringValue else { throw DriverError.noResult }
        return value
    }
}
