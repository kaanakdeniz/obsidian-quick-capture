import AppKit
import Carbon
import CaptureCore
import SwiftUI

private let defaultInbox = ""

struct CaptureView: View {
    @ObservedObject var model: CaptureModel
    @StateObject private var editor = MarkdownEditorController()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                formatButton("Bold", systemImage: "bold", command: .bold)
                formatButton("Italic", systemImage: "italic", command: .italic)
                Button("H2") { apply(.heading) }
                    .help("Heading")
                    .accessibilityLabel("Heading")
                Menu {
                    ForEach(1...6, id: \.self) { level in
                        Button("Heading \(level)") { apply(.headingLevel(level)) }
                    }
                } label: { Text("H…") }
                    .help("More heading levels")
                    .accessibilityLabel("More heading levels")
                formatButton("Bulleted list", systemImage: "list.bullet", command: .bulletedList)
                formatButton("Numbered list", systemImage: "list.number", command: .numberedList)
                formatButton("Checklist", systemImage: "checklist", command: .checklist)
                formatButton("Quote", systemImage: "text.quote", command: .quote)
                formatButton("Inline code", systemImage: "chevron.left.forwardslash.chevron.right", command: .inlineCode)
                formatButton("Code block", systemImage: "curlybraces", command: .codeBlock)
                formatButton("Link", systemImage: "link", command: .link)
                Spacer()
            }
            .buttonStyle(.borderless)
            MarkdownEditor(text: $model.text, controller: editor)
            HStack {
                Text(model.message)
                    .foregroundStyle(model.isError ? Color.red : Color.secondary)
                    .textSelection(.enabled)
                Spacer()
                Button("Save to Inbox") {
                    if !model.save() { focusEditor() }
                }
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(20)
        .frame(minWidth: 480, minHeight: 300)
        .onAppear { DispatchQueue.main.async { focusEditor() } }
        .onReceive(NotificationCenter.default.publisher(for: .captureFocus)) { _ in
            focusEditor()
        }
    }

    private func focusEditor() {
        editor.focus()
    }

    private func apply(_ command: MarkdownCommand) {
        editor.apply(command)
    }

    private func formatButton(_ title: String, systemImage: String, command: MarkdownCommand) -> some View {
        Button { apply(command) } label: {
            Image(systemName: systemImage).frame(width: 22, height: 22)
        }
        .help(title)
        .accessibilityLabel(title)
    }
}

extension Notification.Name {
    static let captureFocus = Notification.Name("QuickCaptureFocus")
}

private func hotKeyHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let userData, let event else { return OSStatus(eventNotHandledErr) }
    let app = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
    var identifier = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
    guard status == noErr, app.handlesHotKey(identifier) else { return OSStatus(eventNotHandledErr) }
    app.showCapture()
    return noErr
}

