import AppKit
import Foundation

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

final class IsolatedTextView: NSTextView {
    let clipboard = NSPasteboard.withUniqueName()
    var copyCalls = 0
    var copied = false

    override func copy(_ sender: Any?) {
        copyCalls += 1
        clipboard.clearContents()
        copied = clipboard.setString((string as NSString).substring(with: selectedRange()), forType: .string)
    }

    override func cut(_ sender: Any?) {
        copy(sender)
        insertText("", replacementRange: selectedRange())
    }

    override func paste(_ sender: Any?) {
        if let text = clipboard.string(forType: .string) {
            insertText(text, replacementRange: selectedRange())
        }
    }
}

let app = NSApplication.shared
let window = CaptureWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                           styleMask: [.titled], backing: .buffered, defer: false)
let scroll = NSScrollView(frame: window.contentView!.bounds)
let editor = IsolatedTextView(frame: scroll.bounds)
configureMarkdownEditor(editor, in: scroll)
scroll.documentView = editor
window.contentView = scroll
editor.string = "One\nTwo 📝"
check(window.makeFirstResponder(editor), "editor must accept first responder")
check(window.firstResponder === editor, "editor must be the window's first responder")
check(editor.tryToPerform(#selector(NSText.selectAll(_:)), with: nil), "editor must support selectAll")
check(editor.selectedRange() == NSRange(location: 0, length: (editor.string as NSString).length),
      "the native selectAll action must select all text")
editor.setSelectedRange(NSRange(location: 0, length: 0))
func press(_ character: String, _ keyCode: UInt16, modifiers: NSEvent.ModifierFlags = .command) -> Bool {
    let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                 timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                 characters: character, charactersIgnoringModifiers: character,
                                 isARepeat: false, keyCode: keyCode)!
    return window.performKeyEquivalent(with: event)
}
check(press("a", 0), "Cmd+A must be handled")
check(editor.selectedRange() == NSRange(location: 0, length: (editor.string as NSString).length),
      "Cmd+A must select all editor text")
check(press("c", 8), "Cmd+C must be handled")
check(editor.copyCalls == 1, "Cmd+C must dispatch to the native copy action")
check(editor.copied, "editor must write the selection to the isolated pasteboard")
check(editor.clipboard.string(forType: .string) == editor.string, "Cmd+C must copy the selection")
check(press("x", 7), "Cmd+X must be handled")
check(editor.string.isEmpty, "Cmd+X must cut the selection")
check(press("v", 9), "Cmd+V must be handled")
check(editor.string == "One\nTwo 📝", "Cmd+V must paste the copied content")

guard let undo = editor.undoManager else { fatalError("editor must have an undo manager") }
undo.removeAllActions()
undo.groupsByEvent = false
editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
undo.beginUndoGrouping()
editor.insertText("!", replacementRange: editor.selectedRange())
undo.endUndoGrouping()
check(editor.string == "One\nTwo 📝!", "test insertion must succeed")
check(undo.canUndo, "editor insertion must register undo")
check(press("z", 6), "Cmd+Z must be handled")
check(editor.string == "One\nTwo 📝", "Cmd+Z must undo text entry")
check(press("Z", 6, modifiers: [.command, .shift]), "Cmd+Shift+Z must be handled")
check(editor.string == "One\nTwo 📝!", "Cmd+Shift+Z must redo text entry")
check(!press("a", 0, modifiers: [.command, .option]), "Option-modified shortcuts must not be hijacked")
var saves = 0
window.onSave = { saves += 1 }
check(press("\r", 36), "Cmd+Return must remain handled")
check(saves == 1, "Cmd+Return must save once")
final class OtherResponder: NSView {
    override var acceptsFirstResponder: Bool { true }
}
let other = OtherResponder(frame: .zero)
window.contentView?.addSubview(other)
check(window.makeFirstResponder(other), "test responder must accept focus")
check(!press("a", 0), "editing shortcuts must not be sent to an unfocused editor")
editor.clipboard.releaseGlobally()
print("Shortcut checks passed.")
