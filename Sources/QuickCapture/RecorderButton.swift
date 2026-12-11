import AppKit
import CaptureCore

final class RecorderButton: NSButton {
    var onRecord: (CaptureShortcut?, String?) -> Void = { _, _ in }
    var currentTitle = ""
    var recording = false
    override var acceptsFirstResponder: Bool { true }

    @objc func beginRecording() {
        recording = true
        title = "Press shortcut…"
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { super.keyDown(with: event); return }
        record(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording, window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    override func resignFirstResponder() -> Bool {
        if recording {
            recording = false
            title = currentTitle
        }
        return super.resignFirstResponder()
    }

    private func record(_ event: NSEvent) {
        if event.keyCode == 53 {
            recording = false
            title = currentTitle
            onRecord(nil, nil)
            return
        }
        guard !event.isARepeat else { return }
        var modifiers: UInt32 = 0
        if event.modifierFlags.contains(.control) { modifiers |= CaptureShortcut.control }
        if event.modifierFlags.contains(.option) { modifiers |= CaptureShortcut.option }
        if event.modifierFlags.contains(.shift) { modifiers |= CaptureShortcut.shift }
        if event.modifierFlags.contains(.command) { modifiers |= CaptureShortcut.command }
        let raw = event.charactersIgnoringModifiers ?? ""
        let allowed = CharacterSet.alphanumerics.union(.punctuationCharacters).union(.symbols)
        let label: String
        if event.keyCode == 49 {
            label = "Space"
        } else if raw.count == 1, raw.unicodeScalars.allSatisfy({ allowed.contains($0) }) {
            label = raw.uppercased()
        } else {
            onRecord(nil, CaptureSettingsError.invalidShortcut.localizedDescription)
            return
        }
        let shortcut = CaptureShortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers, keyLabel: label)
        do {
            try shortcut.validate()
            recording = false
            currentTitle = shortcut.description
            title = currentTitle
            onRecord(shortcut, nil)
        } catch {
            onRecord(nil, error.localizedDescription)
        }
    }
}
