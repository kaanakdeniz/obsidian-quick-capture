import AppKit
import CaptureCore
import SwiftUI

private final class SettingsDraft: ObservableObject {
    @Published var settings: CaptureSettings
    @Published var message = ""
    @Published var isError = false
    init(_ settings: CaptureSettings) { self.settings = settings }
}

struct SettingsView: View {
    @ObservedObject private var draft: SettingsDraft
    let apply: (CaptureSettings) throws -> Void

    init(settings: CaptureSettings, apply: @escaping (CaptureSettings) throws -> Void) {
        self.draft = SettingsDraft(settings)
        self.apply = apply
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Capture settings").font(.title2.weight(.semibold))
            VStack(alignment: .leading, spacing: 6) {
                Text("Global shortcut")
                ShortcutRecorder(shortcut: draft.settings.shortcut) { shortcut, error in
                    if let shortcut { draft.settings.shortcut = shortcut }
                    draft.message = error ?? ""
                    draft.isError = error != nil
                }
                .frame(width: 180, height: 28)
                Text("Click, then press the shortcut. Escape cancels.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Inbox folder")
                HStack {
                    Text(draft.settings.inboxPath.isEmpty ? "Choose an inbox folder" : draft.settings.inboxPath)
                        .textSelection(.enabled).lineLimit(3)
                    Spacer()
                    Button("Choose…") { chooseFolder() }
                }
                Text("Notes are saved in dated subfolders of this folder.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(draft.message).foregroundStyle(draft.isError ? Color.red : Color.secondary)
                .textSelection(.enabled)
            Spacer()
            HStack {
                Spacer()
                Button("Apply") {
                    do {
                        try apply(draft.settings)
                        draft.message = "Settings saved."
                        draft.isError = false
                    } catch {
                        draft.message = error.localizedDescription
                        draft.isError = true
                    }
                }
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(20)
        .frame(minWidth: 520, minHeight: 280)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Inbox"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let bookmark = try url.bookmarkData(options: .withSecurityScope,
                                                    includingResourceValuesForKeys: nil, relativeTo: nil)
                draft.settings.inboxPath = url.standardizedFileURL.path
                draft.settings.createInboxIfMissing = false
                draft.settings.inboxBookmark = bookmark
                draft.message = ""
                draft.isError = false
            } catch {
                draft.message = "Could not retain folder access: \(error.localizedDescription)"
                draft.isError = true
            }
        }
    }
}

struct ShortcutRecorder: NSViewRepresentable {
    let shortcut: CaptureShortcut
    let onRecord: (CaptureShortcut?, String?) -> Void

    func makeNSView(context: Context) -> RecorderButton {
        let button = RecorderButton()
        button.bezelStyle = .rounded
        button.setAccessibilityLabel("Record global shortcut")
        button.target = button
        button.action = #selector(RecorderButton.beginRecording)
        button.onRecord = onRecord
        button.title = shortcut.description
        return button
    }

    func updateNSView(_ button: RecorderButton, context: Context) {
        button.onRecord = onRecord
        button.currentTitle = shortcut.description
        if !button.recording { button.title = shortcut.description }
    }
}
