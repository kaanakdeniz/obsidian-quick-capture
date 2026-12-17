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
    @ObservedObject var updates: UpdateCheckModel
    @ObservedObject var capture: CaptureModel
    private let isFirstSetup: Bool
    let installUpdate: (String) -> Void
    let apply: (CaptureSettings) throws -> Void

    init(settings: CaptureSettings, updates: UpdateCheckModel, capture: CaptureModel,
         initialError: String? = nil, installUpdate: @escaping (String) -> Void,
         apply: @escaping (CaptureSettings) throws -> Void) {
        self._draft = StateObject(wrappedValue: SettingsDraft(settings, initialError: initialError))
        self.updates = updates
        self.capture = capture
        self.isFirstSetup = settings.inboxPath.isEmpty
        self.installUpdate = installUpdate
        self.apply = apply
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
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
                Spacer(minLength: 0)
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .help("The selected folder is the inbox. Notes and images go into dated subfolders inside it.")
                    .accessibilityLabel("Inbox folder information")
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
                Divider()
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Software updates").fontWeight(.medium)
                        Text(updateDescription)
                            .font(.system(size: 11))
                            .foregroundStyle(updateIsError ? Color.red : Color.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("update-settings-status")
                    }
                    Spacer(minLength: 0)
                    Button(updateButtonTitle, action: updateAction)
                        .disabled(updateButtonDisabled)
                        .accessibilityIdentifier("update-settings-action")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                Divider().padding(.horizontal, 16)
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Automatically check for updates").fontWeight(.medium)
                        Text("At launch and once a day.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Toggle("Automatically check for updates", isOn: $updates.automaticChecks)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .tint(CaptureStyle.accent)
                        .accessibilityIdentifier("update-settings-automatic")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .font(.system(size: 13))
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.08)))
            if draft.isError && !draft.message.isEmpty {
                Text(draft.message)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.red)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-status")
            }
            Divider()
            HStack(spacing: 12) {
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown")")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                if !draft.isError, !draft.message.isEmpty {
                    Text(draft.message)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("settings-status")
                }
                Spacer()
                Button(isFirstSetup ? "Start capturing" : "Apply") {
                    do {
                        try apply(draft.settings)
                        draft.message = "Saved"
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

    var updateButtonTitle: String {
        switch updates.state {
        case .available: return "Install Update"
        case .checking: return "Checking…"
        case .failed: return "Try Again"
        case .notChecked, .upToDate: return "Check Now"
        }
    }

    var updateButtonDisabled: Bool {
        if case .checking = updates.state { return true }
        if isUpdateAvailable { return !updates.canInstall(hasUnsavedCapture: hasUnsavedCapture) }
        return false
    }

    private var hasUnsavedCapture: Bool { !capture.text.isEmpty || !capture.images.isEmpty }

    private var updateIsError: Bool {
        if case .failed = updates.state { return true }
        return false
    }

    private var isUpdateAvailable: Bool {
        if case .available = updates.state { return true }
        return false
    }

    private var updateDescription: String {
        switch updates.state {
        case .notChecked:
            return updates.automaticChecks ? "Checks daily while Quick Capture is running." : "Not checked yet."
        case .checking:
            return "Checking for the latest release."
        case .upToDate:
            return "You’re up to date. \(lastCheckDescription)"
        case .available(let version, _):
            let status = hasUnsavedCapture
                ? "Version \(version) is available. Save or discard your draft before installing."
                : "Version \(version) is available."
            return "\(status) \(lastCheckDescription)"
        case .failed(let message):
            return "Couldn’t check for updates. \(message)"
        }
    }

    func updateAction() {
        switch updates.state {
        case .available:
            guard updates.canInstall(hasUnsavedCapture: hasUnsavedCapture) else { return }
            updates.installAvailableUpdate(installUpdate)
        case .notChecked, .upToDate, .failed:
            updates.check()
        case .checking:
            break
        }
    }

    private var lastCheckDescription: String {
        guard let date = updates.lastCheckedAt else {
            return updates.automaticChecks ? "Checks run daily while the app is open." : ""
        }
        return "Last checked at \(date.formatted(date: .omitted, time: .shortened))."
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
