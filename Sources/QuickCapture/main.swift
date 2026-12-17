import AppKit
import Carbon
import CaptureCore
import SwiftUI

private let defaultInbox = ""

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
    private var startupSettingsError: String?
    private var updateWindow: NSWindow?
    private var progressWindow: NSWindow?
    @MainActor private var installation: UpdateInstallation?
    @MainActor private lazy var updates = UpdateCheckModel()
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
            contentRect: NSRect(x: 0, y: 0, width: 660, height: 440),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Quick Capture"
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: CaptureView(model: model, settings: settingsCoordinator,
                                                               openSettings: { [weak self] in self?.openSettings() }))
        model.onSaved = { [weak self] in self?.window.orderOut(nil) }
        window.onSave = { [weak self] in
            guard let self else { return }
            guard self.settingsCoordinator.current?.inboxPath.isEmpty == false else {
                self.openSettings()
                return
            }
            _ = self.model.save()
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: "Capture")
        let menu = NSMenu()
        captureItem = NSMenuItem(title: "Capture", action: #selector(openCapture), keyEquivalent: "")
        menu.addItem(captureItem)
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Check for Updates", action: #selector(checkForUpdates), keyEquivalent: ""))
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
        startupSettingsError = settingsError
        if let settingsError {
            model.isError = true
            model.message = settingsError
        }
        if settings?.inboxPath.isEmpty != false {
            openSettings()
        } else if settingsError != nil {
            showCapture()
        }
        Task { @MainActor [weak self] in self?.updates.startDailyChecks() }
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
            let settings = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 300),
                                    styleMask: [.titled, .closable],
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
            let updateModel = MainActor.assumeIsolated { updates }
            let content = NSHostingView(rootView: SettingsView(settings: current,
                                                              updates: updateModel,
                                                              capture: model,
                                                              initialError: startupSettingsError,
                                                              installUpdate: { [weak self] version in
                Task { @MainActor in self?.beginUpdateInstallation(version) }
            }) { [weak self] settings in
                guard let self else { throw CaptureSettingsError.noActiveSettings }
                let needsSetup = self.settingsCoordinator.current?.inboxPath.isEmpty != false
                try self.settingsCoordinator.apply(settings, activate: self.shortcutRegistration.activate)
                self.startupSettingsError = nil
                self.refreshCaptureMenu()
                if needsSetup {
                    self.model.isError = false
                    self.model.message = ""
                    self.settingsWindow?.orderOut(nil)
                    self.showCapture()
                }
            })
            settingsWindow.contentView = content
            settingsWindow.setContentSize(content.fittingSize)
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow.makeKeyAndOrderFront(nil)
    }

    @objc private func checkForUpdates() {
        Task { @MainActor in presentUpdateCheck() }
    }

    @MainActor private func presentUpdateCheck() {
        if updateWindow == nil {
            let update = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 200),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            update.title = "Software Update"
            update.isReleasedWhenClosed = false
            update.delegate = self
            update.center()
            let content = NSHostingView(rootView: UpdateCheckView(
                model: updates,
                capture: model,
                close: { [weak self] in self?.updateWindow?.orderOut(nil) },
                installUpdate: { [weak self] version in
                    Task { @MainActor in self?.beginUpdateInstallation(version) }
                }
            ))
            update.contentView = content
            update.setContentSize(content.fittingSize)
            updateWindow = update
        }
        NSApp.activate(ignoringOtherApps: true)
        updateWindow?.makeKeyAndOrderFront(nil)
        updates.check()
    }

    @MainActor private func beginUpdateInstallation(_ version: String) {
        guard model.text.isEmpty, model.images.isEmpty else {
            let alert = NSAlert()
            alert.messageText = "Save your capture before installing"
            alert.informativeText = "Quick Capture can’t install an update while a draft or attached image is unsaved."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        let alert = NSAlert()
        alert.messageText = "Install Quick Capture \(version)?"
        alert.informativeText = "Quick Capture downloads and verifies the update in the background, then restarts. Your settings and inbox stay in place."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Install and Restart")
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        if let installation, installation.state == .running {
            progressWindow?.makeKeyAndOrderFront(nil)
            return
        }

        let installation = UpdateInstallation(version: version)
        self.installation = installation
        updateWindow?.orderOut(nil)
        settingsWindow?.orderOut(nil)
        let progress = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 100),
                                styleMask: [.titled], backing: .buffered, defer: false)
        progress.title = "Software Update"
        progress.isReleasedWhenClosed = false
        let content = NSHostingView(rootView: UpdateProgressView(installation: installation) { [weak self] in
            self?.progressWindow?.orderOut(nil)
            self?.progressWindow = nil
            self?.installation = nil
        })
        progress.contentView = content
        progress.setContentSize(content.fittingSize)
        progress.center()
        progressWindow = progress
        NSApp.activate(ignoringOtherApps: true)
        progress.makeKeyAndOrderFront(nil)
        installation.start(appBundle: Bundle.main.bundleURL) { [weak self] in
            self?.relaunchAfterUpdate()
        }
    }

    @MainActor private func relaunchAfterUpdate() {
        // A detached shell reopens the replaced app once this process has exited.
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"",
                              "relaunch", String(ProcessInfo.processInfo.processIdentifier),
                              Bundle.main.bundleURL.path]
        do {
            try relaunch.run()
        } catch {
            NSLog("Quick Capture could not schedule a relaunch: \(error.localizedDescription)")
        }
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        shortcutRegistration.stop()
        if let handler { RemoveEventHandler(handler) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !model.text.isEmpty || !model.images.isEmpty else { return .terminateNow }
        showCapture()
        let alert = NSAlert()
        alert.messageText = "Discard unsaved capture?"
        alert.informativeText = "Your text and attached images have not been saved."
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
        guard settingsCoordinator.current?.inboxPath.isEmpty == false else {
            openSettings()
            return
        }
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
