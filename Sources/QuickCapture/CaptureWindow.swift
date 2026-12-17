import AppKit

protocol MarkdownShortcutHandling: AnyObject {
    func performMarkdownShortcut(with event: NSEvent) -> Bool
}

final class CaptureWindow: NSWindow {
    var onSave: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if (event.keyCode == 36 || event.keyCode == 76), modifiers == .command {
            onSave?()
            return true
        }
        if let editor = firstResponder as? NSTextView {
            let editingModifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
            let key = event.charactersIgnoringModifiers?.lowercased()
            if editingModifiers == .command {
                let action: Selector?
                switch key {
                case "a": action = #selector(NSText.selectAll(_:))
                case "c": action = #selector(NSText.copy(_:))
                case "x": action = #selector(NSText.cut(_:))
                case "v": action = #selector(NSText.paste(_:))
                case "z":
                    if let undo = editor.undoManager, undo.canUndo {
                        undo.undo()
                        return true
                    }
                    action = nil
                default: action = nil
                }
                if let action, editor.tryToPerform(action, with: nil) { return true }
            } else if editingModifiers == [.command, .shift], key == "z",
                      let undo = editor.undoManager, undo.canRedo {
                undo.redo()
                return true
            }
        }
        if let editor = firstResponder as? MarkdownShortcutHandling,
           editor.performMarkdownShortcut(with: event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
