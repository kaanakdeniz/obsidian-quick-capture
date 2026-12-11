import AppKit
import CaptureCore
import SwiftUI

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

let app = NSApplication.shared
for symbol in ["checklist", "text.quote", "chevron.left.forwardslash.chevron.right", "curlybraces"] {
    check(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil,
          "toolbar symbol \(symbol) must be available")
}
let window = CaptureWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                           styleMask: [.titled], backing: .buffered, defer: false)
let scroll = NSScrollView(frame: window.contentView!.bounds)
let textView = NSTextView(frame: scroll.bounds)
configureMarkdownEditor(textView, in: scroll)
scroll.documentView = textView
window.contentView = scroll
let controller = MarkdownEditorController()
controller.textView = textView
textView.string = "one\ntwo"
check(window.makeFirstResponder(textView), "the editor must accept focus")
textView.setSelectedRange(NSRange(location: 0, length: 7))
guard let undo = textView.undoManager else { fatalError("editor must support undo") }
undo.removeAllActions()
undo.groupsByEvent = false
undo.beginUndoGrouping()
controller.apply(.checklist)
undo.endUndoGrouping()
check(textView.string == "- [ ] one\n- [ ] two", "checklist must format selected lines")
check(textView.selectedRange() == NSRange(location: 0, length: 19), "checklist must retain selection")
undo.undo()
check(textView.string == "one\ntwo", "undo must restore the source before toolbar formatting")
undo.redo()
check(textView.string == "- [ ] one\n- [ ] two", "redo must restore toolbar formatting")
undo.groupsByEvent = true
textView.setSelectedRange(NSRange(location: textView.string.utf16.count, length: 0))
controller.apply(.codeBlock)
check(textView.string.hasSuffix("\n```\n\n```"), "code block must begin on a new line")
check(textView.selectedRange().length == 0 &&
      (textView.string as NSString).substring(with: NSRange(location: textView.selectedRange().location - 4, length: 4)) == "```\n",
      "code-block caret must be inside the fences")
print("Markdown editor checks passed.")
