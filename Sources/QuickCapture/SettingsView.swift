import AppKit
import CaptureCore
import SwiftUI

private final class SettingsDraft: ObservableObject {
    @Published var settings: CaptureSettings
    @Published var message = ""
    @Published var isError = false
    init(_ settings: CaptureSettings, initialError: String?) {
        self.settings = settings
        self.message = initialError ?? ""
        self.isError = initialError != nil
    }
}

struct SettingsView: View {
    @StateObject private var draft: SettingsDraft
    private let isFirstSetup: Bool
    let checkForUpdates: () -> Void
    let apply: (CaptureSettings) throws -> Void

    init(settings: CaptureSettings, initialError: String? = nil, checkForUpdates: @escaping () -> Void,
         apply: @escaping (CaptureSettings) throws -> Void) {
        self._draft = StateObject(wrappedValue: SettingsDraft(settings, initialError: initialError))
        self.isFirstSetup = settings.inboxPath.isEmpty
        self.checkForUpdates = checkForUpdates
        self.apply = apply
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(isFirstSetup ? "Choose your inbox" : "Capture settings")
                    .font(.system(size: 20, weight: .medium))
                Text(isFirstSetup
                     ? "Select an existing folder in your Obsidian vault. Quick Capture won’t choose or create a vault for you."
                     : "Your shortcut. Your inbox.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Inbox folder").fontWeight(.medium)
                        Text(draft.settings.inboxPath.isEmpty ? "No folder selected" : draft.settings.inboxPath)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    Button("Choose…", action: chooseFolder)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                Divider()
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Global shortcut").fontWeight(.medium)
                        Text("Click to record. Escape cancels.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    ShortcutRecorder(shortcut: draft.settings.shortcut) { shortcut, error in
                        if let shortcut { draft.settings.shortcut = shortcut }
                        draft.message = error ?? ""
                        draft.isError = error != nil
                    }
                    .frame(width: 160, height: 28)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .font(.system(size: 13))
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.08)))
            Text("The selected folder is the inbox. Notes and images go into dated subfolders inside it.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !draft.message.isEmpty {
                Text(draft.message)
                    .font(.system(size: 12))
                    .foregroundStyle(draft.isError ? Color.red : Color.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-status")
            }
            Divider()
            HStack(spacing: 12) {
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown")")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                Button("Check for Updates", action: checkForUpdates)
                    .controlSize(.small)
                Spacer()
                Button(isFirstSetup ? "Start capturing" : "Apply") {
                    do {
                        try apply(draft.settings)
                        draft.message = "Settings saved."
                        draft.isError = false
                    } catch {
                        draft.message = error.localizedDescription
                        draft.isError = true
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(CaptureStyle.accent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(draft.settings.inboxPath.isEmpty)
            }
        }
        .padding(24)
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(width: 580)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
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
