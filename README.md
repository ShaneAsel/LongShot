# LongShot

Menu bar screenshot app for macOS. Still captures (region, window, full screen, 5s timer) via `/usr/sbin/screencapture`, plus full-length webpage capture by scrolling the real Safari/Chrome tab and stitching the frames.

## Build

```sh
swift test   # checks seams and overlap using generated frames
xcodebuild -project LongShot.xcodeproj -scheme LongShot -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/LongShot.app
```

Use Xcode 16 or later and macOS 14 or later. The app uses [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts). Regenerate the Xcode project with XcodeGen if you edit project.yml.

## One-time setup

- **Screen Recording** — macOS prompts on the first capture. Enable LongShot under System Settings → Privacy & Security → Screen & System Audio Recording.
- **Automation** — macOS prompts the first time you capture a full webpage (LongShot → Safari/Chrome). Approve it.
- In **Safari**, enable the Develop menu (Settings → Advanced), then check Develop → Allow JavaScript from Apple Events.
- In **Chrome**, check View → Developer → Allow JavaScript from Apple Events.

The app is ad-hoc signed, so after a rebuild macOS may ask you to re-grant Screen Recording / Automation.

## How full-page capture works

1. Finds the topmost Safari/Chrome window (`BrowserDriver.frontmost()`), brings it forward.
2. Injects CSS to hide scrollbars and disable smooth scrolling.
3. Scrolls viewport-by-viewport via AppleScript-executed JavaScript and captures each frame with `screencapture -R` on the tab's content rect. After the first frame, `position: fixed|sticky` elements are hidden so headers don't repeat at seams.
4. Stitches frames with CoreGraphics, restores the page, saves one PNG (or copies to clipboard).

Keep the same tab active and the window unobstructed during capture. Everything visible in that rectangle may appear in the image. The app attempts to restore the page even when a frame fails.

Infinite feeds and animated pages can leave seams. A capture stops after 80 viewports.
