import SwiftUI
import KeyboardShortcuts

struct SettingsView: View {
    @AppStorage("saveFolderPath") private var saveFolderPath = NSHomeDirectory() + "/Desktop"
    @AppStorage("copyToClipboard") private var copyToClipboard = false

    var body: some View {
        Form {
            Section("Saving") {
                LabeledContent("Save to") {
                    HStack {
                        Text(abbreviatedPath)
                            .truncationMode(.middle)
                            .lineLimit(1)
                        Button("Choose…") { chooseFolder() }
                    }
                }
                Toggle("Copy to clipboard instead of saving", isOn: $copyToClipboard)
            }
            Section("Shortcuts") {
                KeyboardShortcuts.Recorder("Capture region", name: .captureRegion)
                KeyboardShortcuts.Recorder("Capture window", name: .captureWindow)
                KeyboardShortcuts.Recorder("Capture full screen", name: .captureFullScreen)
                KeyboardShortcuts.Recorder("Capture full webpage", name: .captureWebpage)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
        .onAppear { NSApp.activate(ignoringOtherApps: true) }
    }

    private var abbreviatedPath: String {
        (saveFolderPath as NSString).abbreviatingWithTildeInPath
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: saveFolderPath)
        if panel.runModal() == .OK, let url = panel.url {
            saveFolderPath = url.path
        }
    }
}
