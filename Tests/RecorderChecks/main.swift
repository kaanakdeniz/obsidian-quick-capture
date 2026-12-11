import AppKit
import CaptureCore

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

let app = NSApplication.shared
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
                      styleMask: [.titled], backing: .buffered, defer: false)
let recorder = RecorderButton(frame: NSRect(x: 0, y: 0, width: 180, height: 30))
window.contentView?.addSubview(recorder)
recorder.currentTitle = "⌃⌥Space"
var recorded: CaptureShortcut?
var error: String?
recorder.onRecord = { shortcut, message in recorded = shortcut; error = message }

func event(_ key: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                     windowNumber: window.windowNumber, context: nil,
                     characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!
}

recorder.beginRecording()
check(window.firstResponder === recorder, "recorder must accept first responder")
check(recorder.performKeyEquivalent(with: event("c", code: 8, modifiers: [.control, .option])),
      "recorder must accept a modified key equivalent")
check(recorded == CaptureShortcut(keyCode: 8, modifiers: CaptureShortcut.control | CaptureShortcut.option, keyLabel: "C"),
      "recorder must return the actual key and modifiers")
check(!recorder.recording && error == nil, "valid recording must finish without error")

recorder.beginRecording()
recorder.keyDown(with: event("a", code: 0))
check(recorder.recording && error != nil && recorded == nil, "unmodified key must be rejected")
recorder.keyDown(with: event("\u{1b}", code: 53))
check(!recorder.recording && error == nil, "Escape must cancel recording")
print("Recorder checks passed.")
