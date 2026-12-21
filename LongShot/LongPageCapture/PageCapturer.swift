import AppKit

enum PageCaptureError: LocalizedError {
    case noBrowser
    case noScreenRecordingPermission
    case frameCaptureFailed

    var errorDescription: String? {
        switch self {
        case .noBrowser:
            return "No Safari or Chrome window found. Open the page you want to capture first."
        case .noScreenRecordingPermission:
            return "LongShot needs Screen Recording permission."
        case .frameCaptureFailed:
            return "A frame capture failed. Make sure the browser window is fully on screen."
        }
    }
}

/// Scrolls the real browser tab viewport-by-viewport, captures each frame with
/// `screencapture -R`, and stitches the frames into one tall PNG.
@MainActor
enum PageCapturer {
    private struct Metrics: Decodable {
        let sh: Double   // scrollHeight
        let ih: Double   // innerHeight
        let iw: Double   // innerWidth
        let dpr: Double  // devicePixelRatio
        let sy: Double   // original scrollY
    }

    private struct ScrollResult: Decodable {
        let y: Double    // actual scrollY after the scroll (clamped at the bottom)
        let sh: Double   // scrollHeight, re-read in case lazy content grew the page
    }

    private static let maxFrames = 80
    private static let settleMilliseconds = 350

    static func run() async {
        do {
            try await captureLongPage()
        } catch {
            presentError(error)
        }
    }

    private static func captureLongPage() async throws {
        guard let driver = BrowserDriver.frontmost() else { throw PageCaptureError.noBrowser }
        guard Permissions.hasScreenRecording else {
            Permissions.requestScreenRecording()
            throw PageCaptureError.noScreenRecordingPermission
        }

        driver.app.activate()
        try await Task.sleep(for: .milliseconds(400))

        let metrics = try JSONDecoder().decode(
            Metrics.self, from: Data(try driver.runJS(JS.measure).utf8))

        // Restore the page on cancellation and on failed frames, too.
        defer { _ = try? driver.runJS(JS.restore(scrollY: metrics.sy)) }
        try driver.runJS(JS.prepare)

        // The viewport sits at the bottom of the window; everything above it is
        // browser chrome. Anchoring to the window's bottom edge avoids relying
        // on outerHeight quirks.
        let contentRect = CGRect(
            x: driver.windowBounds.minX,
            y: driver.windowBounds.maxY - metrics.ih,
            width: min(metrics.iw, driver.windowBounds.width),
            height: metrics.ih)

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LongShot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        var frames: [Stitcher.Frame] = []
        var targetY = 0.0
        var lastY = -1.0
        var scrollHeight = metrics.sh

        while frames.count < maxFrames {
            let scroll = try JSONDecoder().decode(
                ScrollResult.self, from: Data(try driver.runJS(JS.scroll(to: targetY)).utf8))
            scrollHeight = scroll.sh
            if scroll.y <= lastY { break }
            try await Task.sleep(for: .milliseconds(settleMilliseconds))

            let frameURL = tmpDir.appendingPathComponent("frame-\(frames.count).png")
            try await captureRect(contentRect, to: frameURL)
            guard let image = Stitcher.loadPNG(frameURL) else {
                throw PageCaptureError.frameCaptureFailed
            }
            frames.append(.init(image: image, yPx: Int((scroll.y * metrics.dpr).rounded())))
            lastY = scroll.y

            if frames.count == 1 {
                // Fixed/sticky elements were captured once in frame 0; hide them
                // for the rest so headers don't repeat at every seam.
                try driver.runJS(JS.hideFixed)
            }
            if scroll.y + metrics.ih >= scrollHeight - 0.5 { break }
            targetY = scroll.y + metrics.ih
        }

        let stitched = try Stitcher.stitch(frames)
        if CaptureService.copyToClipboard {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([NSImage(cgImage: stitched, size: .zero)])
            await CaptureService.notify(title: "Full-page screenshot copied to clipboard", path: nil)
        } else {
            let dest = CaptureService.destination(suffix: " (full page)")
            try Stitcher.writePNG(stitched, to: dest)
            await CaptureService.notify(
                title: "Full-page screenshot saved", body: dest.lastPathComponent, path: dest.path)
        }
    }

    private static func captureRect(_ rect: CGRect, to url: URL) async throws {
        let region = "\(Int(rect.minX)),\(Int(rect.minY)),\(Int(rect.width)),\(Int(rect.height))"
        let status = await CaptureService.exec(["-x", "-t", "png", "-R", region, url.path])
        guard status == 0, FileManager.default.fileExists(atPath: url.path) else {
            throw PageCaptureError.frameCaptureFailed
        }
    }

    private static func presentError(_ error: Error) {
        if case PageCaptureError.noScreenRecordingPermission = error {
            Permissions.showScreenRecordingHelp()
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Couldn't capture the full page"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}

/// JavaScript snippets run in the page. No `//` comments allowed — newlines are
/// collapsed to spaces before being embedded in AppleScript.
private enum JS {
    static let prepare = "(function(){ if(!document.getElementById('__ls_style')){ var s=document.createElement('style'); s.id='__ls_style'; s.textContent='::-webkit-scrollbar{display:none!important} html,*{scroll-behavior:auto!important}'; document.head.appendChild(s); } return 'ok'; })()"

    static let measure = "(function(){ var e=document.documentElement,b=document.body; return JSON.stringify({sh:Math.max(e.scrollHeight,b?b.scrollHeight:0),ih:window.innerHeight,iw:window.innerWidth,dpr:window.devicePixelRatio,sy:window.scrollY}); })()"

    static let hideFixed = "(function(){ window.__lsHidden=[]; var all=document.querySelectorAll('*'); for(var i=0;i<all.length;i++){ var el=all[i]; var p=getComputedStyle(el).position; if(p==='fixed'||p==='sticky'){ window.__lsHidden.push([el,el.style.visibility]); el.style.visibility='hidden'; } } return String(window.__lsHidden.length); })()"

    static func scroll(to y: Double) -> String {
        "(function(){ window.scrollTo(0,\(Int(y))); var e=document.documentElement,b=document.body; return JSON.stringify({y:window.scrollY,sh:Math.max(e.scrollHeight,b?b.scrollHeight:0)}); })()"
    }

    static func restore(scrollY: Double) -> String {
        "(function(){ var s=document.getElementById('__ls_style'); if(s){s.remove();} if(window.__lsHidden){ for(var i=0;i<window.__lsHidden.length;i++){ var x=window.__lsHidden[i]; x[0].style.visibility=x[1]; } delete window.__lsHidden; } window.scrollTo(0,\(Int(scrollY))); return 'ok'; })()"
    }
}