private enum ShortcutRegistrationError: LocalizedError {
    case unavailable(OSStatus)
    case handlerUnavailable
    case replacementFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .unavailable(let code):
            return "Shortcut unavailable or already in use (error \(code)). The previous shortcut is unchanged."
        case .handlerUnavailable:
            return "Global shortcut handling is unavailable. Use Capture from the menu bar."
        case .replacementFailed(let code):
            return "Could not release the previous shortcut (error \(code)). It remains active."
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let settingsStore = CaptureSettingsStore(storage: UserDefaults.standard, defaultInbox: defaultInbox)
    private var settingsCoordinator: CaptureSettingsCoordinator!
    private lazy var model = CaptureModel(writerProvider: { [weak self] in
        guard let settings = self?.settingsCoordinator.current, !settings.inboxPath.isEmpty else {
            throw CaptureSettingsError.noActiveSettings
        }
        return NoteWriter(inbox: URL(fileURLWithPath: settings.inboxPath, isDirectory: true),
                          createInboxIfMissing: settings.createInboxIfMissing,
                          inboxBookmark: settings.inboxBookmark)
    })
    private lazy var presentation = CapturePresentation(model: model) { [weak self] in
        self?.displayCapture()
    }
    private var window: CaptureWindow!
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem!
    private var captureItem: NSMenuItem!
    private var handler: EventHandlerRef?
    private lazy var shortcutRegistration = ShortcutRegistration<EventHotKeyRef>(
        register: { [weak self] shortcut, identifier in
            guard self?.handler != nil else { throw ShortcutRegistrationError.handlerUnavailable }
            var modifiers: UInt32 = 0
            if shortcut.modifiers & CaptureShortcut.control != 0 { modifiers |= UInt32(controlKey) }
            if shortcut.modifiers & CaptureShortcut.option != 0 { modifiers |= UInt32(optionKey) }
            if shortcut.modifiers & CaptureShortcut.shift != 0 { modifiers |= UInt32(shiftKey) }
            if shortcut.modifiers & CaptureShortcut.command != 0 { modifiers |= UInt32(cmdKey) }
            var reference: EventHotKeyRef?
            let result = RegisterEventHotKey(shortcut.keyCode, modifiers,
                EventHotKeyID(signature: 0x51434150, id: identifier),
                GetApplicationEventTarget(), 0, &reference)
            guard result == noErr, let reference else { throw ShortcutRegistrationError.unavailable(result) }
            return reference
        },
        unregister: { reference in
            let result = UnregisterEventHotKey(reference)
            if result != noErr { throw ShortcutRegistrationError.replacementFailed(result) }
        }
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        var settingsError: String?
        let settings: CaptureSettings?
        do {
            settings = try settingsStore.load()
        } catch {
            settings = nil
            settingsError = error.localizedDescription
        }
        settingsCoordinator = CaptureSettingsCoordinator(store: settingsStore, current: settings)
        window = CaptureWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 360),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Capture"
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: CaptureView(model: model))
        model.onSaved = { [weak self] in self?.window.orderOut(nil) }
        window.onSave = { [weak self] in _ = self?.model.save() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: "Capture")
        let menu = NSMenu()
        captureItem = NSMenuItem(title: "Capture", action: #selector(openCapture), keyEquivalent: "")
        menu.addItem(captureItem)
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Capture", action: #selector(quit), keyEquivalent: ""))
        statusItem.menu = menu

        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(), hotKeyHandler, 1, &type,
            Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        if installStatus != noErr {
            settingsError = ShortcutRegistrationError.handlerUnavailable.localizedDescription
        } else if let settings {
            do {
                try shortcutRegistration.activate(settings.shortcut)
            } catch {
                settingsError = error.localizedDescription
            }
        }
        refreshCaptureMenu()
        if let settingsError {
            model.isError = true
            model.message = settingsError
            showCapture()
        } else if settings?.inboxPath.isEmpty == true {
            openSettings()
        }
    }

    func handlesHotKey(_ identifier: EventHotKeyID) -> Bool {
        identifier.signature == 0x51434150 && identifier.id == shortcutRegistration.identifier
            && shortcutRegistration.shortcut != nil
    }

    private func refreshCaptureMenu() {
        captureItem.title = shortcutRegistration.shortcut.map { "Capture  \($0.description)" } ?? "Capture (shortcut unavailable)"
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let settings = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 310),
                                    styleMask: [.titled, .closable, .resizable],
                                    backing: .buffered, defer: false)
            settings.title = "Capture Settings"
            settings.isReleasedWhenClosed = false
            settings.delegate = self
            settings.center()
            settingsWindow = settings
        }
        guard let settingsWindow else { return }
        if !settingsWindow.isVisible {
            let current = settingsCoordinator.current ?? .defaults(inboxPath: defaultInbox)
            settingsWindow.contentView = NSHostingView(rootView: SettingsView(settings: current) { [weak self] settings in
                guard let self else { throw CaptureSettingsError.noActiveSettings }
                try self.settingsCoordinator.apply(settings, activate: self.shortcutRegistration.activate)
                self.refreshCaptureMenu()
            })
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        shortcutRegistration.stop()
        if let handler { RemoveEventHandler(handler) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !model.text.isEmpty else { return .terminateNow }
        showCapture()
        let alert = NSAlert()
        alert.messageText = "Discard unsaved capture?"
        alert.informativeText = "Your draft has not been saved."
        alert.addButton(withTitle: "Keep Editing")
        alert.addButton(withTitle: "Discard and Quit")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    @objc private func openCapture() { showCapture() }
    @objc private func quit() { NSApp.terminate(nil) }

    func showCapture() {
        presentation.show()
    }

    private func displayCapture() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: .captureFocus, object: nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
